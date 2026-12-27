use testlab
use value
use env
use http
use hash
use path
use fs

// POLYBASE on SQL Server 2022: added to an engine that already exists, and the
// way out when setup left it, or the engine with it, not completely installed.
// Setup only installs it for an account other than SYSTEM, which testlab runs
// as, so those runs are made as a local administrator. The media is the one
// win_install uses, with the same MSSQL_MEDIA_* variables.

fn s(v: string) -> Value { Value::String(v) }

fn media_url() -> string { env::get("MSSQL_MEDIA_URL").unwrap_or("https://download.microsoft.com/download/3/8/d/38de7036-2433-4207-8eae-06e247e17b25/SQLServer2022-x64-ENU-Dev.iso") }
fn media_sha256() -> string { env::get("MSSQL_MEDIA_SHA256").unwrap_or("80d2cd75dd2b28098c0182f50ad86bd44f9b3a9f357c30ff617480a1497daffd").to_lower() }

fn media(lab: Lab) -> Result[string, string] {
    if let Some(p) = env::get("MSSQL_MEDIA_PATH") {
        let got = hash::sha256_file(p)?
        if got != media_sha256() { return Err("media checksum mismatch: expected " + media_sha256() + " got " + got) }
        return Ok(p)
    }
    lab.log("downloading SQL Server Developer media on the host")
    let p = path::join(fs::temp_dir()?, "SQLServer2022-Dev.iso")
    http::download(media_url(), p, Value::Map(#{ "retries": Value::Int(3), "sha256": Value::String(media_sha256()) }))?
    Ok(p)
}

fn psh(m: Machine, label: string, script: string) -> Result[string, string] {
    let r = m.powershell("$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'\n" + script)?
    if r.exit_code != 0 {
        return Err(label + " failed (exit " + str(r.exit_code) + "): " + r.stderr + " " + r.stdout)
    }
    Ok(r.stdout.trim())
}

fn expect(what: string, got: string, want: string) -> Result[bool, string] {
    if got != want { return Err(what + ": expected '" + want + "', got '" + got + "'") }
    Ok(true)
}

fn status_is(what: string, r: StepResult, want: string) -> Result[bool, string] {
    if r.status != want { return Err(what + ": expected " + want + ", got " + r.status + " (" + r.message + ")") }
    Ok(true)
}

fn instance(extra: Map[string, Value]) -> Value {
    let p = #{ "setup_path": s("C:\\sqlsetup\\SETUP.EXE") }
    for k in extra.keys() { p.insert(k, extra.get(k).unwrap_or(Value::Null)) }
    Value::Map(p)
}

// One value from the engine, through .NET, so it needs no sqlcmd.
fn sql(m: Machine, server: string, query: string) -> Result[string, string] {
    psh(m, "querying the engine",
        "$c = New-Object Data.SqlClient.SqlConnection 'Server=" + server + ";Integrated Security=true;TrustServerCertificate=true;Connect Timeout=60'\n" +
        "$c.Open(); $q = $c.CreateCommand(); $q.CommandText = '" + query.replace("'", "''") + "'; [string]$q.ExecuteScalar()")
}

// Applies until no reboot is asked for, then asserts a second run finds
// nothing to do.
fn converge(m: Machine, what: string, props: Value) -> Result[bool, string] {
    let r = m.apply_resource("mssql.instance", props)?
    if r.status == "reboot_required" {
        m.reboot()?
        r = m.apply_resource("mssql.instance", props)?
    }
    if r.status != "configured" && r.status != "already_configured" { return Err(what + ": " + r.status + " (" + r.message + ")") }
    status_is(what + ", second run", m.apply_resource("mssql.instance", props)?, "already_configured")
}

// The value setup recorded for a feature, "" when it recorded none.
fn recorded(m: Machine, inst: string, name: string) -> Result[string, string] {
    psh(m, "reading " + name,
        "[string](Get-ItemProperty 'HKLM:\\SOFTWARE\\Microsoft\\Microsoft SQL Server\\MSSQL16." + inst + "\\ConfigurationState' -ErrorAction SilentlyContinue)." + name)
}

// Setup makes one log directory for each run.
fn setup_runs(m: Machine) -> Result[string, string] {
    psh(m, "counting the setup runs", "@(Get-ChildItem 'C:\\Program Files\\Microsoft SQL Server\\160\\Setup Bootstrap\\Log' -Directory).Count")
}

// Runs setup as SYSTEM and returns its exit code.
fn setup(m: Machine, args: string) -> Result[string, string] {
    psh(m, "running setup " + args, "(Start-Process C:\\sqlsetup\\SETUP.EXE -ArgumentList '" + args + "' -Wait -PassThru).ExitCode")
}

// Applies mssql.instance as a local administrator and returns
// "status|message". check_resource stages the playbook, and a scheduled task
// of that account, with its full token, runs the copy.
fn apply_as_admin(m: Machine, props: Value) -> Result[string, string] {
    m.check_resource("mssql.instance", props)?
    psh(m, "running config-weave as a local administrator",
        "$p = @(Get-ChildItem 'C:\\weave\\s\\*\\playbook\\playbook.wcl' | Sort-Object {{ $_.Directory.Parent.CreationTimeUtc }})[-1].DirectoryName\n" +
        "Remove-Item 'C:\\weave\\local.*' -ErrorAction SilentlyContinue\n" +
        "$a = New-ScheduledTaskAction -Execute cmd.exe -Argument ('/c whoami >C:\\weave\\local.who & C:\\weave\\config-weave.exe apply ' + $p + ' test --json --continue-on-error >C:\\weave\\local.json 2>C:\\weave\\local.err')\n" +
        "$null = Register-ScheduledTask -Force -TaskName cw-local -Action $a -User ($env:COMPUTERNAME + '\\cwadm') -Password 'Local-Adm-7731!' -RunLevel Highest\n" +
        "Start-ScheduledTask -TaskName cw-local\n" +
        // 267009: still running, 267011: not started yet.
        "$i = 0; while ((Get-ScheduledTaskInfo -TaskName cw-local).LastTaskResult -in 267009, 267011) {{ if (++$i -gt 900) {{ throw 'the run as a local administrator did not end' }}; Start-Sleep 2 }}\n" +
        "$who = (Get-Content C:\\weave\\local.who -Raw).Trim()\n" +
        "if ($who -ine ($env:COMPUTERNAME + '\\cwadm')) {{ throw ('ran as ' + $who) }}\n" +
        "$j = Get-Content C:\\weave\\local.json -Raw; if (-not $j) {{ throw ('no report: ' + (Get-Content C:\\weave\\local.err -Raw)) }}\n" +
        "$s = @(($j | ConvertFrom-Json).steps)[0]; $s.status + '|' + $s.message")
}

fn converge_as_admin(m: Machine, what: string, props: Value) -> Result[bool, string] {
    let r = apply_as_admin(m, props)?
    if r.starts_with("reboot_required|") {
        m.reboot()?
        r = apply_as_admin(m, props)?
    }
    if !r.starts_with("configured|") && !r.starts_with("already_configured|") { return Err(what + ": " + r) }
    let again = apply_as_admin(m, props)?
    if !again.starts_with("already_configured|") { return Err(what + ", second run: " + again) }
    // Once it is there, the account no longer matters.
    status_is(what + ", run as SYSTEM", m.apply_resource("mssql.instance", props)?, "already_configured")
}

// check and apply both refuse an instance with a feature that is not
// completely installed, name each of them with its value, and start no setup.
// Then the command that the error gives is run.
fn way_out(m: Machine, what: string, props: Value, names: List[string], uninstall: string) -> Result[bool, string] {
    let runs = setup_runs(m)?
    let refused = |mode: string, r: StepResult| -> Result[bool, string] {
        status_is(what + ", " + mode, r, "error")?
        for n in names {
            if !r.message.contains(n) { return Err(what + ", " + mode + ": the error does not have '" + n + "': " + r.message) }
        }
        if !r.message.contains("'" + uninstall + "'") { return Err(what + ", " + mode + ": the error does not have '" + uninstall + "': " + r.message) }
        Ok(true)
    }
    refused("check", m.check_resource("mssql.instance", props)?)?
    refused("apply", m.apply_resource("mssql.instance", props)?)?
    expect(what + ", setup runs", setup_runs(m)?, runs)?
    let code = setup(m, uninstall)?
    if code == "3010" { m.reboot()? } else { expect(what + ", exit code of the uninstall", code, "0")?; () }
    status_is(what + ", check after the uninstall", m.check_resource("mssql.instance", props)?, "not_configured")
}

fn on_existing_engine(m: Machine) -> Result[bool, string] {
    let want = instance(#{ "features": s("SQLENGINE,POLYBASE") })
    let runs = setup_runs(m)?
    let r = m.apply_resource("mssql.instance", want)?
    status_is("POLYBASE as SYSTEM", r, "error")?
    if !r.message.contains("POLYBASE") || !r.message.contains("SYSTEM") { return Err("POLYBASE as SYSTEM: the error does not say what to do: " + r.message) }
    expect("setup runs for POLYBASE as SYSTEM", setup_runs(m)?, runs)?
    converge_as_admin(m, "POLYBASE added", want)?
    expect("the record of POLYBASE", recorded(m, "MSSQLSERVER", "SQL_Polybase_Core_Inst")?, "1")?
    expect("the PolyBase services", psh(m, "reading the PolyBase services", "(Get-Service SQLPBENGINE, SQLPBDMS).Status -join ','")?, "Running,Running")?
    expect("IsPolyBaseInstalled", sql(m, "(local)", "SELECT SERVERPROPERTY('IsPolyBaseInstalled')")?, "1")
}

fn remove_polybase(m: Machine) -> Result[bool, string] {
    if recorded(m, "MSSQLSERVER", "SQL_Polybase_Core_Inst")? == "" { return Ok(true) }
    let code = setup(m, "/Q /ACTION=Uninstall /INSTANCENAME=MSSQLSERVER /FEATURES=POLYBASE")?
    if code == "3010" { m.reboot()? } else { expect("removing POLYBASE", code, "0")?; () }
    Ok(true)
}

// Setup run by hand as SYSTEM leaves the feature not completely installed.
fn feature_incomplete(m: Machine) -> Result[bool, string] {
    let want = instance(#{ "features": s("SQLENGINE,POLYBASE") })
    let code = setup(m, "/Q /ACTION=Install /IACCEPTSQLSERVERLICENSETERMS /UPDATEENABLED=False /INSTANCENAME=MSSQLSERVER /FEATURES=SQLENGINE,POLYBASE")?
    if code == "0" { return Err("setup installs POLYBASE as SYSTEM, so the refusal is not needed") }
    expect("the record of POLYBASE after the failed setup", recorded(m, "MSSQLSERVER", "SQL_Polybase_Core_Inst")?, "2")?
    way_out(m, "POLYBASE not completely installed", want, ["POLYBASE", "SQL_Polybase_Core_Inst = 2"],
        "/Q /ACTION=Uninstall /INSTANCENAME=MSSQLSERVER /FEATURES=POLYBASE")?
    converge_as_admin(m, "POLYBASE after the way out", want)
}

// On a new instance setup run by hand leaves the engine not completely
// installed too, so SYSTEM is refused before setup starts.
fn engine_incomplete(m: Machine) -> Result[bool, string] {
    let want = instance(#{ "instance": s("CWPB"), "features": s("SQLENGINE,POLYBASE") })
    let runs = setup_runs(m)?
    let r = m.apply_resource("mssql.instance", want)?
    status_is("new instance as SYSTEM", r, "error")?
    expect("setup runs for a new instance as SYSTEM", setup_runs(m)?, runs)?
    if !r.message.contains("POLYBASE") || !r.message.contains("SYSTEM") { return Err("new instance as SYSTEM: the error does not say what to do: " + r.message) }
    let code = setup(m, "/Q /ACTION=Install /IACCEPTSQLSERVERLICENSETERMS /UPDATEENABLED=False /INSTANCENAME=CWPB /FEATURES=SQLENGINE,POLYBASE /SQLSYSADMINACCOUNTS=BUILTIN\\Administrators")?
    if code == "0" { return Err("setup installs a new instance with POLYBASE as SYSTEM, so the refusal is not needed") }
    expect("the record of the engine after the failed setup", recorded(m, "CWPB", "SQL_Engine_Core_Inst")?, "2")?
    way_out(m, "engine not completely installed", want, ["SQLENGINE", "SQL_Engine_Core_Inst = 2", "SQL_Polybase_Core_Inst = 2"],
        "/Q /ACTION=Uninstall /INSTANCENAME=CWPB /FEATURES=SQLENGINE,POLYBASE")?
    converge_as_admin(m, "new instance after the way out", want)?
    expect("IsPolyBaseInstalled on the new instance", sql(m, "(local)\\CWPB", "SELECT SERVERPROPERTY('IsPolyBaseInstalled')")?, "1")
}

fn run(lab: Lab) -> Result[bool, string] {
    let iso = media(lab)?
    let m = lab.machine("rec01")?
    psh(m, "prepare dirs", "New-Item -ItemType Directory -Force C:\\media,C:\\sqlsetup | Out-Null")?
    m.copy_in(iso, "C:\\media\\sql.iso")?
    psh(m, "unpacking the media",
        "$img = Mount-DiskImage -ImagePath C:\\media\\sql.iso -PassThru\n" +
        "Copy-Item -Path (($img | Get-Volume).DriveLetter + ':\\*') -Destination C:\\sqlsetup -Recurse -Force\n" +
        "Dismount-DiskImage -ImagePath C:\\media\\sql.iso | Out-Null")?
    psh(m, "creating a local administrator",
        "New-LocalUser cwadm -Password (ConvertTo-SecureString 'Local-Adm-7731!' -AsPlainText -Force) | Out-Null\n" +
        "Add-LocalGroupMember -SID S-1-5-32-544 -Member cwadm")?
    lab.log("installing the engine alone")
    converge(m, "install", instance(#{}))?

    // Every part is tried, so one failure does not hide the others.
    let bad = []
    lab.log("POLYBASE added to an existing engine")
    if let Err(e) = on_existing_engine(m) { bad.push(e) }
    lab.log("POLYBASE not completely installed")
    remove_polybase(m)?
    if let Err(e) = feature_incomplete(m) { bad.push(e) }
    lab.log("a new instance not completely installed")
    remove_polybase(m)?
    if let Err(e) = engine_incomplete(m) { bad.push(e) }
    if !bad.is_empty() { return Err(bad.join("; ")) }
    Ok(true)
}
