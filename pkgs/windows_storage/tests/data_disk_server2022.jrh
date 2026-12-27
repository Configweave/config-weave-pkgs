// Scenario driver for windows_storage.volume on Windows Server 2022, with one
// blank 4 GiB data disk (tests/disk-lab-2022). data_disks covers the rest of
// the resource on Windows Server 2025.
//
// Symbol params are passed as plain strings: testlab renders a top-level
// string as a symbol when the param is declared `type = "symbol"`.

use testlab
use value

fn key() -> string { "windows_storage.volume" }

fn s(v: string) -> Value { Value::String(v) }

// check, apply, apply: the three-run protocol a `test` step gets.
fn converge(m: Machine, what: string, props: Value) -> Result[bool, string] {
    let c = m.check_resource(key(), props)?
    if c.status != "not_configured" { return Err(what + ": expected not_configured on check, got " + c.status + " (" + c.message + ")") }
    let a = m.apply_resource(key(), props)?
    if a.status != "configured" { return Err(what + ": expected configured on first apply, got " + a.status + " (" + a.message + ")") }
    let b = m.apply_resource(key(), props)?
    if b.status != "already_configured" { return Err(what + ": expected already_configured on second apply, got " + b.status + " (" + b.message + ")") }
    Ok(true)
}

fn ps(m: Machine, script: string) -> Result[string, string] {
    let r = m.powershell("$ErrorActionPreference='Stop'; " + script)?
    if r.exit_code != 0 { return Err("powershell failed: " + r.stderr.trim()) }
    Ok(r.stdout.trim())
}

// "<fs>|<label>|<aus>|<style>" of the volume at a letter.
fn describe(m: Machine, letter: string) -> Result[string, string] {
    ps(m, "$p = Get-Partition -DriveLetter " + letter + "; $v = $p | Get-Volume; $d = Get-Disk -Number $p.DiskNumber; " +
        "[string]$v.FileSystem + '|' + $v.FileSystemLabel + '|' + $v.AllocationUnitSize + '|' + $d.PartitionStyle")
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

fn run(lab: Lab) -> Result[bool, string] {
    let m = lab.machine("disk22")?
    settle(m)?

    // The only RAW disk, NTFS with 64K clusters on GPT.
    let data = Value::Map(#{ "drive_letter": s("E"), "label": s("Data"), "allocation_unit_size": Value::Int(65536) })
    converge(m, "data volume", data)?
    let got = describe(m, "E")?
    if got != "NTFS|Data|65536|GPT" { return Err("E: is " + got) }

    // Label drift is fixed in place.
    ps(m, "Set-Content -LiteralPath E:\\keep.txt -Value keep; Set-Volume -DriveLetter E -NewFileSystemLabel Wrong")?
    converge(m, "label drift", data)?
    let got = describe(m, "E")? + "|" + ps(m, "Get-Content -LiteralPath E:\\keep.txt")?
    if got != "NTFS|Data|65536|GPT|keep" { return Err("after the label drift E: is " + got) }

    // ensure = :absent clears the disk, and the blank disk takes ReFS on MBR.
    converge(m, "absent", Value::Map(#{ "drive_letter": s("E"), "ensure": s("absent"), "allow_reformat": Value::Bool(true) }))?
    let raw = ps(m, "@(Get-Disk | Where-Object {{ [string]$_.PartitionStyle -eq 'RAW' }}).Count")?
    if raw != "1" { return Err("after ensure = :absent there are " + raw + " blank disks, expected 1") }
    converge(m, "ReFS volume", Value::Map(#{ "drive_letter": s("F"), "label": s("Logs"), "file_system": s("refs"), "partition_style": s("mbr") }))?
    let got = describe(m, "F")?
    if !got.starts_with("ReFS|Logs|") || !got.ends_with("|MBR") { return Err("F: is " + got) }
    Ok(true)
}
