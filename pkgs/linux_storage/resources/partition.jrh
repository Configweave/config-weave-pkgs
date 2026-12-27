use value
use json
use regex
use fs
use log
use common

// One partition of a disk, found by its number. Everything is planned from
// the partition table and the kernel's view first, and check and apply use
// the same plan, so what apply would destroy is refused by check already.

struct Want {
    disk: string,
    number: int,
    size: int,
    kind: string,
    name: string,
    style: string,
    allow: bool,
    allow_others: bool,
    present: bool,
}

struct Part {
    number: int,
    start: int,
    size: int,
    kind: string,
    name: string,
}

// style is gpt or dos (as sfdisk names them), "" when the disk has no
// table, or a description of a table that cannot be used. The free space
// lies in [first, end). All numbers are logical sectors.
struct Table {
    style: string,
    first: int,
    end: int,
    parts: List[Part],
}

// action is "none", "wait" (an earlier step can still bring what is missing:
// check reports that, apply fails), "create", "relabel" (wipe the disk, write a
// new table, create), "recreate" (delete, then create), "change" (type and name
// in place) or "remove".
struct Plan {
    action: string,
    disk: string,
    start: int,
    size: int,
    why: string,
}

fn want(params: Value) -> Result[Want, string] {
    let present = common::want_present(params)?
    let style = common::param_str(params, "partition_style", "gpt")
    if style != "gpt" && style != "mbr" { return Err("invalid 'partition_style' value '" + style + "' (expected :gpt or :mbr)") }
    let number = common::param_int(params, "number", 0)
    let max = if style == "mbr" && present { 4 } else { 128 }
    if number < 1 || number > max {
        return Err("invalid 'number' " + str(number) + " (expected 1 to " + str(max) + (if max == 4 { ": only primary partitions are managed on MBR" } else { "" }) + ")")
    }
    let kind = common::param_str(params, "type", "")
    if kind != "" && type_id(kind, "gpt") == "" { return Err("invalid 'type' value '" + kind + "'") }
    let name = common::param_str(params, "name", "")
    if name != "" && !common::label_ok(name, 36) {
        return Err("invalid 'name' '" + name + "' (at most 36 letters, digits, spaces, dots, underscores and hyphens, starting with a letter or digit)")
    }
    if name != "" && style == "mbr" { return Err("'name' needs partition_style = :gpt, because MBR partitions have no name") }
    let size = common::param_str(params, "size", "")
    Ok(Want {
        disk: common::dev_param(params, "disk")?,
        number: number,
        size: if size == "" { 0 } else { common::bytes("size", size)? },
        kind: kind,
        name: name,
        style: if style == "mbr" { "dos" } else { "gpt" },
        allow: common::param_bool(params, "allow_reformat", false),
        allow_others: common::param_bool(params, "allow_clear_other_partitions", false),
        present: present,
    })
}

fn type_id(kind: string, style: string) -> string {
    let gpt = style == "gpt"
    if kind == "linux" { return if gpt { "0FC63DAF-8483-4772-8E79-3D69D8477DE4" } else { "83" } }
    if kind == "swap" { return if gpt { "0657FD6D-A4AB-43C4-84E5-0933C84B4F4F" } else { "82" } }
    if kind == "lvm" { return if gpt { "E6D6D379-F507-44C2-A23C-238F2A3DF928" } else { "8E" } }
    if kind == "raid" { return if gpt { "A19D880F-05FC-4D3B-A006-743F0F84911E" } else { "FD" } }
    if kind == "efi" { return if gpt { "C12A7328-F81F-11D2-BA4B-00A0C93EC93B" } else { "EF" } }
    ""
}

fn sector_size(disk: string) -> Result[int, string] {
    common::sys_int(common::sysdir(disk) + "/queue/logical_block_size")
}

// The disk itself, resolved from its path to the kernel name, or "".
fn find_disk(w: Want) -> Result[string, string] {
    let name = common::kernel_name(w.disk)?
    if name == "" { return Ok(name) }
    if common::is_partition(name) { return Err(w.disk + " is a partition, not a whole disk") }
    if name.starts_with("dm-") { return Err(w.disk + " is a device mapper volume, which cannot be partitioned here") }
    Ok(name)
}

fn read_table(disk: string, sigs: List[string]) -> Result[Table, string] {
    let ss = sector_size(disk)?
    // sysfs counts 512-byte units whatever the sector size is
    let total = common::sys_int(common::sysdir(disk) + "/size")? * 512 / ss
    let none: List[Part] = []
    let out = common::sh("sfdisk --json " + common::q(common::node(disk)))?
    if !out.success {
        if !out.stderr.contains("recognized partition table") { return Err(common::cmd_err("reading the partition table of " + common::node(disk), out)) }
        for s in ["gpt", "PMBR", "dos"] {
            if sigs.contains(s) { return Ok(Table { style: "a damaged " + s, first: 0, end: 0, parts: none }) }
        }
        return Ok(Table { style: "", first: 0, end: total, parts: none })
    }
    let t = json::parse(out.stdout)?.get("partitiontable").unwrap_or(Value::Null)
    let style = common::param_str(t, "label", "unknown")
    if style == "dos" && !sigs.contains("dos") {
        // The protective MBR of a GPT that is gone, or a boot sector that
        // only looks like a table: neither is an MBR to add to.
        if sigs.contains("PMBR") || sigs.contains("gpt") { return Ok(Table { style: "a damaged gpt", first: 0, end: 0, parts: none }) }
        return Ok(Table { style: "", first: 0, end: total, parts: none })
    }
    let parts: List[Part] = []
    if let Some(items) = t.get("partitions").unwrap_or(Value::Null).as_list() {
        for p in items {
            let dev = common::param_str(p, "node", "")
            let n = regex::find("[0-9]+$", dev).unwrap_or("").parse_int().unwrap_or(0)
            if n == 0 { return Err("sfdisk printed a partition without a number: " + dev) }
            parts.push(Part {
                number: n,
                start: common::param_int(p, "start", 0),
                size: common::param_int(p, "size", 0),
                kind: common::param_str(p, "type", "").to_upper(),
                name: common::param_str(p, "name", ""),
            })
        }
    }
    let limit = if total < 4294967296 { total } else { 4294967296 }
    Ok(Table {
        style: style,
        first: common::param_int(t, "firstlba", 0),
        end: if style == "gpt" { common::param_int(t, "lastlba", 0) + 1 } else { limit },
        parts: parts,
    })
}

// An empty table of the wanted style. A GPT keeps a header and 16 KiB of
// entries at the end of the disk.
fn new_table(w: Want, disk: string) -> Result[Table, string] {
    let ss = sector_size(disk)?
    let total = common::sys_int(common::sysdir(disk) + "/size")? * 512 / ss
    let parts: List[Part] = []
    let limit = if total < 4294967296 { total } else { 4294967296 }
    Ok(Table { style: w.style, first: 0, end: if w.style == "gpt" { total - 16384 / ss - 1 } else { limit }, parts: parts })
}

fn waits(disk: string, why: string) -> Plan { Plan { action: "wait", disk: disk, start: 0, size: 0, why: why } }

fn up(n: int, align: int) -> int { (n + align - 1) / align * align }

// Where a new partition goes: the first gap that is large enough, or the
// largest gap when no size is given, else "wait". Both ends lie on a MiB
// boundary, and the first MiB of the disk stays free. `skip` is a partition
// that is deleted first.
fn place(w: Want, disk: string, t: Table, skip: int) -> Result[Plan, string] {
    let ss = sector_size(disk)?
    let align = 1048576 / ss
    let need = w.size / ss
    let used: List[Part] = []
    for p in t.parts { if p.number != skip { used.push(p) } }
    used.sort_by(|a, b| a.start - b.start)
    used.push(Part { number: 0, start: t.end, size: 0, kind: "", name: "" })
    let cur = if t.first > align { t.first } else { align }
    let best_start = 0
    let best = 0
    for p in used {
        let a = up(cur, align)
        let room = p.start / align * align - a
        if need > 0 && room >= need { return Ok(Plan { action: "create", disk: disk, start: a, size: need, why: "" }) }
        if room > best {
            best = room
            best_start = a
        }
        if p.start + p.size > cur { cur = p.start + p.size }
    }
    if need > 0 || best < align {
        return Ok(waits(disk, "there is no room for partition " + str(w.number) + " on " + w.disk + ": the largest free space is " + str(best / align) + " MiB"))
    }
    Ok(Plan { action: "create", disk: disk, start: best_start, size: best, why: "" })
}

// Every partition of the table but number `own`, for a message.
fn others(t: Table, own: int, ss: int) -> string {
    let out: List[string] = []
    for p in t.parts {
        if p.number == own { continue }
        out.push("partition " + str(p.number) + " (" + (if p.name == "" { "" } else { "'" + p.name + "', " }) + str(p.size * ss / 1048576) + " MiB)")
    }
    out.join(", ")
}

fn free_to_write(name: string, what: string) -> Result[unit, string] {
    let why = common::in_use(name)?
    if why != "" { return Err(what + " is refused, because " + why) }
    Ok(())
}

fn part_name(disk: string, number: int) -> Result[string, string] {
    for p in common::kernel_parts(disk)? { if p.number == number { return Ok(p.name) } }
    Ok("")
}

// The rules for a step that destroys an existing partition.
fn may_destroy(w: Want, disk: string, what: string) -> Result[unit, string] {
    let name = part_name(disk, w.number)?
    if name != "" { free_to_write(name, what)? }
    if !w.allow { return Err(what + " destroys the data on it; set allow_reformat = true to allow it") }
    Ok(())
}

fn as_action(p: Plan, action: string, why: string) -> Plan {
    Plan { action: action, disk: p.disk, start: p.start, size: p.size, why: why }
}

// A place on the disk as if it were empty. No earlier step can make room when
// even that is too small.
fn place_empty(w: Want, disk: string) -> Result[Plan, string] {
    let at = place(w, disk, new_table(w, disk)?, 0)?
    if at.action == "wait" { return Err(at.why) }
    Ok(at)
}

// A place between the partitions there are. When it is too small, an earlier
// step can still remove one.
fn in_free_space(w: Want, disk: string, t: Table, skip: int, action: string, why: string) -> Result[Plan, string] {
    let at = place(w, disk, t, skip)?
    if at.action != "wait" { return Ok(as_action(at, action, why)) }
    place_empty(w, disk)?
    Ok(at)
}

fn plan(w: Want) -> Result[Plan, string] {
    let tool = common::missing_tool(["sfdisk", "wipefs"])?
    if tool != "" { return Ok(waits("", tool)) }
    let disk = find_disk(w)?
    if disk == "" { return Ok(waits("", "there is no disk " + w.disk)) }
    let ss = sector_size(disk)?
    let sigs = common::signatures(disk)?
    let t = read_table(disk, sigs)?
    let none = Plan { action: "none", disk: disk, start: 0, size: 0, why: "" }
    let label = "partition " + str(w.number) + " of " + w.disk
    let have: Option[Part] = None
    for p in t.parts { if p.number == w.number { have = Some(p) } }

    if !w.present {
        if t.style.contains("damaged") { return Err(w.disk + " has " + t.style + " partition table") }
        if let Some(p) = have {
            if t.style == "dos" && (w.number > 4 || ["5", "F", "85"].contains(p.kind)) {
                return Err(label + " is an extended or logical partition; only primary partitions are managed on MBR")
            }
            may_destroy(w, disk, "removing " + label)?
            return Ok(as_action(none, "remove", label + " exists"))
        }
        return Ok(none)
    }

    if t.style != w.style {
        let at = place_empty(w, disk)?
        if t.style == "" && sigs.len() == 0 && common::kernel_parts(disk)?.len() == 0 {
            free_to_write(disk, "partitioning " + w.disk)?
            return Ok(as_action(at, "relabel", w.disk + " is blank"))
        }
        let holds = if t.style != "" { (if t.style == "dos" { "an mbr" } else if t.style == "gpt" { "a gpt" } else { t.style }) + " partition table" } else { sigs.join(", ") }
        let why = w.disk + " is not blank, it holds " + (if holds == "" { "partitions" } else { holds })
        free_to_write(disk, "clearing " + w.disk)?
        let lost = others(t, w.number, ss)
        if !w.allow || (lost != "" && !w.allow_others) {
            let need = if lost == "" || w.allow_others { "allow_reformat = true" } else if w.allow { "allow_clear_other_partitions = true" } else { "allow_reformat = true and allow_clear_other_partitions = true" }
            return Err(why + ". A new partition table clears the whole disk" + (if lost == "" { "" } else { ", with " + lost }) + "; set " + need + " to allow it")
        }
        return Ok(as_action(at, "relabel", why))
    }

    if let Some(p) = have {
        let mib = p.size * ss / 1048576
        let off = p.size * ss - w.size
        if w.size > 0 && (off >= 1048576 || off <= -1048576) {
            let why = label + " has " + str(mib) + " MiB, want " + str(w.size / 1048576) + " MiB"
            if w.style == "dos" && ["5", "F", "85"].contains(p.kind) { return Err(label + " is an extended partition, which is not managed") }
            may_destroy(w, disk, why + ". Making it again")?
            return in_free_space(w, disk, t, w.number, "recreate", why)
        }
        if w.kind != "" && p.kind != type_id(w.kind, w.style) { return Ok(as_action(none, "change", label + " has the type " + p.kind)) }
        if w.name != "" && p.name != w.name { return Ok(as_action(none, "change", label + " has the name '" + p.name + "'")) }
        return Ok(none)
    }
    in_free_space(w, disk, t, 0, "create", label + " does not exist")
}

fn check(params: Value) -> Result[CheckResult, string] {
    let p = plan(want(params)?)?
    if p.action == "none" { return Ok(CheckResult::AlreadyConfigured) }
    if p.action == "wait" { log::warn(p.why) }
    Ok(CheckResult::NotConfigured)
}

// sfdisk only writes the table. It neither erases what the partitions hold
// nor asks the kernel to read the whole table again, which fails while
// another partition of the disk is mounted.
fn sfdisk(what: string, args: string, script: string) -> Result[unit, string] {
    let base = "sfdisk --quiet --no-reread --no-tell-kernel --wipe never --wipe-partitions never "
    let cmd = if script == "" { base + args } else { "printf '%s\\n' " + common::q(script) + " | " + base + args }
    common::run(what, cmd)
}

// Give the kernel one partition as the table has it, or take it away. udev
// can have done this already, or can be doing it, so the kernel's own list
// decides and a command that lost the race is no error.
fn tell_kernel(p: Plan, number: int, present: bool) -> Result[unit, string] {
    let dev = common::q(common::node(p.disk))
    let factor = sector_size(p.disk)? / 512
    for i in 0..5 {
        common::settle()?
        let name = part_name(p.disk, number)?
        if !present && name == "" { return Ok(()) }
        if present && name != "" {
            let d = common::sysdir(name)
            if common::sys_int(d + "/start")? == p.start * factor && common::sys_int(d + "/size")? == p.size * factor && fs::exists(common::node(name)) { return Ok(()) }
        }
        let del = if name != "" { "partx --delete --nr " + str(number) + " " + dev + "; " } else { "" }
        let add = if present { "partx --add --nr " + str(number) + " " + dev + "; " } else { "" }
        common::sh(del + add + "sleep 1")?
    }
    Err("the partition table of " + common::node(p.disk) + " is written, but the kernel still has the old partition " + str(number) + "; a reboot reads it again")
}

fn delete(p: Plan, number: int) -> Result[unit, string] {
    let name = part_name(p.disk, number)?
    // With the signatures gone, a new partition at the same place is blank.
    if name != "" { common::wipe(name)? }
    sfdisk("deleting partition " + str(number), "--delete " + common::q(common::node(p.disk)) + " " + str(number), "")?
    tell_kernel(p, number, false)
}

// The "--" is there for an old name that starts with a hyphen.
fn set_name(disk: string, number: int, name: string) -> Result[unit, string] {
    sfdisk("setting the partition name", "--part-label -- " + common::q(common::node(disk)) + " " + str(number) + " " + common::q(name), "")
}

// `kind` and `name` are what the partition gets when the step sets none: ""
// for a new partition, the old values for one that is made again. An old
// name can hold characters that the sfdisk script cannot, a quote for
// example, so such a name goes in as an argument afterwards.
fn create(w: Want, p: Plan, kind: string, name: string) -> Result[unit, string] {
    let k = if w.kind != "" { type_id(w.kind, w.style) } else if kind != "" { kind } else { type_id("linux", w.style) }
    // On MBR a capital E is sfdisk's letter for an extended partition and a
    // small e is the type 0x0e.
    let id = if w.style == "dos" { k.to_lower() } else { k }
    let n = if w.name != "" { w.name } else { name }
    let plain = common::label_ok(n, 36)
    let line = "start=" + str(p.start) + ", size=" + str(p.size) + ", type=" + id + (if plain { ", name=\"" + n + "\"" } else { "" })
    sfdisk("creating partition " + str(w.number), "-N " + str(w.number) + " " + common::q(common::node(p.disk)), line)?
    if n != "" && !plain { set_name(p.disk, w.number, n)? }
    tell_kernel(p, w.number, true)
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let w = want(params)?
    let p = plan(w)?
    if p.action == "wait" { return Err(p.why) }
    if p.action == "none" { return Ok(ApplyResult::Success) }
    common::need(["partx"])?
    log::info(p.why + ": " + p.action)
    let dev = common::q(common::node(p.disk))
    if p.action == "relabel" {
        let old = common::kernel_parts(p.disk)?
        for k in old { common::wipe(k.name)? }
        common::wipe(p.disk)?
        for k in old { tell_kernel(p, k.number, false)? }
        sfdisk("writing a new partition table", dev, "label: " + w.style)?
        create(w, p, "", "")?
    } else if p.action == "recreate" {
        let kind = ""
        let name = ""
        for old in read_table(p.disk, common::signatures(p.disk)?)?.parts {
            if old.number == w.number {
                kind = old.kind
                name = old.name
            }
        }
        delete(p, w.number)?
        create(w, p, kind, name)?
    } else if p.action == "remove" {
        delete(p, w.number)?
    } else if p.action == "change" {
        if w.kind != "" { sfdisk("setting the partition type", "--part-type " + dev + " " + str(w.number) + " " + type_id(w.kind, w.style), "")? }
        if w.name != "" { set_name(p.disk, w.number, w.name)? }
        common::settle()?
    } else {
        create(w, p, "", "")?
    }
    Ok(ApplyResult::Success)
}
