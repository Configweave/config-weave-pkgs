use value
use log
use regex
use common

// One file system on one block device. A device is blank when no signature
// is on it; everything else on it is data, and only allow_reformat lets a
// step replace it. A device in use is never formatted or wiped.

struct Want {
    device: string,
    fs: string,
    label: string,
    options: List[string],
    allow: bool,
    present: bool,
}

// action is "none", "wait" (the device does not exist yet), "format",
// "label" or "wipe".
struct Plan {
    action: string,
    name: string,
    clear: bool,
    why: string,
}

fn want(params: Value) -> Result[Want, string] {
    let fs = common::param_str(params, "file_system", "ext4")
    let label = common::param_str(params, "label", "")
    let max = if fs == "ext4" { 16 } else if fs == "xfs" { 12 } else if fs == "btrfs" { 255 } else if fs == "vfat" { 11 } else { 0 }
    if max == 0 { return Err("invalid 'file_system' value '" + fs + "' (expected :ext4, :xfs, :btrfs or :vfat)") }
    if label != "" {
        if !common::label_ok(label, max) {
            return Err("invalid 'label' '" + label + "' (for " + fs + " at most " + str(max) + " letters, digits, spaces, dots, underscores and hyphens, starting with a letter or digit)")
        }
        if fs == "vfat" && !regex::is_match("^[A-Z0-9 _-]+$", label) { return Err("invalid 'label' '" + label + "' (a vfat label has upper case letters and no dots)") }
    }
    let options: List[string] = []
    if let Some(l) = params.get("mkfs_options").unwrap_or(Value::Null).as_list() {
        for o in l {
            if let Some(s) = o.as_string() { options.push(s) } else { return Err("'mkfs_options' must be a list of strings") }
        }
    }
    Ok(Want {
        device: common::dev_param(params, "device")?,
        fs: fs,
        label: label,
        options: options,
        allow: common::param_bool(params, "allow_reformat", false),
        present: common::want_present(params)?,
    })
}

// One value that blkid reads from the device itself, not from its cache.
// "" when it has none, or when it finds more than one file system.
fn probe(name: string, tag: string) -> Result[string, string] {
    let out = common::sh("blkid -p -o value -s " + tag + " -- " + common::q(common::node(name)))?
    if !out.success && out.code != 2 && out.code != 8 { return Err(common::cmd_err("blkid " + common::node(name), out)) }
    Ok(out.stdout.trim())
}

fn plan(w: Want) -> Result[Plan, string] {
    common::need(["wipefs", "blkid"])?
    let none = Plan { action: "none", name: "", clear: false, why: "" }
    let name = common::kernel_name(w.device)?
    if name == "" {
        if !w.present { return Ok(none) }
        return Ok(Plan { action: "wait", name: "", clear: false, why: "" })
    }
    let sigs = common::signatures(name)?
    let have = probe(name, "TYPE")?
    if w.present && have == w.fs {
        if w.label == "" { return Ok(none) }
        let label = probe(name, "LABEL")?
        if label == w.label { return Ok(none) }
        return Ok(Plan { action: "label", name: name, clear: false, why: "the label is '" + label + "'" })
    }
    if !w.present && sigs.len() == 0 { return Ok(none) }

    let what = (if w.present { "formatting " } else { "wiping " }) + w.device
    if !common::is_partition(name) && common::kernel_parts(name)?.len() > 0 {
        return Err(what + " is refused, because it is a disk with partitions; remove them with linux_storage.partition first")
    }
    let used_by = common::in_use(name)?
    if used_by != "" { return Err(what + " is refused, because " + used_by) }
    let why = if sigs.len() == 0 { w.device + " is blank" } else { w.device + " holds " + sigs.join(", ") }
    if sigs.len() > 0 && !w.allow {
        return Err(why + ", and " + what + " destroys its data; set allow_reformat = true to allow it")
    }
    Ok(Plan { action: if w.present { "format" } else { "wipe" }, name: name, clear: sigs.len() > 0, why: why })
}

fn check(params: Value) -> Result[CheckResult, string] {
    if plan(want(params)?)?.action == "none" { return Ok(CheckResult::AlreadyConfigured) }
    Ok(CheckResult::NotConfigured)
}

fn format(w: Want, p: Plan) -> Result[unit, string] {
    let tool = "mkfs." + w.fs
    common::need([tool])?
    // The flags that stop a tool from asking about a whole disk.
    let base = if w.fs == "ext4" { " -q -F" } else if w.fs == "vfat" { " -I" } else { " -q" }
    let label = if w.label == "" { "" } else { (if w.fs == "vfat" { " -n " } else { " -L " }) + common::q(w.label) }
    let extra = ""
    for o in w.options { extra = extra + " " + common::q(o) }
    if p.clear { common::wipe(p.name)? }
    common::run(tool + " " + w.device, tool + base + label + extra + " " + common::q(common::node(p.name)))
}

// Each file system has one way for a mounted device and one for a free one.
fn set_label(w: Want, p: Plan) -> Result[unit, string] {
    let at = common::mounted_at(p.name)?
    let dev = common::q(common::node(p.name))
    let label = common::q(w.label)
    let tool = if w.fs == "ext4" { "e2label" } else if w.fs == "btrfs" { "btrfs" } else if w.fs == "vfat" { "fatlabel" } else if at == "" { "xfs_admin" } else { "xfs_io" }
    common::need([tool])?
    let cmd = if w.fs == "ext4" {
        "e2label " + dev + " " + label
    } else if w.fs == "btrfs" {
        "btrfs filesystem label " + (if at == "" { dev } else { common::q(at) }) + " " + label
    } else if w.fs == "vfat" {
        if at != "" { return Err("the label of a mounted vfat file system cannot be changed; " + w.device + " is mounted at " + at) }
        "fatlabel " + dev + " " + label
    } else if at == "" {
        "xfs_admin -L " + label + " " + dev
    } else {
        // xfs_io splits its command at every space and knows no quotes.
        if w.label.contains(" ") { return Err("a label with a space cannot be set on a mounted xfs file system; " + w.device + " is mounted at " + at) }
        "xfs_io -c " + common::q("label -s " + w.label) + " " + common::q(at)
    }
    common::run("setting the label of " + w.device, cmd)
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let w = want(params)?
    let p = plan(w)?
    if p.action == "none" { return Ok(ApplyResult::Success) }
    if p.action == "wait" {
        // The link of a partition that was just made can come a moment late.
        common::settle()?
        p = plan(w)?
        if p.action == "wait" { return Err("there is no device " + w.device) }
        if p.action == "none" { return Ok(ApplyResult::Success) }
    }
    log::info(p.why + ": " + p.action)
    if p.action == "format" { format(w, p)? } else if p.action == "label" { set_label(w, p)? } else { common::wipe(p.name)? }
    common::settle()?
    Ok(ApplyResult::Success)
}
