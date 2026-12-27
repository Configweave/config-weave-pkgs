// Scenario driver for linux_storage.lvm_logical_volume on two blank data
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

fn key() -> string { "linux_storage.lvm_logical_volume" }

fn volume(name: string, size: string) -> Value { Value::Map(#{ "volume_group": s("cw-vg"), "name": s(name), "size": s(size) }) }

fn shrink(name: string, size: string) -> Value { Value::Map(#{ "volume_group": s("cw-vg"), "name": s(name), "size": s(size), "allow_shrink": yes() }) }

fn gone(name: string, allow: bool) -> Value { Value::Map(#{ "volume_group": s("cw-vg"), "name": s(name), "ensure": s("absent"), "allow_reformat": Value::Bool(allow) }) }

// The size of a volume in MiB, and that of its file system.
fn expect_mib(m: Machine, name: string, lv: int, fs_cmd: string, fs: int) -> Result[bool, string] {
    expect(m, "size of " + name, "echo $(( $(blockdev --getsize64 /dev/cw-vg/" + name + ") / 1048576 ))", str(lv))?
    if fs_cmd == "" { return Ok(true) }
    expect(m, "size of the file system on " + name, fs_cmd, str(fs))
}

fn ext_mib(name: string) -> string { "dumpe2fs -h /dev/cw-vg/" + name + " 2>/dev/null | awk '/^Block count/ {{ c = $3 }} /^Block size/ {{ print c * $3 / 1048576 }}'" }

fn xfs_mib(name: string) -> string { "xfs_info /dev/cw-vg/" + name + " | sed -n 's/^data .*bsize=\\([0-9]*\\) *blocks=\\([0-9]*\\).*/\\1 \\2/p' | awk '{{ print $1 * $2 / 1048576 }}'" }

fn btrfs_mib(name: string) -> string { "btrfs filesystem show --raw /dev/cw-vg/" + name + " | awk '/devid/ {{ print $4 / 1048576 }}'" }

fn exercise(lab: Lab, vm: string) -> Result[bool, string] {
    let m = lab.machine(vm)?
    tools(m)?
    let d1 = data_disk(m, 4)?
    let d2 = data_disk(m, 3)?
    let mounts = "grep -c ' /mnt/cw' /proc/mounts || true"

    apply_fails(m, key(), "no volume group", volume("my-data", "510MiB"), "there is no volume group cw-vg")?
    without_tool(m, "lvs", key(), volume("my-data", "510MiB"))?
    already(m, key(), "nothing to remove without a volume group", gone("my-data", false))?
    sh(m, "vgcreate -q cw-vg " + d1 + " " + d2 + " && mkdir -p /mnt/cw1 /mnt/cw2 /mnt/cw3")?
    refused(m, key(), "bad name", volume("a/b", "1GiB"), "invalid 'name'")?
    refused(m, key(), "bad size", volume("my-data", "1G"), "invalid 'size'")?
    apply_fails(m, key(), "too large", volume("my-data", "1TiB"), "no room")?

    // --- create, activate, ext4 ---------------------------------------------------
    converge(m, key(), "create, rounded up to whole extents", volume("my-data", "510MiB"))?
    expect_mib(m, "my-data", 512, "", 0)?
    already(m, key(), "any size", volume("my-data", ""))?
    sh(m, "lvchange -q -an cw-vg/my-data && test ! -e /dev/cw-vg/my-data")?
    converge(m, key(), "activate", volume("my-data", "512MiB"))?
    converge(m, "linux_storage.filesystem", "ext4", Value::Map(#{ "device": s("/dev/cw-vg/my-data"), "label": s("cwdata") }))?
    sh(m, "mount /dev/cw-vg/my-data /mnt/cw1 && head -c 300M /dev/urandom > /mnt/cw1/file && sha256sum /mnt/cw1/file > /root/cw-sum")?

    // --- grow ext4 --------------------------------------------------------------------
    converge(m, key(), "grow, mounted", volume("my-data", "1GiB"))?
    expect_mib(m, "my-data", 1024, ext_mib("my-data"), 1024)?
    sh(m, "umount /mnt/cw1")?
    converge(m, key(), "grow, not mounted", volume("my-data", "1536MiB"))?
    expect_mib(m, "my-data", 1536, ext_mib("my-data"), 1536)?
    expect(m, "it is still not mounted, and no directory is left", mounts + "; ls -d /tmp/tmp.* 2>/dev/null || true", "0")?
    let only_volume = Value::Map(#{ "volume_group": s("cw-vg"), "name": s("my-data"), "size": s("2GiB"), "grow_filesystem": Value::Bool(false) })
    converge(m, key(), "grow only the volume", only_volume)?
    expect_mib(m, "my-data", 2048, ext_mib("my-data"), 1536)?
    converge(m, key(), "a file system that is smaller than its volume", volume("my-data", "2GiB"))?
    expect_mib(m, "my-data", 2048, ext_mib("my-data"), 2048)?
    without_tool(m, "resize2fs", key(), volume("my-data", "3GiB"))?
    apply_fails(m, key(), "grow too far", volume("my-data", "1TiB"), "no room to grow")?

    // --- make ext4 smaller, only when allowed and without losing data ---------------
    refused(m, key(), "smaller, not allowed", volume("my-data", "1GiB"), "allow_shrink")?
    sh(m, "mount /dev/cw-vg/my-data /mnt/cw1")?
    refused(m, key(), "smaller, mounted", shrink("my-data", "1GiB"), "mounted at /mnt/cw1")?
    expect_mib(m, "my-data", 2048, ext_mib("my-data"), 2048)?
    sh(m, "umount /mnt/cw1")?
    converge(m, key(), "smaller", shrink("my-data", "1GiB"))?
    expect_mib(m, "my-data", 1024, ext_mib("my-data"), 1024)?
    apply_fails(m, key(), "smaller than its data", shrink("my-data", "128MiB"), "making the file system on /dev/cw-vg/my-data smaller failed")?
    expect_mib(m, "my-data", 1024, "", 0)?
    expect(m, "the data is still there", "e2fsck -fn /dev/cw-vg/my-data >/dev/null 2>&1 && mount /dev/cw-vg/my-data /mnt/cw1 && sha256sum -c --quiet /root/cw-sum && echo good", "good")?

    // --- a snapshot depends on its origin ----------------------------------------------
    sh(m, "umount /mnt/cw1 && lvcreate -q -y -s -l 10 -n cwsnap cw-vg/my-data")?
    refused(m, key(), "remove a volume with a snapshot, not allowed", gone("my-data", false), "allow_reformat")?
    apply_fails(m, key(), "remove a volume with a snapshot", gone("my-data", true), "cwsnap would go with it")?
    refused(m, key(), "make a volume with a snapshot smaller, not allowed", volume("my-data", "512MiB"), "allow_shrink")?
    apply_fails(m, key(), "make a volume with a snapshot smaller", shrink("my-data", "512MiB"), "snapshots: cwsnap")?
    refused(m, key(), "a snapshot as a volume", volume("cwsnap", "1GiB"), "is a snapshot")?
    converge(m, key(), "remove the snapshot", gone("cwsnap", true))?

    // --- xfs grows and never gets smaller ------------------------------------------------
    converge(m, key(), "a volume for xfs", volume("cwxfs", "512MiB"))?
    sh(m, "mkfs.xfs -q /dev/cw-vg/cwxfs && mount /dev/cw-vg/cwxfs /mnt/cw2 && echo keep > /mnt/cw2/file")?
    converge(m, key(), "grow xfs, mounted", volume("cwxfs", "768MiB"))?
    expect_mib(m, "cwxfs", 768, xfs_mib("cwxfs"), 768)?
    sh(m, "umount /mnt/cw2")?
    converge(m, key(), "grow xfs, not mounted", volume("cwxfs", "1GiB"))?
    expect_mib(m, "cwxfs", 1024, xfs_mib("cwxfs"), 1024)?
    refused(m, key(), "make xfs smaller", shrink("cwxfs", "512MiB"), "holds xfs")?
    expect(m, "xfs is still there", "mount /dev/cw-vg/cwxfs /mnt/cw2 && cat /mnt/cw2/file && umount /mnt/cw2", "keep")?

    // --- btrfs does both while mounted ----------------------------------------------------
    converge(m, key(), "a volume for btrfs", volume("cwbtr", "512MiB"))?
    sh(m, "mkfs.btrfs -q /dev/cw-vg/cwbtr && mount /dev/cw-vg/cwbtr /mnt/cw3 && echo keep > /mnt/cw3/file")?
    converge(m, key(), "grow btrfs, mounted", volume("cwbtr", "1GiB"))?
    expect_mib(m, "cwbtr", 1024, btrfs_mib("cwbtr"), 1024)?
    converge(m, key(), "make btrfs smaller, mounted", shrink("cwbtr", "768MiB"))?
    expect_mib(m, "cwbtr", 768, btrfs_mib("cwbtr"), 768)?
    sh(m, "umount /mnt/cw3")?
    converge(m, key(), "make btrfs smaller, not mounted", shrink("cwbtr", "512MiB"))?
    converge(m, key(), "grow btrfs, not mounted", volume("cwbtr", "640MiB"))?
    expect_mib(m, "cwbtr", 640, btrfs_mib("cwbtr"), 640)?
    expect(m, "btrfs is still there", "btrfs check /dev/cw-vg/cwbtr >/dev/null 2>&1 && mount /dev/cw-vg/cwbtr /mnt/cw3 && cat /mnt/cw3/file", "keep")?

    // --- a blank volume, and all the free space ---------------------------------------------
    converge(m, key(), "a blank volume", volume("cwrest", "256MiB"))?
    converge(m, key(), "make a blank volume smaller", shrink("cwrest", "128MiB"))?
    expect_mib(m, "cwrest", 128, "", 0)?
    converge(m, key(), "remove it", gone("cwrest", true))?
    converge(m, key(), "all the free space", volume("cwrest", ""))?
    expect(m, "no space is left", "vgs --noheadings -o vg_free_count cw-vg | tr -d ' '", "0")?
    apply_fails(m, key(), "no space for one more", volume("cwmore", ""), "no room")?

    // --- absent -------------------------------------------------------------------------------
    refused(m, key(), "remove, not allowed", gone("cwxfs", false), "allow_reformat")?
    refused(m, key(), "remove a mounted volume", gone("cwbtr", true), "mounted at /mnt/cw3")?
    sh(m, "umount /mnt/cw3")?
    for n in ["cwbtr", "cwxfs", "cwrest", "my-data"] { converge(m, key(), "remove " + n, gone(n, true))? }
    expect(m, "no volume is left", "lvs --noheadings cw-vg", "")?
    converge(m, key(), "a volume where a file system was", volume("my-data", "512MiB"))?
    expect(m, "the new volume is blank", "wipefs /dev/cw-vg/my-data", "")
}

fn run(lab: Lab) -> Result[bool, string] {
    exercise(lab, "ubuntu01")?
    exercise(lab, "fedora01")
}
