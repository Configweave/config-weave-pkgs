// Scenario driver for linux_storage.partition and filesystem on two blank
// data disks of 4 and 3 GiB (tests/disk-lab), on Ubuntu and Fedora.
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

fn part() -> string { "linux_storage.partition" }

fn fsys() -> string { "linux_storage.filesystem" }

// "<table> <start MiB> <size MiB> <type> <name>" of a partition, read from
// the disk by blkid.
fn describe(m: Machine, dev: string) -> Result[string, string] {
    sh(m, "eval \"$(blkid -p -o udev " + dev + " | grep '^ID_PART_ENTRY_' | sed 's/=\\(.*\\)/=\"\\1\"/')\"; " +
        "echo $ID_PART_ENTRY_SCHEME $((ID_PART_ENTRY_OFFSET / 2048)) $((ID_PART_ENTRY_SIZE / 2048)) $ID_PART_ENTRY_TYPE $ID_PART_ENTRY_NAME")
}

fn expect_part(m: Machine, dev: string, want: string) -> Result[bool, string] {
    let got = describe(m, dev)?
    if got != want { return Err(m.name() + ": " + dev + " is '" + got + "', expected '" + want + "'") }
    Ok(true)
}

fn fs_of(dev: string) -> string { "blkid -p -o value -s TYPE " + dev + "; blkid -p -o value -s LABEL " + dev }

fn exercise(lab: Lab, vm: string) -> Result[bool, string] {
    let m = lab.machine(vm)?
    tools(m)?
    let d1 = data_disk(m, 4)?
    let d2 = data_disk(m, 3)?
    let p1 = d1 + "1"
    let p2 = d1 + "2"
    let p3 = d1 + "3"
    let linux = "0fc63daf-8483-4772-8e79-3d69d8477de4"
    lab.log(vm + ": data disks " + d1 + " and " + d2)

    // --- the system disk is never cleared, whatever the step allows ----------
    let root = sh(m, "src=$(findmnt -nvo SOURCE /); lsblk -nsrpo NAME,TYPE $src | awk '$2 == \"disk\" {{ print $1 }}'")?
    let before = sh(m, "sfdisk --dump " + root)?
    refused(m, part(), "clear the system disk", Value::Map(#{ "disk": s(root), "number": Value::Int(1), "partition_style": s("mbr"), "allow_reformat": yes(), "allow_clear_other_partitions": yes() }), "is refused, because")?
    refused(m, fsys(), "format the system disk", Value::Map(#{ "device": s(root), "allow_reformat": yes() }), "disk with partitions")?
    refused(m, fsys(), "wipe the system disk", Value::Map(#{ "device": s(root), "ensure": s("absent"), "allow_reformat": yes() }), "disk with partitions")?
    expect(m, "the system disk is unchanged", "sfdisk --dump " + root, before)?

    // --- what an earlier step can bring ----------------------------------------
    without_tool(m, "sfdisk", part(), Value::Map(#{ "disk": s(d1), "number": Value::Int(1) }))?
    without_tool(m, "blkid", fsys(), Value::Map(#{ "device": s(d1) }))?
    apply_fails(m, part(), "missing disk", Value::Map(#{ "disk": s("/dev/cw-none"), "number": Value::Int(1) }), "there is no disk")?
    apply_fails(m, fsys(), "missing device", Value::Map(#{ "device": s("/dev/cw-none") }), "there is no device /dev/cw-none")?

    // --- bad parameters --------------------------------------------------------
    refused(m, part(), "bad size", Value::Map(#{ "disk": s(d1), "number": Value::Int(1), "size": s("10G") }), "invalid 'size'")?
    refused(m, part(), "logical partition", Value::Map(#{ "disk": s(d1), "number": Value::Int(5), "partition_style": s("mbr") }), "primary")?
    refused(m, part(), "name on MBR", Value::Map(#{ "disk": s(d1), "number": Value::Int(1), "partition_style": s("mbr"), "name": s("x") }), "needs partition_style")?
    refused(m, part(), "too large", Value::Map(#{ "disk": s(d1), "number": Value::Int(1), "size": s("1TiB") }), "no room")?
    already(m, part(), "no partition to remove on a blank disk", Value::Map(#{ "disk": s(d1), "number": Value::Int(1), "ensure": s("absent") }))?
    expect(m, "the disk is still blank", "wipefs " + d1, "")?

    // --- a blank disk gets a table and a partition, which gets ext4 -----------
    let c = m.check_resource(fsys(), Value::Map(#{ "device": s("/dev/disk/by-partlabel/cw-data") }))?
    if c.status != "not_configured" { return Err(vm + ": a device that does not exist yet: expected not_configured, got " + c.status) }
    converge(m, part(), "first partition", Value::Map(#{ "disk": s(d1), "number": Value::Int(1), "size": s("1GiB"), "name": s("cw-data") }))?
    expect_part(m, p1, "gpt 1 1024 " + linux + " cw-data")?
    let ext4 = Value::Map(#{ "device": s("/dev/disk/by-partlabel/cw-data"), "label": s("cwext"), "mkfs_options": Value::List([s("-m"), s("1")]) })
    converge(m, fsys(), "ext4", ext4)?
    expect(m, "ext4", fs_of(p1), "ext4\ncwext")?
    expect(m, "mkfs_options reach mkfs", "dumpe2fs -h " + p1 + " 2>/dev/null | awk -F: '/^Block count/ {{ b = $2 }} /^Reserved block count/ {{ r = $2 }} END {{ print int(r * 100 / b + 0.5) }}'", "1")?
    sh(m, "mkdir -p /mnt/cw1 && mount " + p1 + " /mnt/cw1 && echo keep > /mnt/cw1/file && sync")?

    // --- more partitions on the disk while the first one is mounted -----------
    converge(m, part(), "second partition", Value::Map(#{ "disk": s(d1), "number": Value::Int(2), "size": s("512MiB"), "type": s("efi"), "name": s("cw esp") }))?
    expect_part(m, p2, "gpt 1025 512 c12a7328-f81f-11d2-ba4b-00a0c93ec93b cw\\x20esp")?
    converge(m, part(), "the rest of the disk", Value::Map(#{ "disk": s(d1), "number": Value::Int(3) }))?
    expect_part(m, p3, "gpt 1537 2558 " + linux)?
    already(m, part(), "an existing partition keeps its type and name", Value::Map(#{ "disk": s(d1), "number": Value::Int(2) }))?
    converge(m, part(), "type and name of a mounted partition", Value::Map(#{ "disk": s(d1), "number": Value::Int(1), "size": s("1GiB"), "type": s("lvm"), "name": s("cw-renamed") }))?
    expect_part(m, p1, "gpt 1 1024 e6d6d379-f507-44c2-a23c-238f2a3df928 cw-renamed")?

    apply_fails(m, part(), "no room for one more", Value::Map(#{ "disk": s(d1), "number": Value::Int(4), "size": s("1GiB") }), "no room for partition 4")?
    refused(m, part(), "larger than the disk", Value::Map(#{ "disk": s(d1), "number": Value::Int(4), "size": s("1TiB") }), "no room for partition 4")?

    // --- labels change in place, mounted and not -------------------------------
    converge(m, fsys(), "ext4 label, mounted", Value::Map(#{ "device": s(p1), "label": s("cwext2") }))?
    converge(m, fsys(), "vfat", Value::Map(#{ "device": s(p2), "file_system": s("vfat"), "label": s("CWESP") }))?
    converge(m, fsys(), "vfat label", Value::Map(#{ "device": s(p2), "file_system": s("vfat"), "label": s("CW ESP2") }))?
    expect(m, "vfat", fs_of(p2), "vfat\nCW ESP2")?
    refused(m, fsys(), "vfat label in lower case", Value::Map(#{ "device": s(p2), "file_system": s("vfat"), "label": s("low") }), "upper case")?
    converge(m, fsys(), "btrfs", Value::Map(#{ "device": s(p3), "file_system": s("btrfs"), "label": s("cwbtr") }))?
    converge(m, fsys(), "btrfs label", Value::Map(#{ "device": s(p3), "file_system": s("btrfs"), "label": s("cwbtr2") }))?
    sh(m, "mkdir -p /mnt/cw3 && mount " + p3 + " /mnt/cw3")?
    converge(m, fsys(), "btrfs label, mounted", Value::Map(#{ "device": s(p3), "file_system": s("btrfs"), "label": s("cwbtr3") }))?
    expect(m, "btrfs", fs_of(p3), "btrfs\ncwbtr3")?
    refused(m, fsys(), "wipe a mounted btrfs", Value::Map(#{ "device": s(p3), "ensure": s("absent"), "allow_reformat": yes() }), "mounted at /mnt/cw3")?
    sh(m, "umount /mnt/cw3")?

    // --- data is refused without the permission, and always while mounted ------
    let xfs = Value::Map(#{ "device": s(p1), "file_system": s("xfs"), "label": s("cwxfs") })
    let xfs_ok = Value::Map(#{ "device": s(p1), "file_system": s("xfs"), "label": s("cwxfs"), "allow_reformat": yes() })
    refused(m, fsys(), "format a mounted device", xfs_ok, "mounted at /mnt/cw1")?
    refused(m, part(), "remove a mounted partition", Value::Map(#{ "disk": s(d1), "number": Value::Int(1), "ensure": s("absent"), "allow_reformat": yes() }), "mounted at /mnt/cw1")?
    refused(m, part(), "resize a mounted partition", Value::Map(#{ "disk": s(d1), "number": Value::Int(1), "size": s("512MiB"), "allow_reformat": yes() }), "mounted at /mnt/cw1")?
    sh(m, "umount /mnt/cw1")?
    refused(m, fsys(), "format a device with data", xfs, "allow_reformat")?
    refused(m, fsys(), "wipe a device with data", Value::Map(#{ "device": s(p1), "ensure": s("absent") }), "allow_reformat")?
    refused(m, part(), "remove a partition with data", Value::Map(#{ "disk": s(d1), "number": Value::Int(1), "ensure": s("absent") }), "allow_reformat")?
    refused(m, part(), "resize a partition with data", Value::Map(#{ "disk": s(d1), "number": Value::Int(1), "size": s("512MiB") }), "allow_reformat")?
    expect(m, "the data is still there", "mount " + p1 + " /mnt/cw1 && cat /mnt/cw1/file && umount /mnt/cw1", "keep")?
    expect(m, "ext4 label", fs_of(p1), "ext4\ncwext2")?

    // --- active swap and a device mapper volume count as in use ----------------
    sh(m, "wipefs -aq " + p2 + " && mkswap -q " + p2 + " && swapon " + p2)?
    refused(m, fsys(), "format active swap", Value::Map(#{ "device": s(p2), "allow_reformat": yes() }), "active swap")?
    sh(m, "swapoff " + p2 + " && echo 0 204800 linear " + p2 + " 0 | dmsetup create cwmap")?
    refused(m, part(), "remove a partition under device mapper", Value::Map(#{ "disk": s(d1), "number": Value::Int(2), "ensure": s("absent"), "allow_reformat": yes() }), "in use by dm-")?
    sh(m, "dmsetup remove cwmap")?

    // --- replaced when allowed -------------------------------------------------
    converge(m, fsys(), "ext4 to xfs", xfs_ok)?
    converge(m, fsys(), "xfs label", Value::Map(#{ "device": s(p1), "file_system": s("xfs"), "label": s("cwxfs2") }))?
    sh(m, "mount " + p1 + " /mnt/cw1 && echo keep > /mnt/cw1/file")?
    converge(m, fsys(), "xfs label, mounted", Value::Map(#{ "device": s(p1), "file_system": s("xfs"), "label": s("cwxfs3") }))?
    let r = m.apply_resource(fsys(), Value::Map(#{ "device": s(p1), "file_system": s("xfs"), "label": s("cw xfs") }))?
    if r.status != "error" || !r.message.contains("with a space") { return Err(vm + ", xfs label with a space, mounted: expected an error, got " + r.status + " (" + r.message + ")") }
    expect(m, "xfs", fs_of(p1), "xfs\ncwxfs3")?
    converge(m, part(), "another size", Value::Map(#{ "disk": s(d1), "number": Value::Int(2), "size": s("256MiB"), "allow_reformat": yes() }))?
    expect_part(m, p2, "gpt 1025 256 c12a7328-f81f-11d2-ba4b-00a0c93ec93b cw\\x20esp")?
    expect(m, "a partition that was made again is blank", "wipefs " + p2, "")?
    converge(m, part(), "remove a partition", Value::Map(#{ "disk": s(d1), "number": Value::Int(3), "ensure": s("absent"), "allow_reformat": yes() }))?
    expect(m, "partitions left", "sfdisk --dump " + d1 + " | grep -c '^/dev/'; test ! -e " + p3 + " && cat /mnt/cw1/file", "2\nkeep")?
    converge(m, part(), "a partition where a file system was", Value::Map(#{ "disk": s(d1), "number": Value::Int(3) }))?
    expect(m, "the new partition is blank", "wipefs " + p3, "")?
    // a type this package has no symbol for, and a name it would not set
    sh(m, "sfdisk -q --no-reread --part-type " + d1 + " 3 933AC7E1-2EB4-4F13-B844-0E14E2AEF915 && sfdisk -q --no-reread --part-label " + d1 + " 3 'cw \"q\" /x' && udevadm settle")?
    converge(m, part(), "another size keeps any type and name", Value::Map(#{ "disk": s(d1), "number": Value::Int(3), "size": s("512MiB"), "allow_reformat": yes() }))?
    expect(m, "type and name after another size", "sfdisk --part-type " + d1 + " 3; sfdisk --part-label " + d1 + " 3", "933AC7E1-2EB4-4F13-B844-0E14E2AEF915\ncw \"q\" /x")?
    // a name that sfdisk could take for options
    sh(m, "sfdisk -q --no-reread --part-label -- " + d1 + " 3 -foo && udevadm settle")?
    converge(m, part(), "another size keeps a name with a hyphen in front", Value::Map(#{ "disk": s(d1), "number": Value::Int(3), "size": s("256MiB"), "allow_reformat": yes() }))?
    expect(m, "name with a hyphen after another size", "sfdisk --part-label " + d1 + " 3", "-foo")?
    sh(m, "umount /mnt/cw1")?
    converge(m, fsys(), "wipe a file system", Value::Map(#{ "device": s(p1), "ensure": s("absent"), "allow_reformat": yes() }))?
    expect(m, "the device is blank", "wipefs " + p1, "")?

    // --- another partition style clears the disk --------------------------------
    refused(m, part(), "mbr over gpt", Value::Map(#{ "disk": s(d1), "number": Value::Int(1), "partition_style": s("mbr"), "allow_reformat": yes() }), "partition 2 ('cw esp', 256 MiB), partition 3")?
    expect(m, "the table is unchanged", "sfdisk --dump " + d1 + " | grep -c '^/dev/'", "3")?
    converge(m, part(), "mbr over gpt, allowed", Value::Map(#{ "disk": s(d1), "number": Value::Int(1), "size": s("1GiB"), "partition_style": s("mbr"), "allow_reformat": yes(), "allow_clear_other_partitions": yes() }))?
    expect_part(m, p1, "dos 1 1024 0x83")?
    expect(m, "only the new partition is left", "sfdisk --dump " + d1 + " | grep -c '^/dev/'; ls " + d1 + "?", "1\n" + p1)?
    converge(m, part(), "second MBR partition", Value::Map(#{ "disk": s(d1), "number": Value::Int(2), "partition_style": s("mbr"), "type": s("swap") }))?
    expect_part(m, p2, "dos 1025 3071 0x82")?
    sh(m, "sfdisk -q --part-type " + d1 + " 2 e && udevadm settle")?
    converge(m, part(), "another size on MBR", Value::Map(#{ "disk": s(d1), "number": Value::Int(2), "size": s("512MiB"), "partition_style": s("mbr"), "allow_reformat": yes() }))?
    expect_part(m, p2, "dos 1025 512 0xe")?

    // --- each device of a mounted btrfs is in use, not only the first one -------
    sh(m, "mkfs.btrfs -q " + p1 + " " + d2 + " && mount " + p1 + " /mnt/cw3")?
    let on_d2 = Value::Map(#{ "device": s(d2), "allow_reformat": yes() })
    refused(m, fsys(), "format the second device of a mounted btrfs", on_d2, "mounted at /mnt/cw3")?
    refused(m, part(), "partition the second device of a mounted btrfs", Value::Map(#{ "disk": s(d2), "number": Value::Int(1), "allow_reformat": yes() }), "mounted at /mnt/cw3")?
    converge(m, fsys(), "btrfs label through the second device, mounted", Value::Map(#{ "device": s(d2), "file_system": s("btrfs"), "label": s("cwtwo") }))?
    sh(m, "umount /mnt/cw3 && wipefs -aq " + p1 + " && wipefs -aq " + d2)?

    // --- a file system on a whole disk is data for partition -------------------
    converge(m, fsys(), "a whole disk", Value::Map(#{ "device": s(d2) }))?
    refused(m, part(), "partition a disk with a file system", Value::Map(#{ "disk": s(d2), "number": Value::Int(1) }), "it holds ext4")?
    converge(m, part(), "partition it, allowed", Value::Map(#{ "disk": s(d2), "number": Value::Int(1), "allow_reformat": yes() }))?
    expect_part(m, d2 + "1", "gpt 1 3070 " + linux)?
    refused(m, fsys(), "format a disk with partitions", Value::Map(#{ "device": s(d2), "allow_reformat": yes() }), "disk with partitions")
}

fn run(lab: Lab) -> Result[bool, string] {
    exercise(lab, "ubuntu01")?
    exercise(lab, "fedora01")
}
