// Scenario driver for linux_storage.lvm_volume_group on two blank data
// disks of 4 and 3 GiB (tests/disk-lab), on Ubuntu and Fedora.
//
// Symbol params are passed as plain strings: testlab renders a top-level
// string as a symbol when the param is declared `type = "symbol"`.

use testlab
use value

fn s(v: string) -> Value { Value::String(v) }

fn yes() -> Value { Value::Bool(true) }

fn sh(m: Machine, cmd: string) -> Result[string, string] {
    let r = m.exec("sh", ["-c", cmd])?
    if r.exit_code != 0 { return Err(m.name() + ": " + cmd + " failed: " + r.stderr.trim() + r.stdout.trim()) }
    Ok(r.stdout.trim())
}

// check, apply, apply: the three-run protocol a `test` step gets.
fn converge(m: Machine, key: string, what: string, props: Value) -> Result[bool, string] {
    let c = m.check_resource(key, props)?
    if c.status != "not_configured" { return Err(m.name() + ", " + what + ": expected not_configured on check, got " + c.status + " (" + c.message + ")") }
    let a = m.apply_resource(key, props)?
    if a.status != "configured" { return Err(m.name() + ", " + what + ": expected configured on first apply, got " + a.status + " (" + a.message + ")") }
    let b = m.apply_resource(key, props)?
    if b.status != "already_configured" { return Err(m.name() + ", " + what + ": expected already_configured on second apply, got " + b.status + " (" + b.message + ")") }
    Ok(true)
}

fn already(m: Machine, key: string, what: string, props: Value) -> Result[bool, string] {
    let c = m.check_resource(key, props)?
    if c.status != "already_configured" { return Err(m.name() + ", " + what + ": expected already_configured, got " + c.status + " (" + c.message + ")") }
    Ok(true)
}

// check and apply must both fail with a message that contains `needle`.
fn refused(m: Machine, key: string, what: string, props: Value, needle: string) -> Result[bool, string] {
    for r in [m.check_resource(key, props)?, m.apply_resource(key, props)?] {
        if r.status != "error" { return Err(m.name() + ", " + what + ": expected an error, got " + r.status + " (" + r.message + ")") }
        if !r.message.contains(needle) { return Err(m.name() + ", " + what + ": the error does not say '" + needle + "': " + r.message) }
    }
    Ok(true)
}

fn expect(m: Machine, what: string, cmd: string, want: string) -> Result[bool, string] {
    let got = sh(m, cmd)?
    if got != want { return Err(m.name() + ", " + what + ": expected '" + want + "', got '" + got + "'") }
    Ok(true)
}

// The blank data disk with this many GiB.
fn data_disk(m: Machine, gib: int) -> Result[string, string] {
    let want = str(gib * 1073741824)
    let out: List[string] = []
    for l in sh(m, "lsblk -dnrbo NAME,SIZE,TYPE")?.split("\n") {
        let f = l.split(" ")
        if f.get(1).unwrap_or("") == want && f.get(2).unwrap_or("") == "disk" { out.push("/dev/" + f.get(0).unwrap_or("")) }
    }
    if out.len() != 1 { return Err(m.name() + ": expected one disk of " + str(gib) + " GiB, found " + out.join(", ")) }
    let d = out.get(0).unwrap_or("")
    expect(m, "the data disk is blank", "wipefs " + d, "")?
    Ok(d)
}

fn tools(m: Machine) -> Result[string, string] {
    sh(m, "for t in lvs sfdisk mkfs.xfs mkfs.btrfs; do command -v $t >/dev/null || missing=1; done; [ -z \"$missing\" ] || " +
        "if command -v dnf >/dev/null; then dnf install -y -q lvm2 xfsprogs btrfs-progs; else apt-get update -q && apt-get install -y -q lvm2 fdisk xfsprogs btrfs-progs; fi")
}

// apply must fail, where check cannot know it yet.
fn apply_fails(m: Machine, key: string, what: string, props: Value, needle: string) -> Result[bool, string] {
    let c = m.check_resource(key, props)?
    if c.status != "not_configured" { return Err(m.name() + ", " + what + ": expected not_configured on check, got " + c.status + " (" + c.message + ")") }
    let r = m.apply_resource(key, props)?
    if r.status != "error" || !r.message.contains(needle) { return Err(m.name() + ", " + what + ": expected an error with '" + needle + "', got " + r.status + " (" + r.message + ")") }
    Ok(true)
}

// A tool that is not installed yet, which an earlier step can install.
fn without_tool(m: Machine, tool: string, key: string, props: Value) -> Result[bool, string] {
    sh(m, "p=$(command -v " + tool + ") && mv $p $p.cw")?
    apply_fails(m, key, "without " + tool, props, "'" + tool + "' is not installed")?
    sh(m, "p=$(command -v " + tool + ".cw) && mv $p $(dirname $p)/" + tool)?
    Ok(true)
}

fn key() -> string { "linux_storage.lvm_volume_group" }

fn group(name: string, devices: List[string], allow: bool) -> Value {
    let l: List[Value] = []
    for d in devices { l.push(s(d)) }
    Value::Map(#{ "name": s(name), "devices": Value::List(l), "allow_reformat": Value::Bool(allow) })
}

fn gone(name: string) -> Value { Value::Map(#{ "name": s(name), "ensure": s("absent") }) }

// The devices of a group, sorted, with a space between them.
fn expect_devices(m: Machine, name: string, want: List[string]) -> Result[bool, string] {
    expect(m, "devices of " + name, "pvs --noheadings -o pv_name -S vg_name=" + name + " | tr -d ' ' | sort | paste -sd ' '", want.join(" "))
}

fn exercise(lab: Lab, vm: string) -> Result[bool, string] {
    let m = lab.machine(vm)?
    tools(m)?
    let d1 = data_disk(m, 4)?
    let d2 = data_disk(m, 3)?
    let p1 = d1 + "1"
    let p2 = d1 + "2"

    // --- bad parameters and devices ---------------------------------------------
    refused(m, key(), "bad name", group("-x", [d1], false), "invalid 'name'")?
    refused(m, key(), "no devices", Value::Map(#{ "name": s("cwvg") }), "'devices' is required")?
    refused(m, key(), "a name that is taken in /dev", group("null", [d1], false), "/dev/null exists")?
    apply_fails(m, key(), "a device that does not exist", group("cwvg", ["/dev/cw-none"], false), "there is no device")?
    without_tool(m, "vgs", key(), group("cwvg", [d1], false))?
    already(m, key(), "no group to remove", gone("cwvg"))?

    // --- data is refused, and always while mounted --------------------------------
    sh(m, "printf 'label: gpt\\nsize=1GiB, name=cw-pv1\\nsize=1GiB\\n' | sfdisk -q " + d1 + " && udevadm settle && mkfs.ext4 -q " + p1 + " && mkdir -p /mnt/cw && mount " + p1 + " /mnt/cw")?
    refused(m, key(), "a disk with partitions", group("cwvg", [d1], true), "disk with partitions")?
    refused(m, key(), "a mounted device", group("cwvg", [p1], true), "mounted at /mnt/cw")?
    sh(m, "umount /mnt/cw")?
    refused(m, key(), "a device with data", group("cwvg", [p2, p1], false), "allow_reformat")?
    expect(m, "nothing has changed", "blkid -p -o value -s TYPE " + p1 + "; wipefs " + p2 + "; vgs --noheadings", "ext4")?

    // --- create, add a device, keep one that is not listed ------------------------
    converge(m, key(), "create", group("cwvg", [p1], true))?
    expect_devices(m, "cwvg", [p1])?
    already(m, key(), "the same device by two names", group("cwvg", ["/dev/disk/by-partlabel/cw-pv1", p1], false))?
    converge(m, key(), "add two devices", group("cwvg", [p1, p2, d2], false))?
    expect_devices(m, "cwvg", [p1, p2, d2])?
    already(m, key(), "a device that is not listed stays", group("cwvg", [p1], false))?

    // --- a device that got larger -------------------------------------------------
    let extents = "pvs --noheadings -o pv_pe_count " + p2 + " | tr -d ' '"
    expect(m, "extents before", extents, "255")?
    sh(m, "echo ', +' | sfdisk -q --no-reread --no-tell-kernel -N 2 " + d1 + " && partx --update --nr 2 " + d1 + " && udevadm settle")?
    already(m, key(), "a larger device that is not listed", group("cwvg", [p1], false))?
    converge(m, key(), "a larger device", group("cwvg", [p1, p2], false))?
    expect(m, "extents after", extents, "767")?

    // --- each device of an active group is in use, also one with no volume on it --
    sh(m, "lvcreate -q -y -l 10 -n cwlv cwvg " + p1)?
    expect(m, "the kernel lists no holder of the device without a volume", "ls /sys/class/block/" + d2.replace("/dev/", "") + "/holders", "")?
    let format = Value::Map(#{ "device": s(d2), "allow_reformat": yes() })
    let table = Value::Map(#{ "disk": s(d2), "number": Value::Int(1), "allow_reformat": yes() })
    refused(m, "linux_storage.filesystem", "format a device of an active group", format, "active volume group cwvg")?
    refused(m, "linux_storage.partition", "partition a device of an active group", table, "active volume group cwvg")?
    refused(m, "linux_storage.filesystem", "format the device that holds the volume", Value::Map(#{ "device": s(p1), "allow_reformat": yes() }), "active volume group cwvg")?
    refused(m, key(), "a device of another group", group("cwother", [d2], true), "belongs to the volume group cwvg")?
    sh(m, "vgchange -q -an cwvg")?
    refused(m, "linux_storage.filesystem", "format a device of a group that is not active", Value::Map(#{ "device": s(d2) }), "holds LVM2_member")?
    let c = m.check_resource("linux_storage.filesystem", format)?
    if c.status != "not_configured" { return Err(vm + ": a device of a group that is not active, allowed: expected not_configured, got " + c.status + " (" + c.message + ")") }

    // --- absent ----------------------------------------------------------------------
    apply_fails(m, key(), "remove a group with a volume", gone("cwvg"), "holds logical volumes (cwlv)")?
    sh(m, "lvremove -q -y cwvg/cwlv")?
    converge(m, key(), "remove", gone("cwvg"))?
    expect(m, "the devices are blank", "wipefs " + p1 + "; wipefs " + p2 + "; wipefs " + d2 + "; pvs --noheadings", "")?

    // --- a physical volume of no group holds nothing ---------------------------------
    sh(m, "pvcreate -q " + d2)?
    converge(m, key(), "a physical volume of no group", group("cw-vg.2", [d2], false))?
    expect_devices(m, "cw-vg.2", [d2])?
    converge(m, key(), "remove it", gone("cw-vg.2"))
}

fn run(lab: Lab) -> Result[bool, string] {
    exercise(lab, "ubuntu01")?
    exercise(lab, "fedora01")
}
