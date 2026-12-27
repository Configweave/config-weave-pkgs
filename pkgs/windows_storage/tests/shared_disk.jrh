// Scenario driver for windows_storage.volume on a data disk that holds a
// second partition (tests/disk-lab). Each case lays out a disk with E: and
// P:, runs one step that names only E: (or a free letter), and then looks
// for the file on P:. Every case runs, so one failure shows the whole set.
// Then the clear is allowed with allow_clear_other_partitions. The last part
// does the same on a disk with P: as its only partition.
// The disk is selected by number, because vmlab can give all disks of a VM
// the same UniqueId.

use testlab
use value

fn key() -> string { "windows_storage.volume" }

fn s(v: string) -> Value { Value::String(v) }

fn ps(m: Machine, script: string) -> Result[string, string] {
    let r = m.powershell("$ErrorActionPreference='Stop'; $ProgressPreference='SilentlyContinue'; " + script)?
    if r.exit_code != 0 { return Err("powershell failed: " + r.stderr.trim()) }
    Ok(r.stdout.trim())
}

// A freshly booted guest's vmlab agent can drop the channel on its first
// execs while it settles, so the first contact is retried until a trivial
// command answers.
fn settle(m: Machine) -> Result[bool, string] {
    for i in 0..30 {
        if let Ok(r) = m.powershell("'ok'") {
            if r.stdout.trim() == "ok" { return Ok(true) }
        }
        if let Err(_) = m.wait_ready(60) { }
    }
    Err(m.name() + ": the guest agent never answered a command")
}

// Data disk number `id` as GPT with E: (1 GiB, "Data") and P: ("Keep"), both NTFS
// with 4K clusters, and a file on P:.
fn lay_out(m: Machine, id: string) -> Result[string, string] {
    ps(m, "$n = " + id + "; $d = Get-Disk -Number $n; " +
        "if ($d.IsBoot -or $d.IsSystem) {{ throw ('disk ' + $n + ' is the boot or system disk') }}; " +
        "if ($d.IsOffline) {{ Set-Disk -Number $n -IsOffline $false }}; if ($d.IsReadOnly) {{ Set-Disk -Number $n -IsReadOnly $false }}; " +
        "if ([string]$d.PartitionStyle -ne 'RAW') {{ Clear-Disk -Number $n -RemoveData -RemoveOEM -Confirm:$false }}; " +
        "Initialize-Disk -Number $n -PartitionStyle GPT; " +
        "New-Partition -DiskNumber $n -Size 1GB -DriveLetter E | Format-Volume -FileSystem NTFS -AllocationUnitSize 4096 -NewFileSystemLabel Data -Confirm:$false -Force | Out-Null; " +
        "New-Partition -DiskNumber $n -UseMaximumSize -DriveLetter P | Format-Volume -FileSystem NTFS -AllocationUnitSize 4096 -NewFileSystemLabel Keep -Confirm:$false -Force | Out-Null; " +
        "[IO.File]::WriteAllText('P:\\keep.txt', 'keep')")
}

// E: as in lay_out, and a second partition of a GPT type, with no letter.
fn single(m: Machine, id: string, gpt_type: string) -> Result[string, string] {
    lay_out(m, id)?
    ps(m, "$n = " + id + "; Remove-Partition -DriveLetter P -Confirm:$false; New-Partition -DiskNumber $n -Size 500MB -GptType '" + gpt_type + "' | Out-Null")
}

// P: as in lay_out, as the only partition of the disk.
fn only_p(m: Machine, id: string) -> Result[string, string] {
    lay_out(m, id)?
    ps(m, "Remove-Partition -DriveLetter E -Confirm:$false")
}

// A step for the free letter H: that does not match P:, so P: must be cleared.
fn drifted_h(id: string, allow: bool, allow_others: bool) -> Map[string, Value] {
    #{ "disk": s(id), "drive_letter": s("H"), "label": s("Data"), "allocation_unit_size": Value::Int(65536), "allow_reformat": Value::Bool(allow), "allow_clear_other_partitions": Value::Bool(allow_others) }
}

// drifted_h fails without both parameters, names the partition with `needle`
// and the missing parameter, and changes nothing. Returns what went wrong.
fn refuses_h(lab: Lab, m: Machine, id: string, name: string, needle: string) -> Result[List[string], string] {
    let bad: List[string] = []
    let before = layout(m, id)?
    let cases = [[false, false], [false, true], [true, false]]
    for c in cases {
        let allow = c.get(0).unwrap_or(false)
        let others = c.get(1).unwrap_or(false)
        let missing = if others { "allow_reformat = true" } else { "allow_clear_other_partitions = true" }
        let what = name + ", allow_reformat = " + str(allow) + ", allow_clear_other_partitions = " + str(others)
        let k = m.check_resource(key(), Value::Map(drifted_h(id, allow, others)))?
        let a = m.apply_resource(key(), Value::Map(drifted_h(id, allow, others)))?
        let same = layout(m, id)? == before
        lab.log(what + ": check " + k.status + ", apply " + a.status + " (" + a.message + "); disk unchanged: " + str(same))
        if !same { bad.push(what + ": the disk was changed (" + a.status + ")") }
        if k.status != "error" || !k.message.contains(needle) || !k.message.contains(missing) { bad.push(what + ": check: " + k.status + " (" + k.message + ")") }
        if a.status != "error" || !a.message.contains(needle) || !a.message.contains(missing) { bad.push(what + ": apply: " + a.status + " (" + a.message + ")") }
    }
    Ok(bad)
}

// Everything a refused step must leave as it is.
fn layout(m: Machine, id: string) -> Result[string, string] {
    ps(m, "[string](Get-Disk -Number " + id + ").PartitionStyle + '|' + (@(Get-Partition -DiskNumber " + id + " | ForEach-Object {{ [string]$_.PartitionNumber + ':' + $_.Guid + ':' + $_.Size + ':' + ($_ | Get-Volume -ErrorAction SilentlyContinue).UniqueId }}) -join ',')")
}

// The step failed, and its message names P: and the parameter.
fn names_p(status: string, message: string) -> bool {
    status == "error" && message.contains("(P:, label 'Keep'") && message.contains("allow_clear_other_partitions = true")
}

// check, apply, apply: the three-run protocol a `test` step gets.
fn converge(m: Machine, what: string, props: Map[string, Value]) -> Result[bool, string] {
    let c = m.check_resource(key(), Value::Map(props))?
    if c.status != "not_configured" { return Err(what + ": expected not_configured on check, got " + c.status + " (" + c.message + ")") }
    let a = m.apply_resource(key(), Value::Map(props))?
    if a.status != "configured" { return Err(what + ": expected configured on first apply, got " + a.status + " (" + a.message + ")") }
    let b = m.apply_resource(key(), Value::Map(props))?
    if b.status != "already_configured" { return Err(what + ": expected already_configured on second apply, got " + b.status + " (" + b.message + ")") }
    Ok(true)
}

fn kept(m: Machine) -> Result[bool, string] {
    Ok(ps(m, "[IO.File]::Exists('P:\\keep.txt')")? == "True")
}

fn run(lab: Lab) -> Result[bool, string] {
    let m = lab.machine("disk01")?
    settle(m)?
    let id = ps(m, "[string](Get-Disk | Where-Object {{ [string]$_.PartitionStyle -eq 'RAW' }} | Sort-Object Number | Select-Object -First 1).Number")?
    if id == "" { return Err("found no blank data disk") }

    let names = ["cluster size drift", "file system drift", "partition style drift", "ensure = :absent", "a free letter on the selected disk"]
    let steps = [
        #{ "disk": s(id), "drive_letter": s("E"), "label": s("Data"), "allocation_unit_size": Value::Int(65536) },
        #{ "disk": s(id), "drive_letter": s("E"), "label": s("Data"), "file_system": s("refs") },
        #{ "disk": s(id), "drive_letter": s("E"), "label": s("Data"), "partition_style": s("mbr") },
        #{ "disk": s(id), "drive_letter": s("E"), "ensure": s("absent") },
        #{ "disk": s(id), "drive_letter": s("H"), "label": s("Data") }
    ]
    let bad: List[string] = []
    for i in 0..5 {
        let name = names.get(i).unwrap_or("")
        let props = steps.get(i).unwrap_or(#{})
        if let Err(e) = lay_out(m, id) { return Err(name + ": layout: " + e + " (failed so far: " + bad.join(" | ") + ")") }
        let before = layout(m, id)?
        for allow in [false, true] {
            props.insert("allow_reformat", Value::Bool(allow))
            let what = name + ", allow_reformat = " + str(allow)
            let c = m.check_resource(key(), Value::Map(props))?
            let a = m.apply_resource(key(), Value::Map(props))?
            let ok = kept(m)?
            lab.log(what + ": check " + c.status + ", apply " + a.status + " (" + a.message + "); P: kept: " + str(ok))
            if !ok {
                bad.push(what + ": P: was lost (" + a.status + ")")
            } else if !names_p(c.status, c.message) || !names_p(a.status, a.message) {
                bad.push(what + ": check and apply must fail and name P: and the parameter: check " + c.status + " (" + c.message + "), apply " + a.status + " (" + a.message + ")")
            } else if layout(m, id)? != before {
                bad.push(what + ": the refused step changed the disk")
            }
        }
        // The second parameter alone allows nothing.
        props.insert("allow_reformat", Value::Bool(false))
        props.insert("allow_clear_other_partitions", Value::Bool(true))
        let a = m.apply_resource(key(), Value::Map(props))?
        if a.status != "error" || !kept(m)? { bad.push(name + ", without allow_reformat: " + a.status + " (" + a.message + ")") }
    }
    if bad.len() > 0 { return Err(bad.join(" | ")) }

    // --- an offline disk: refused, and still offline ---------------------------
    lay_out(m, id)?
    ps(m, "Set-Disk -Number " + id + " -IsOffline $true")?
    let free = #{ "disk": s(id), "drive_letter": s("H"), "label": s("Data"), "allow_reformat": Value::Bool(true) }
    let a = m.apply_resource(key(), Value::Map(free))?
    lab.log("offline disk: " + a.status + " (" + a.message + ")")
    let offline = ps(m, "[string](Get-Disk -Number " + id + ").IsOffline")?
    ps(m, "Set-Disk -Number " + id + " -IsOffline $false; Set-Disk -Number " + id + " -IsReadOnly $false")?
    let there = ps(m, "(@(Get-Partition -DiskNumber " + id + " | Get-Volume | ForEach-Object {{ $_.FileSystemLabel }} | Sort-Object) -join ',')")?
    if a.status != "error" || !a.message.contains("allow_clear_other_partitions = true") || there != "Data,Keep" || offline != "True" {
        return Err("offline disk: " + a.status + " (" + a.message + "), volumes " + there + ", offline " + offline)
    }

    // --- a partition without a letter, of a type Windows does not know ---------
    single(m, id, "{{0fc63daf-8483-4772-8e79-3d69d8477de4}}")?
    let before = layout(m, id)?
    let drift = #{ "disk": s(id), "drive_letter": s("E"), "label": s("Data"), "allocation_unit_size": Value::Int(65536), "allow_reformat": Value::Bool(true) }
    let a = m.apply_resource(key(), Value::Map(drift))?
    lab.log("no drive letter: " + a.status + " (" + a.message + ")")
    if a.status != "error" || !a.message.contains("no drive letter") { return Err("no drive letter: " + a.status + " (" + a.message + ")") }
    if layout(m, id)? != before { return Err("no drive letter: the refused step changed the disk") }

    // --- a recovery partition is not data: allow_reformat is enough ------------
    single(m, id, "{{de94bba4-06d1-4d40-a16a-bfd50179d6ac}}")?
    converge(m, "recovery partition", drift)?

    // --- the second parameter allows the clear, and P: is gone ------------------
    lay_out(m, id)?
    drift.insert("allow_clear_other_partitions", Value::Bool(true))
    converge(m, "allowed reformat", drift)?
    let got = ps(m, "$v = Get-Volume -DriveLetter E; [string]$v.AllocationUnitSize + '|' + [bool](Get-Partition -DriveLetter P -ErrorAction SilentlyContinue)")?
    if got != "65536|False" { return Err("after the allowed reformat: " + got) }

    lay_out(m, id)?
    converge(m, "allowed absent", #{ "disk": s(id), "drive_letter": s("E"), "ensure": s("absent"), "allow_reformat": Value::Bool(true), "allow_clear_other_partitions": Value::Bool(true) })?
    let style = ps(m, "[string](Get-Disk -Number " + id + ").PartitionStyle")?
    if style != "RAW" { return Err("after the allowed ensure = :absent the disk is " + style) }

    lay_out(m, id)?
    free.insert("allow_clear_other_partitions", Value::Bool(true))
    converge(m, "allowed free letter", free)?
    if kept(m)? { return Err("after the allowed free letter P: is still there") }

    // --- P: is the only partition, and the step names a free letter ------------
    only_p(m, id)?
    let bad = refuses_h(lab, m, id, "only P:", "(P:, label 'Keep'")?
    if !kept(m)? { bad.push("only P:: the file on P: was lost") }

    // --- ... also when that partition has no drive letter ----------------------
    only_p(m, id)?
    ps(m, "Get-Partition -DriveLetter P | Remove-PartitionAccessPath -AccessPath 'P:\\'")?
    for b in refuses_h(lab, m, id, "only partition, no letter", "(no drive letter, label 'Keep'")? { bad.push(b) }
    if bad.len() > 0 { return Err(bad.join(" | ")) }
    ps(m, "Get-Partition -DiskNumber " + id + " | Where-Object {{ ($_ | Get-Volume -ErrorAction SilentlyContinue).FileSystemLabel -eq 'Keep' }} | Set-Partition -NewDriveLetter P")?
    if !kept(m)? { return Err("only partition, no letter: the file on it was lost") }

    // --- a matching volume is moved in place, with no parameter ----------------
    converge(m, "move in place", #{ "disk": s(id), "drive_letter": s("H"), "label": s("Keep") })?
    let moved = ps(m, "[string][IO.File]::Exists('H:\\keep.txt') + '|' + [bool](Get-Partition -DriveLetter P -ErrorAction SilentlyContinue)")?
    if moved != "True|False" { return Err("after the move in place: " + moved) }

    // --- both parameters allow the clear ---------------------------------------
    only_p(m, id)?
    converge(m, "only P:, allowed", drifted_h(id, true, true))?
    let got = ps(m, "[string](Get-Volume -DriveLetter H).AllocationUnitSize + '|' + [IO.File]::Exists('H:\\keep.txt') + '|' + [bool](Get-Partition -DriveLetter P -ErrorAction SilentlyContinue)")?
    if got != "65536|False|False" { return Err("only P:, allowed: " + got) }

    // --- a disk with only a recovery partition needs only allow_reformat -------
    single(m, id, "{{de94bba4-06d1-4d40-a16a-bfd50179d6ac}}")?
    ps(m, "Remove-Partition -DriveLetter E -Confirm:$false")?
    converge(m, "only a recovery partition", drifted_h(id, true, false))?
    Ok(true)
}
