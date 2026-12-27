use value
use acl
use fs
use shell
use common

// The accounts besides SYSTEM and Administrators that can create, replace or
// delete a file in `dir` or in a directory above it, up to the drive root.
fn check_admin_only(dir: string) -> Result[unit, string] {
    let script = "$ok = 'S-1-5-18', 'S-1-5-32-544', 'S-1-3-0', 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464'\n" +
        "$sid = [Security.Principal.SecurityIdentifier]\n" +
        "$bad = @()\n" +
        "$d = $env:CW_DIR.TrimEnd([char]92)\n" +
        "while ($d.Length -gt 3) {{\n" +
        "  $a = Get-Acl -LiteralPath $d\n" +
        "  if ($ok -notcontains $a.GetOwner($sid).Value) {{ $bad += $d + ' is owned by ' + $a.Owner }}\n" +
        "  foreach ($r in $a.GetAccessRules($true, $true, $sid)) {{ if ($r.AccessControlType -eq 'Allow' -and $ok -notcontains $r.IdentityReference.Value -and ([int]$r.FileSystemRights -band 0xD0046)) {{ $bad += $d + ' grants ' + $r.IdentityReference.Value + ' ' + $r.FileSystemRights }} }}\n" +
        "  $d = [IO.Path]::GetDirectoryName($d)\n" +
        "}}\n" +
        "if ($bad.Count) {{ [Console]::Error.WriteLine($bad -join '; '); exit 1 }}\n"
    let out = shell::powershell(script, Value::Map(#{ "env": Value::Map(#{ "CW_DIR": Value::String(dir) }) }))?
    if !out.success { return Err(common::failure("the access to " + dir, out)) }
    Ok(())
}

// Only SYSTEM and Administrators have any access to `dir`.
fn check_private(dir: string) -> Result[unit, string] {
    let a = acl::read(dir, Value::Null)?
    if !a.get("protected").unwrap_or(Value::Null).as_bool().unwrap_or(false) { return Err(dir + " inherits access from its parent") }
    let entries = a.get("entries").unwrap_or(Value::Null).as_list().unwrap_or([])
    if entries.is_empty() { return Err(dir + " grants nobody access") }
    for e in entries {
        let sid = e.get("sid").unwrap_or(Value::Null).as_string().unwrap_or("")
        if sid != "S-1-5-18" && sid != "S-1-5-32-544" { return Err(dir + " grants access to " + sid) }
    }
    Ok(())
}

// The install ran through the SYSTEM task and logged each update it
// installed; the task is unregistered afterwards.
fn verify(facts: Value) -> Result[bool, string] {
    let work = "C:\\Program Files\\config-weave\\windows-updates"
    if fs::exists("C:\\ProgramData\\config-weave\\windows-updates") { return Err("the update script was written under ProgramData") }
    if !fs::is_file(work + "\\install.ps1") { return Err("the update script is not in " + work) }
    check_admin_only(work)?
    check_private(work)?
    let log = fs::read(work + "\\install.log")?
    if !log.contains("installed: ") { return Err("install.log names no installed update: " + log) }
    if !log.contains("ResultCode 2") { return Err("install.log shows no successful result: " + log) }
    let out = shell::powershell("@(Get-ScheduledTask -TaskName config-weave-windows-updates -ErrorAction SilentlyContinue).Count", Value::Null)?
    if out.stdout.trim() != "0" { return Err("the update task is still registered") }
    Ok(true)
}
