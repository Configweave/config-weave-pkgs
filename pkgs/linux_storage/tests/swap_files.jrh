// Scenario driver for linux_storage.swap_file, on file systems of the data
// disks (tests/disk-lab), on Ubuntu and Fedora.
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
    sh(m, "for t in sfdisk mkfs.ext4 mkfs.xfs mkfs.btrfs mkfs.vfat; do command -v $t >/dev/null || missing=1; done; [ -z \"$missing\" ] || " +
        "if command -v dnf >/dev/null; then dnf install -y -q xfsprogs btrfs-progs dosfstools; else apt-get update -q && apt-get install -y -q fdisk xfsprogs btrfs-progs dosfstools; fi")
}

fn key() -> string { "linux_storage.swap_file" }

fn swap(path: string, size: string) -> Value { Value::Map(#{ "path": s(path), "size": s(size) }) }

// The kernel swaps to `path`, and the file is as the step wants it.
fn active(m: Machine, path: string, mib: int) -> Result[bool, string] {
    expect(m, path + " is active", "swapon --show=NAME,SIZE --noheadings --raw --bytes | grep -cF '" + path.replace(" ", "\\x20") + " ' || true", "1")?
    expect(m, path, "stat -c '%s %a %U:%G' '" + path + "'; blkid -p -o value -s TYPE '" + path + "'", str(mib * 1048576) + " 600 root:root\nswap")
}

fn apply_fails(m: Machine, what: string, props: Value, needle: string) -> Result[bool, string] {
    let r = m.apply_resource(key(), props)?
    if r.status != "error" || !r.message.contains(needle) { return Err(m.name() + ", " + what + ": expected an error with '" + needle + "', got " + r.status + " (" + r.message + ")") }
    Ok(true)
}

fn exercise(lab: Lab, vm: string) -> Result[bool, string] {
    let m = lab.machine(vm)?
    tools(m)?
    let d1 = data_disk(m, 4)?
    let d2 = data_disk(m, 3)?
    let f = "/mnt/cw/swapfile"
    sh(m, "mkdir -p /mnt/cw && mkfs.ext4 -q -F " + d1 + " && mount " + d1 + " /mnt/cw")?

    refused(m, key(), "no size", Value::Map(#{ "path": s(f) }), "'size' is required")?
    converge(m, key(), "create", swap(f, "64MiB"))?
    active(m, f, 64)?

    // --- drift ------------------------------------------------------------------
    sh(m, "swapoff " + f)?
    converge(m, key(), "turned off", swap(f, "64MiB"))?
    sh(m, "chmod 644 " + f)?
    converge(m, key(), "readable by all", swap(f, "64MiB"))?
    active(m, f, 64)?
    converge(m, key(), "another size", swap(f, "96MiB"))?
    active(m, f, 96)?

    // --- a tool that is not installed yet, which an earlier step can install ----
    sh(m, "p=$(command -v blkid) && mv $p $p.cw")?
    let c = m.check_resource(key(), swap(f, "128MiB"))?
    if c.status != "not_configured" { return Err(vm + ", without blkid: expected not_configured on check, got " + c.status + " (" + c.message + ")") }
    apply_fails(m, "without blkid", swap(f, "128MiB"), "'blkid' is not installed")?
    sh(m, "p=$(command -v blkid.cw) && mv $p $(dirname $p)/blkid")?
    active(m, f, 96)?

    // --- a file system that is too small keeps the swap it has ------------------
    let big = m.apply_resource(key(), swap(f, "1TiB"))?
    if big.status != "error" || !big.message.contains("no room") { return Err(vm + ": expected an error about the room, got " + big.status + " (" + big.message + ")") }
    active(m, f, 96)?

    // --- a write that fails keeps the swap it has -------------------------------
    // dd writes everything and then fails, as it does on a disk that fills up
    let broken = "cp /usr/bin/dd /root/cw-dd && printf '#!/bin/sh\\n/root/cw-dd \"$@\"\\necho cw-broken >&2\\nexit 1\\n' > /root/cw-dd-broken && chmod 755 /root/cw-dd-broken && mount --bind /root/cw-dd-broken /usr/bin/dd"
    let repaired = "umount /usr/bin/dd"
    sh(m, broken)?
    apply_fails(m, "a write that fails", swap(f, "128MiB"), "cw-broken")?
    active(m, f, 96)?
    expect(m, "no temporary file is left", "ls -A /mnt/cw", "lost+found\nswapfile")?

    // --- no room for the old file and the new one at the same time --------------
    sh(m, "fallocate -l $(( $(df -P -k /mnt/cw | tail -n 1 | awk '{{ print $4 }}') - 65536 ))KiB /mnt/cw/filler")?
    apply_fails(m, "a write that fails on a full disk", swap(f, "128MiB"), "cw-broken")?
    active(m, f, 96)?
    sh(m, repaired)?
    converge(m, key(), "larger on a full disk", swap(f, "128MiB"))?
    active(m, f, 128)?
    converge(m, key(), "smaller on a full disk", swap(f, "96MiB"))?
    active(m, f, 96)?
    sh(m, "rm /mnt/cw/filler")?

    // --- a file that is not swap is data ------------------------------------------
    sh(m, "echo keep > /mnt/cw/data && ln -s swapfile /mnt/cw/link")?
    refused(m, key(), "replace data", swap("/mnt/cw/data", "32MiB"), "allow_reformat")?
    refused(m, key(), "delete data", Value::Map(#{ "path": s("/mnt/cw/data"), "ensure": s("absent") }), "allow_reformat")?
    refused(m, key(), "a symbolic link", swap("/mnt/cw/link", "32MiB"), "not a regular file")?
    expect(m, "the data is still there", "cat /mnt/cw/data", "keep")?
    converge(m, key(), "replace data, allowed", Value::Map(#{ "path": s("/mnt/cw/data"), "size": s("32MiB"), "allow_reformat": yes() }))?
    active(m, "/mnt/cw/data", 32)?
    converge(m, key(), "a path with a space", swap("/mnt/cw/swap file", "32MiB"))?
    active(m, "/mnt/cw/swap file", 32)?

    // --- absent --------------------------------------------------------------------
    for p in [f, "/mnt/cw/data", "/mnt/cw/swap file"] {
        converge(m, key(), "remove " + p, Value::Map(#{ "path": s(p), "ensure": s("absent") }))?
    }
    expect(m, "nothing is left", "grep -c /mnt/cw /proc/swaps; ls -A /mnt/cw", "0\nlink\nlost+found")?

    // --- xfs and btrfs ---------------------------------------------------------------
    sh(m, "mkdir -p /mnt/cwx && umount /mnt/cw && mkfs.xfs -q -f " + d1 + " && mount " + d1 + " /mnt/cwx")?
    converge(m, key(), "on xfs", swap("/mnt/cwx/swapfile", "64MiB"))?
    active(m, "/mnt/cwx/swapfile", 64)?
    sh(m, "mkdir -p /mnt/cwb && mkfs.btrfs -q " + d2 + " && mount " + d2 + " /mnt/cwb")?
    converge(m, key(), "on btrfs", swap("/mnt/cwb/swapfile", "64MiB"))?
    active(m, "/mnt/cwb/swapfile", 64)
}

fn run(lab: Lab) -> Result[bool, string] {
    exercise(lab, "ubuntu01")?
    exercise(lab, "fedora01")
}
