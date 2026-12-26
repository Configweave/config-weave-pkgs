use value
use acl
use fs
use registry
use common

fn uninstall_key(id: string) -> string { "HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\" + id }

fn read_str(key: string, name: string) -> Result[string, string] {
    if let Some(v) = registry::read(key, name)? { return Ok(v.as_string().unwrap_or("")) }
    Ok("")
}

fn expect_value(key: string, name: string, want: string) -> Result[unit, string] {
    let have = read_str(key, name)?
    if have != want { return Err(key + " " + name + " is '" + have + "', expected '" + want + "'") }
    Ok(())
}

fn expect_gone(what: string, gone: bool) -> Result[unit, string] {
    if !gone { return Err(what + " still exists") }
    Ok(())
}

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
    let out = common::run_ps(script, #{ "CW_DIR": Value::String(dir) })?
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

fn verify(facts: Value) -> Result[bool, string] {
    // 7-Zip, downloaded and kept in the per-URL cache as its MSI source.
    if !fs::exists("C:\\Program Files\\7-Zip\\7z.exe") { return Err("7-Zip is not installed") }
    let source = read_str(uninstall_key("{{23170F69-40C1-2702-2409-000001000000}}"), "InstallSource")?
    if source == "" || !fs::is_file(source + "7z2409-x64.msi") {
        return Err("the 7-Zip MSI was not kept in its source directory '" + source + "'")
    }
    // msiexec ran it from a directory only administrators can write to.
    check_admin_only(source)?
    // A log is kept only for a failed msiexec, where only administrators can
    // read it.
    let logs = "C:\\Program Files\\config-weave\\installers\\logs"
    let kept = fs::list_dir(logs)?
    if !kept.contains("C0DE000E-0000-4000-8000-00000000C0DE.log") { return Err("the log of the failed cw-e install was not kept, found: " + kept.join(", ")) }
    if kept.len() != 1 { return Err("logs of successful runs were kept: " + kept.join(", ")) }
    check_private(logs)?
    let old_dir = "C:\\ProgramData\\config-weave\\installers\\logs"
    let old = fs::list_dir(old_dir)?
    // cw-b's old log went with its install. cw-c was removed although its old
    // log was held open, and the log of the converged product was left alone.
    if old.join(" ") != "C0DE000C-0000-4000-8000-00000000C0DE.log C0DE00DD-0000-4000-8000-00000000C0DE.log" {
        return Err("the directory of older releases holds: " + old.join(", "))
    }
    // Setup made that directory the way older releases did. It must fail both
    // checks, or they would pass anywhere.
    if check_admin_only(old_dir).is_ok() { return Err("check_admin_only accepts " + old_dir) }
    if check_private(old_dir).is_ok() { return Err("check_private accepts " + old_dir) }
    // The minor upgrade moved cw-a to 1.1.0 under the same ProductCode.
    expect_value(uninstall_key("{{C0DE000A-0000-4000-8000-00000000C0DE}}"), "DisplayVersion", "1.1.0")?
    // cw-b got its property from the command line and CWEXTRA from the
    // transform.
    expect_value("HKLM\\SOFTWARE\\ConfigWeaveTest\\cw-b", "Value", "from-property")?
    expect_value("HKLM\\SOFTWARE\\ConfigWeaveTest\\cw-b", "Extra", "from-transform")?
    // cw-c was removed through its alt_product_id.
    expect_gone("cw-c's Uninstall key", !registry::key_exists(uninstall_key("{{C0DE000C-0000-4000-8000-00000000C0DE}}"))?)?

    if !fs::exists("C:\\weave-exe\\cmd-marker.txt") { return Err("the cmd.exe installer did not write its marker") }
    expect_value("HKLM\\SOFTWARE\\ConfigWeaveTest\\exe-sha", "Installed", "1")?
    expect_value(uninstall_key("cw-exe"), "DisplayVersion", "2.0")?
    // The range step ran its installer; the satisfied one did not touch cw-exe3.
    expect_value("HKLM\\SOFTWARE\\ConfigWeaveTest\\VC\\Runtimes\\x64", "Version", "v14.40.33810.00")?
    expect_value(uninstall_key("cw-exe3"), "DisplayVersion", "1.5.2")?
    expect_gone("cw-exe2's Uninstall key", !registry::key_exists(uninstall_key("cw-exe2"))?)?
    expect_gone("C:\\weave-exe\\marker.txt", !fs::exists("C:\\weave-exe\\marker.txt"))?

    // success_codes/reboot_codes: the listed codes ran their installer to
    // completion; the two validation errors never ran it.
    for m in ["code-1638", "code-hex", "code-unsigned", "code-signed"] {
        if !fs::exists("C:\\weave-exe\\" + m + ".txt") { return Err("the " + m + " installer did not write its marker") }
    }
    for m in ["code-both", "code-builtin"] {
        if fs::exists("C:\\weave-exe\\" + m + ".txt") { return Err("the " + m + " installer ran, so its codes were not refused by validation") }
    }
    // cw-d is registered: its 1603 was accepted through success_codes.
    if !registry::key_exists(uninstall_key("{{C0DE000D-0000-4000-8000-00000000C0DE}}"))? { return Err("cw-d is not registered") }
    Ok(true)
}
