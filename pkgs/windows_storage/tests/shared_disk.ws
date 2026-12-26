// Scenario driver for windows_storage.volume on a data disk that holds a
// second partition (tests/disk-lab). Each case lays out a disk with E: and
// P:, runs one step that names only E: (or a free letter), and then looks
// for the file on P:. Every case runs, so one failure shows the whole set.

use testlab
use value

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

// Data disk `id` as GPT with E: (1 GiB, "Data") and P: ("Keep"), both NTFS
// with 4K clusters, and a file on P:.
fn lay_out(m: Machine, id: string) -> Result[string, string] {
    ps(m, "$m = @(Get-Disk | Where-Object {{ $_.UniqueId -eq '" + id + "' }}); " +
        "if ($m.Count -ne 1 -or $m[0].IsBoot -or $m[0].IsSystem) {{ " +
        "throw ('" + id + " is not one data disk: ' + ((Get-Disk | Sort-Object Number | ForEach-Object {{ '' + $_.Number + ' id=' + $_.UniqueId + ' style=' + $_.PartitionStyle + ' boot=' + $_.IsBoot + ' system=' + $_.IsSystem }}) -join '; ')) }}; " +
        "$d = $m[0]; $n = $d.Number; " +
        "if ($d.IsOffline) {{ Set-Disk -Number $n -IsOffline $false }}; if ($d.IsReadOnly) {{ Set-Disk -Number $n -IsReadOnly $false }}; " +
        "if ([string]$d.PartitionStyle -ne 'RAW') {{ Clear-Disk -Number $n -RemoveData -RemoveOEM -Confirm:$false }}; " +
        "Initialize-Disk -Number $n -PartitionStyle GPT; " +
        "New-Partition -DiskNumber $n -Size 1GB -DriveLetter E | Format-Volume -FileSystem NTFS -AllocationUnitSize 4096 -NewFileSystemLabel Data -Confirm:$false -Force | Out-Null; " +
        "New-Partition -DiskNumber $n -UseMaximumSize -DriveLetter P | Format-Volume -FileSystem NTFS -AllocationUnitSize 4096 -NewFileSystemLabel Keep -Confirm:$false -Force | Out-Null; " +
        "[IO.File]::WriteAllText('P:\\keep.txt', 'keep')")
}

fn kept(m: Machine) -> Result[bool, string] {
    Ok(ps(m, "[IO.File]::Exists('P:\\keep.txt')")? == "True")
}

fn run(lab: Lab) -> Result[bool, string] {
    let m = lab.machine("disk01")?
    settle(m)?
    let id = ps(m, "[string](Get-Disk | Where-Object {{ [string]$_.PartitionStyle -eq 'RAW' }} | Sort-Object Number | Select-Object -First 1).UniqueId")?
    if id == "" { return Err("found no blank data disk") }

    let names = ["cluster size drift", "partition style drift", "ensure = :absent", "a free letter on the selected disk"]
    let steps = [
        #{ "disk": s(id), "drive_letter": s("E"), "label": s("Data"), "allocation_unit_size": Value::Int(65536) },
        #{ "disk": s(id), "drive_letter": s("E"), "label": s("Data"), "partition_style": s("mbr") },
        #{ "disk": s(id), "drive_letter": s("E"), "ensure": s("absent") },
        #{ "disk": s(id), "drive_letter": s("H"), "label": s("Data") }
    ]
    let lost: List[string] = []
    for i in 0..4 {
        let name = names.get(i).unwrap_or("")
        let props = steps.get(i).unwrap_or(#{})
        if let Err(e) = lay_out(m, id) { return Err(name + ": layout: " + e + " (lost so far: " + lost.join(" | ") + ")") }
        let a = m.apply_resource("windows_storage.volume", Value::Map(props))?
        lab.log(name + ", without allow_reformat: " + a.status + " (" + a.message + ")")
        if a.status != "error" { return Err(name + ": expected an error without allow_reformat, got " + a.status) }
        if !kept(m)? { return Err(name + ": the refused step lost P:") }
        props.insert("allow_reformat", Value::Bool(true))
        let b = m.apply_resource("windows_storage.volume", Value::Map(props))?
        let ok = kept(m)?
        lab.log(name + ", with allow_reformat: " + b.status + " (" + b.message + "); P: kept: " + str(ok))
        if !ok { lost.push(name + " (" + b.status + "; without allow_reformat the error is: " + a.message + ")") }
    }
    if lost.len() > 0 { return Err("P: was lost by a step that does not name it: " + lost.join(" | ")) }
    Ok(true)
}
