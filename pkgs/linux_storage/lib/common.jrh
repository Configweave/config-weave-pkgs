use value
use fs
use regex
use shell

// Helpers shared by linux_storage's resources: parameters, commands, and
// what the kernel says about a block device. Nothing here changes a disk.

fn param_str(params: Value, key: string, fallback: string) -> string {
    if let Some(v) = params.get(key) { if let Some(s) = v.as_string() { return s } }
    fallback
}

fn param_int(params: Value, key: string, fallback: int) -> int {
    if let Some(v) = params.get(key) { if let Some(i) = v.as_int() { return i } }
    fallback
}

fn param_bool(params: Value, key: string, fallback: bool) -> bool {
    if let Some(v) = params.get(key) { if let Some(b) = v.as_bool() { return b } }
    fallback
}

fn q(s: string) -> string { "'" + s.replace("'", "'\\''") + "'" }

fn want_present(params: Value) -> Result[bool, string] {
    let e = param_str(params, "ensure", "present")
    if e == "present" { return Ok(true) }
    if e == "absent" { return Ok(false) }
    Err("invalid 'ensure' value '" + e + "' (expected :present or :absent)")
}

// Command output is parsed, so every command runs in the C locale.
fn sh(cmd: string) -> Result[CmdOutput, string] {
    shell::bash(cmd, Value::Map(#{ "env": Value::Map(#{ "LC_ALL": Value::String("C") }) }))
}

fn cmd_err(what: string, out: CmdOutput) -> string {
    let text = if out.stderr.trim() != "" { out.stderr.trim() } else { out.stdout.trim() }
    let head = what + " failed (exit " + str(out.code) + ")"
    if text == "" { head } else { head + ": " + text }
}

fn output(what: string, cmd: string) -> Result[string, string] {
    let out = sh(cmd)?
    if !out.success { return Err(cmd_err(what, out)) }
    Ok(out.stdout)
}

fn run(what: string, cmd: string) -> Result[unit, string] {
    let out = output(what, cmd)?
    Ok(())
}

// Which tool is not installed, or "". Every step is checked before the first
// one is applied, so an earlier step can still install it: a plan answers
// "wait", which check reports as not configured and apply as an error.
fn missing_tool(tools: List[string]) -> Result[string, string] {
    for t in tools {
        if !sh("command -v " + q(t))?.success { return Ok("'" + t + "' is not installed on this machine") }
    }
    Ok("")
}

// Every tool a step runs is looked up before the step changes anything, so
// a missing mkfs never leaves a wiped device behind.
fn need(tools: List[string]) -> Result[unit, string] {
    let why = missing_tool(tools)?
    if why != "" { return Err(why) }
    Ok(())
}

// "512MiB", "20GiB" or "2TiB" as bytes.
fn bytes(key: string, v: string) -> Result[int, string] {
    if let Some(c) = regex::captures("^([1-9][0-9]{{0,8}})(MiB|GiB|TiB)$", v) {
        let n = c.get(1).unwrap_or("").parse_int().unwrap_or(0)
        let unit = c.get(2).unwrap_or("")
        let mib = if unit == "MiB" { n } else if unit == "GiB" { n * 1024 } else { n * 1048576 }
        return Ok(mib * 1048576)
    }
    Err("invalid '" + key + "' '" + v + "' (expected a whole number with the unit MiB, GiB or TiB, such as 20GiB)")
}

// A partition name or file system label: plain ASCII that every tool here
// takes and prints back unchanged.
fn label_ok(v: string, max: int) -> bool {
    v.len() <= max && regex::is_match("^[A-Za-z0-9]([A-Za-z0-9 ._-]*[A-Za-z0-9._-])?$", v)
}

// The kernel escapes a space, tab, line break or backslash in a field of
// /proc/swaps and mountinfo as an octal sequence.
fn decode(f: string) -> string {
    f.replace("\\040", " ").replace("\\011", "\t").replace("\\012", "\n").replace("\\134", "\\")
}

fn words(line: string) -> List[string] {
    let out: List[string] = []
    for f in line.replace("\t", " ").split(" ") { if f != "" { out.push(f) } }
    out
}

// The paths of the active swap areas.
fn active_swaps() -> Result[List[string], string] {
    let out: List[string] = []
    if !fs::exists("/proc/swaps") { return Ok(out) }
    for l in fs::read("/proc/swaps")?.split("\n") {
        let p = words(l).get(0).unwrap_or("")
        if p.starts_with("/") { out.push(decode(p)) }
    }
    Ok(out)
}

// --- block devices ----------------------------------------------------------

fn sysdir(name: string) -> string { "/sys/class/block/" + name }

fn node(name: string) -> string { "/dev/" + name.replace("!", "/") }

// The kernel name (sdb, nvme0n1p2, dm-0) of the block device behind a path
// such as /dev/disk/by-id/..., or "" when the path does not exist.
fn kernel_name(p: string) -> Result[string, string] {
    if !fs::exists(p) { return Ok("") }
    let out = sh("realpath -- " + q(p) + " && test -b " + q(p))?
    if !out.success { return Err(p + " is not a block device") }
    let real = out.stdout.trim()
    if !real.starts_with("/dev/") { return Err(p + " is not a device under /dev") }
    let name = real.slice(5, real.len()).replace("/", "!")
    if !fs::exists(sysdir(name)) { return Err("the kernel has no block device " + name + " for " + p) }
    Ok(name)
}

fn dev_param(params: Value, key: string) -> Result[string, string] {
    let p = param_str(params, key, "")
    if !p.starts_with("/dev/") || regex::is_match("[\\x00-\\x1f]", p) {
        return Err("'" + key + "' must be a device path that starts with /dev/")
    }
    Ok(p)
}

fn sys_int(p: string) -> Result[int, string] {
    if let Some(n) = fs::read(p)?.trim().parse_int() { return Ok(n) }
    Err(p + " holds no number")
}

fn is_partition(name: string) -> bool { fs::exists(sysdir(name) + "/partition") }

struct KernelPart {
    name: string,
    number: int,
}

// The partitions of a disk that the kernel knows now.
fn kernel_parts(disk: string) -> Result[List[KernelPart], string] {
    let out: List[KernelPart] = []
    for d in fs::list_dir(sysdir(disk))? {
        let f = sysdir(disk) + "/" + d + "/partition"
        if fs::exists(f) { out.push(KernelPart { name: d, number: sys_int(f)? }) }
    }
    Ok(out)
}

// Every device of the mounted btrfs that this device belongs to, or only the
// device itself.
fn btrfs_devices(name: string) -> Result[List[string], string] {
    let top = "/sys/fs/btrfs"
    if fs::is_dir(top) {
        for id in fs::list_dir(top)? {
            let dir = top + "/" + id + "/devices"
            if fs::lexists(dir + "/" + name) { return fs::list_dir(dir) }
        }
    }
    Ok([name])
}

// Where a device is mounted, or "". A file system such as btrfs reports a
// device number of its own (major 0), so there the source is compared, which
// is only one device of a btrfs that has more.
fn mounted_at(name: string) -> Result[string, string] {
    let devices = btrfs_devices(name)?
    let dev = fs::read(sysdir(name) + "/dev")?.trim()
    for l in fs::read("/proc/self/mountinfo")?.split("\n") {
        let f = l.split(" ")
        let at = decode(f.get(4).unwrap_or(""))
        let have = f.get(2).unwrap_or("")
        if have == dev { return Ok(at) }
        if have.starts_with("0:") {
            let tail = l.split(" - ").get(1).unwrap_or("").split(" ")
            let src = decode(tail.get(1).unwrap_or(""))
            if src.starts_with("/dev/") {
                if let Ok(n) = kernel_name(src) { if devices.contains(n) { return Ok(at) } }
            }
        }
    }
    Ok("")
}

// The active LVM volume group that a device is a physical volume of, or "".
// The kernel lists only the volumes that have blocks on the device itself as
// its holders, so a device whose blocks are all free has none.
fn active_group(name: string) -> Result[string, string] {
    let active: List[string] = []
    for d in fs::list_dir("/sys/class/block")? {
        if !d.starts_with("dm-") || !fs::exists(sysdir(d) + "/dm/uuid") { continue }
        // "LVM-", the 32 characters of the group and those of the volume
        let id = fs::read(sysdir(d) + "/dm/uuid")?.trim()
        if id.starts_with("LVM-") && id.len() >= 36 { active.push(id.slice(4, 36)) }
    }
    if active.len() == 0 || !sh("command -v pvs")?.success { return Ok("") }
    for l in output("pvs", "pvs --noheadings --separator '|' -o pv_name,vg_name,vg_uuid")?.split("\n") {
        let f = l.trim().split("|")
        let p = f.get(0).unwrap_or("")
        if !p.starts_with("/dev/") || !active.contains(f.get(2).unwrap_or("").replace("-", "")) { continue }
        if kernel_name(p)? == name { return Ok(f.get(1).unwrap_or("")) }
    }
    Ok("")
}

// Why a device must not be written to, or "". A disk is in use when one of
// its partitions is.
fn in_use(name: string) -> Result[string, string] {
    let at = mounted_at(name)?
    if at != "" { return Ok(node(name) + " is mounted at " + at) }
    for s in active_swaps()? {
        if s.starts_with("/dev/") && kernel_name(s)? == name { return Ok(node(name) + " is active swap") }
    }
    let group = active_group(name)?
    if group != "" { return Ok(node(name) + " is a physical volume of the active volume group " + group) }
    let holders = sysdir(name) + "/holders"
    if fs::is_dir(holders) {
        let h = fs::list_dir(holders)?
        if h.len() > 0 { return Ok(node(name) + " is in use by " + h.join(", ")) }
    }
    if !is_partition(name) {
        for p in kernel_parts(name)? {
            let why = in_use(p.name)?
            if why != "" { return Ok(why) }
        }
    }
    Ok("")
}

// The types of every signature on a device (ext4, gpt, LVM2_member, ...),
// each named one time. [] is what this package calls blank.
fn signatures(name: string) -> Result[List[string], string] {
    let out: List[string] = []
    for l in output("wipefs " + node(name), "wipefs --noheadings --output TYPE -- " + q(node(name)))?.split("\n") {
        let t = l.trim()
        if t != "" && !out.contains(t) { out.push(t) }
    }
    Ok(out)
}

// One value that blkid reads from the device itself, not from its cache.
// "" when it has none, or when it finds more than one file system.
fn probe(name: string, tag: string) -> Result[string, string] {
    let out = sh("blkid -p -o value -s " + tag + " -- " + q(node(name)))?
    if !out.success && out.code != 2 && out.code != 8 { return Err(cmd_err("blkid " + node(name), out)) }
    Ok(out.stdout.trim())
}

// wipefs opens the device exclusively, so the kernel refuses here when
// something in_use does not know holds it.
fn wipe(name: string) -> Result[unit, string] {
    run("wiping " + node(name), "wipefs --all --quiet -- " + q(node(name)))
}

// Wait until udev has made the device nodes and links of the last change.
fn settle() -> Result[unit, string] {
    let out = sh("if command -v udevadm >/dev/null; then udevadm settle --timeout=30; fi")?
    Ok(())
}
