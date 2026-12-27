use value
use log
use regex
use common
use lvm

// One LVM logical volume and, when its size changes, the file system in it.
// Everything is planned first, and check and apply use the same plan. A
// volume gets smaller only with allow_shrink, and only after its file system
// did, so no data is cut off.

struct Want {
    vg: string,
    name: string,
    size: int,
    grow_fs: bool,
    allow_shrink: bool,
    allow: bool,
    present: bool,
}

// What the volume holds. kind is "ext", "xfs" or "btrfs", which can be
// resized, or "". size is that of the file system in bytes, at is where it
// is mounted, and devid is the number btrfs gives the device.
struct Content {
    kind: string,
    size: int,
    at: string,
    devid: string,
}

// action is "none", "wait" (an earlier step can still bring what is missing,
// make room or remove a snapshot), "create", "activate", "extend", "grow" (only
// the file system), "reduce" or "remove". extents is the new size of the volume
// and size the same in bytes.
struct Plan {
    action: string,
    dev: string,
    extents: int,
    size: int,
    content: Content,
    why: string,
}

fn want(params: Value) -> Result[Want, string] {
    let size = common::param_str(params, "size", "")
    Ok(Want {
        vg: lvm::name_param(params, "volume_group")?,
        name: lvm::name_param(params, "name")?,
        size: if size == "" { 0 } else { common::bytes("size", size)? },
        grow_fs: common::param_bool(params, "grow_filesystem", true),
        allow_shrink: common::param_bool(params, "allow_shrink", false),
        allow: common::param_bool(params, "allow_reformat", false),
        present: common::want_present(params)?,
    })
}

fn no_content() -> Content { Content { kind: "", size: 0, at: "", devid: "" } }

fn number(what: string, text: string, pattern: string) -> Result[int, string] {
    if let Some(c) = regex::captures(pattern, text) {
        if let Some(n) = c.get(1).unwrap_or("").parse_int() { return Ok(n) }
    }
    Err(what + " printed no size")
}

// The tool that the file system on a volume needs and that is not installed, or
// "". A volume that gets smaller is checked first, which ext does with e2fsck.
fn missing_fs_tool(name: string, shrink: bool) -> Result[string, string] {
    let kind = common::probe(name, "TYPE")?
    if ["ext2", "ext3", "ext4"].contains(kind) { return common::missing_tool(if shrink { ["dumpe2fs", "resize2fs", "e2fsck"] } else { ["dumpe2fs", "resize2fs"] }) }
    if kind == "xfs" { return common::missing_tool(["xfs_info", "xfs_growfs"]) }
    if kind == "btrfs" { return common::missing_tool(["btrfs"]) }
    Ok("")
}

fn content(name: string) -> Result[Content, string] {
    let fs_type = common::probe(name, "TYPE")?
    let dev = common::q(common::node(name))
    if ["ext2", "ext3", "ext4"].contains(fs_type) {
        let t = common::output("dumpe2fs", "dumpe2fs -h " + dev)?
        let size = number("dumpe2fs", t, "(?m)^Block count: +([0-9]+)")? * number("dumpe2fs", t, "(?m)^Block size: +([0-9]+)")?
        return Ok(Content { kind: "ext", size: size, at: common::mounted_at(name)?, devid: "" })
    }
    if fs_type == "xfs" {
        let t = common::output("xfs_info", "xfs_info " + dev)?
        let size = number("xfs_info", t, "(?m)^data +=.* blocks=([0-9]+)")? * number("xfs_info", t, "(?m)^data +=.* bsize=([0-9]+)")?
        return Ok(Content { kind: "xfs", size: size, at: common::mounted_at(name)?, devid: "" })
    }
    if fs_type == "btrfs" {
        for l in common::output("btrfs filesystem show", "btrfs filesystem show --raw " + dev)?.split("\n") {
            if let Some(c) = regex::captures("devid +([0-9]+) +size +([0-9]+) .*path +(/dev/[^ ]+)", l) {
                if common::kernel_name(c.get(3).unwrap_or(""))? != name { continue }
                return Ok(Content { kind: "btrfs", size: c.get(2).unwrap_or("").parse_int().unwrap_or(0), at: common::mounted_at(name)?, devid: c.get(1).unwrap_or("") })
            }
        }
        return Err("btrfs filesystem show does not list " + common::node(name))
    }
    Ok(no_content())
}

fn mib(n: int) -> string { str(n / 1048576) + " MiB" }

// A snapshot needs its origin, and a thin volume its pool: LVM removes them
// together. A thin snapshot lives on without its origin.
fn dependents(all: List[Lv], name: string) -> List[string] {
    let out: List[string] = []
    for l in all { if l.pool == name || (l.origin == name && !l.layout.contains("thin")) { out.push(l.name) } }
    out
}

fn smaller(w: Want, have: Lv) -> string { "making " + w.vg + "/" + w.name + " smaller, from " + mib(have.size) + " to " + mib(w.size) + "," }

fn may_shrink(w: Want, have: Lv, name: string, c: Content) -> Result[unit, string] {
    let what = smaller(w, have)
    if !w.allow_shrink { return Err(what + " is refused; set allow_shrink = true to allow it") }
    // btrfs gets smaller while it is mounted, ext only while it is not
    if c.kind == "btrfs" && c.at != "" { return Ok(()) }
    let used_by = common::in_use(name)?
    if used_by != "" { return Err(what + " is refused, because " + used_by) }
    if c.kind == "ext" { return Ok(()) }
    let sigs = common::signatures(name)?
    if c.kind != "btrfs" && sigs.len() > 0 {
        return Err(what + " is refused, because it holds " + sigs.join(", ") + ", which cannot be made smaller; wipe it with linux_storage.filesystem and ensure = :absent first")
    }
    Ok(())
}

fn plan(w: Want) -> Result[Plan, string] {
    let dev = "/dev/" + w.vg + "/" + w.name
    let label = w.vg + "/" + w.name
    let none = Plan { action: "none", dev: dev, extents: 0, size: 0, content: no_content(), why: "" }
    let act = |action: string, extents: int, size: int, c: Content, why: string| Plan { action: action, dev: dev, extents: extents, size: size, content: c, why: why }

    let wait = |why: string| act("wait", 0, 0, no_content(), why)

    let tool = common::missing_tool(["vgs", "lvs", "blkid", "wipefs"])?
    if tool != "" { return Ok(wait(tool)) }
    let found = lvm::find_vg(w.vg)?
    if found.is_none() {
        if !w.present { return Ok(none) }
        return Ok(wait("there is no volume group " + w.vg))
    }
    let vg = found.unwrap()
    let all = lvm::lvs(w.vg)?
    let lv: Option[Lv] = None
    for l in all { if l.name == w.name { lv = Some(l) } }
    let extents = (w.size + vg.extent - 1) / vg.extent

    if lv.is_none() {
        if !w.present { return Ok(none) }
        let n = if w.size == 0 { vg.free } else { extents }
        if n > vg.free || n == 0 { return Ok(wait("there is no room for the logical volume " + label + ": the volume group has " + mib(vg.free * vg.extent) + " free")) }
        return Ok(act("create", n, n * vg.extent, no_content(), "logical volume " + label + " does not exist"))
    }
    let have = lv.unwrap()
    let needed_by = dependents(all, w.name)
    let name = common::kernel_name(dev)?

    if !w.present {
        let what = "removing the logical volume " + label
        let used_by = if name == "" { "" } else { common::in_use(name)? }
        if used_by != "" { return Err(what + " is refused, because " + used_by) }
        if !w.allow { return Err(what + " destroys the data on it; set allow_reformat = true to allow it") }
        if needed_by.len() > 0 { return Ok(wait(what + " is refused, because " + needed_by.join(", ") + " would go with it; remove that first")) }
        return Ok(act("remove", 0, 0, no_content(), "logical volume " + label + " exists"))
    }

    if have.layout.contains("pool") { return Err(label + " is a pool, which is not managed") }
    if have.origin != "" && !have.layout.contains("thin") { return Err(label + " is a snapshot, which is not managed") }
    if w.size > 0 && extents * vg.extent < have.size && !w.allow_shrink { may_shrink(w, have, name, no_content())? }
    if name == "" { return Ok(act("activate", 0, 0, no_content(), "logical volume " + label + " is not active")) }

    let size = if w.size == 0 { have.size } else { extents * vg.extent }
    if size < have.size {
        let lacks = missing_fs_tool(name, true)?
        if lacks != "" { return Ok(wait(lacks)) }
        let c = content(name)?
        may_shrink(w, have, name, c)?
        if needed_by.len() > 0 { return Ok(wait(smaller(w, have) + " is refused, because it has snapshots: " + needed_by.join(", "))) }
        return Ok(act("reduce", extents, size, c, "logical volume " + label + " has " + mib(have.size) + ", want " + mib(size)))
    }
    if w.grow_fs {
        let lacks = missing_fs_tool(name, false)?
        if lacks != "" { return Ok(wait(lacks)) }
    }
    if size > have.size {
        let more = size - have.size
        if have.layout == "linear" && more > vg.free * vg.extent { return Ok(wait("there is no room to grow the logical volume " + label + " by " + mib(more) + ": the volume group has " + mib(vg.free * vg.extent) + " free")) }
        let c = if w.grow_fs { content(name)? } else { no_content() }
        return Ok(act("extend", extents, size, c, "logical volume " + label + " has " + mib(have.size) + ", want " + mib(size)))
    }
    if w.grow_fs {
        // A file system can leave a last piece unused that is too small for
        // it, which is always less than 16 MiB.
        let c = content(name)?
        if c.kind != "" && size - c.size >= 16777216 { return Ok(act("grow", extents, size, c, "the file system on " + label + " has " + mib(c.size) + " of " + mib(size))) }
    }
    Ok(none)
}

fn check(params: Value) -> Result[CheckResult, string] {
    let p = plan(want(params)?)?
    if p.action == "none" { return Ok(CheckResult::AlreadyConfigured) }
    if p.action == "wait" { log::warn(p.why) }
    Ok(CheckResult::NotConfigured)
}

// Run a command on the mounted file system; $at is where it is mounted. One
// that is not mounted gets a mount that only this command sees, and that
// ends with it.
fn on_mount(what: string, p: Plan, cmd: string) -> Result[unit, string] {
    if p.content.at != "" { return common::run(what, "at=" + common::q(p.content.at) + "; " + cmd) }
    let inner = "mount -- " + common::q(p.dev) + " \"$at\" && " + cmd + " && umount -- \"$at\""
    common::run(what, "at=$(mktemp -d) && export at && {{ unshare --mount sh -c " + common::q(inner) + "; r=$?; rmdir -- \"$at\"; exit $r; }}")
}

fn grow_filesystem(p: Plan) -> Result[unit, string] {
    let c = p.content
    if c.kind == "" { return Ok(()) }
    let cmd = if c.kind == "ext" { "resize2fs " + common::q(p.dev) } else if c.kind == "xfs" { "xfs_growfs \"$at\"" } else { "btrfs filesystem resize " + c.devid + ":max \"$at\"" }
    log::info("growing the file system on " + p.dev)
    on_mount("growing the file system on " + p.dev, p, cmd)
}

fn shrink_filesystem(p: Plan) -> Result[unit, string] {
    let c = p.content
    // An earlier run can have stopped after this.
    if c.kind == "" || c.size <= p.size { return Ok(()) }
    let what = "making the file system on " + p.dev + " smaller"
    log::info(what)
    if c.kind == "btrfs" { return on_mount(what, p, "btrfs filesystem resize " + c.devid + ":" + str(p.size) + " \"$at\"") }
    let dev = common::q(p.dev)
    // resize2fs wants a full check first; exit code 1 is "errors corrected"
    let out = common::sh("e2fsck -f -p " + dev)?
    if !out.success && out.code != 1 { return Err(common::cmd_err("checking the file system on " + p.dev, out)) }
    common::run(what, "resize2fs " + dev + " " + str(p.size / 1024) + "K")
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let w = want(params)?
    let p = plan(w)?
    if p.action == "wait" { return Err(p.why) }
    let lv = common::q(w.vg + "/" + w.name)
    if p.action == "activate" {
        log::info(p.why + ": activate")
        common::run("activating " + p.dev, "lvchange --activate y -- " + lv)?
        common::settle()?
        p = plan(w)?
        if p.action == "wait" { return Err(p.why) }
        if p.action == "activate" { return Err(p.dev + " does not exist, although LVM activated the volume without an error") }
    }
    if p.action == "none" { return Ok(ApplyResult::Success) }
    log::info(p.why + ": " + p.action)
    let extents = " --extents " + str(p.extents)
    if p.action == "create" {
        // --yes wipes what an earlier volume left in the free space.
        common::run("creating the logical volume " + p.dev, "lvcreate --yes --wipesignatures y --zero y" + extents + " --name " + common::q(w.name) + " -- " + common::q(w.vg))?
    } else if p.action == "remove" {
        common::run("removing the logical volume " + p.dev, "lvremove --yes -- " + lv)?
    } else if p.action == "reduce" {
        common::need(["lvreduce"])?
        shrink_filesystem(p)?
        // LVM since 2.03.17 looks at the file system itself. That is a second
        // guard for ext, but it refuses every btrfs, also one that is small
        // enough by now.
        let skip = p.content.kind == "btrfs" && common::sh("lvreduce --help 2>&1 | grep -q -e '--fs '")?.success
        common::run("making the logical volume " + p.dev + " smaller", "lvreduce --yes" + (if skip { " --fs ignore" } else { "" }) + extents + " -- " + lv)?
    } else {
        if p.action == "extend" { common::run("growing the logical volume " + p.dev, "lvextend" + extents + " -- " + lv)? }
        grow_filesystem(p)?
    }
    common::settle()?
    Ok(ApplyResult::Success)
}
