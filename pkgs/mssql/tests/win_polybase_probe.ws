use testlab
use value
use env
use http
use hash
use path
use fs

// mssql.instance and mssql.tcp on an engine that already exists: a restart
// that failed, features added later, and a missing sqlcmd. A scenario of its
// own, so it runs beside win_install. The media is the one win_install uses,
// with the same MSSQL_MEDIA_URL, MSSQL_MEDIA_PATH and MSSQL_MEDIA_SHA256.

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

// One value from the engine, through .NET, so it needs no sqlcmd.
fn sql(m: Machine, query: string) -> Result[string, string] {
    psh(m, "querying the engine",
        "$c = New-Object Data.SqlClient.SqlConnection 'Server=(local);Integrated Security=true;TrustServerCertificate=true;Connect Timeout=60'\n" +
        "$c.Open(); $q = $c.CreateCommand(); $q.CommandText = '" + query.replace("'", "''") + "'; [string]$q.ExecuteScalar()")
}

// Denies everyone the right to stop a service, and gives it back.
fn deny_stop(m: Machine, svc: string) -> Result[string, string] {
    psh(m, "denying stop on " + svc,
        "$sd = (& sc.exe sdshow " + svc + " | Where-Object {{ $_ }}) -join ''\n" +
        "Set-Content C:\\sqlsetup\\sd.txt $sd\n" +
        "& sc.exe sdset " + svc + " $sd.Replace('D:', 'D:(D;;WP;;;WD)') | Out-Null\n" +
        "if ($LASTEXITCODE -ne 0) {{ throw 'sc.exe sdset failed' }}")
}

fn allow_stop(m: Machine, svc: string) -> Result[string, string] {
    psh(m, "allowing stop on " + svc,
        "& sc.exe sdset " + svc + " (Get-Content C:\\sqlsetup\\sd.txt) | Out-Null\n" +
        "if ($LASTEXITCODE -ne 0) {{ throw 'sc.exe sdset failed' }}")
}

fn pid(m: Machine, svc: string) -> Result[string, string] {
    psh(m, "reading the process of " + svc, "(Get-CimInstance Win32_Service -Filter 'Name=''" + svc + "''').ProcessId")
}

fn listening(m: Machine, port: int) -> Result[string, string] {
    psh(m, "reading the ports of the engine",
        "$p = (Get-CimInstance Win32_Service -Filter 'Name=''MSSQLSERVER''').ProcessId\n" +
        "[string][bool](Get-NetTCPConnection -State Listen -OwningProcess $p -ErrorAction SilentlyContinue | Where-Object LocalPort -eq " + str(port) + ")")
}

// The login mode and the port the engine uses, not only the ones configured.
fn failed_restart(m: Machine) -> Result[bool, string] {
    let mixed = instance(#{ "security_mode": s("sql"), "sa_password": s("Str0ng!Passw0rd") })
    deny_stop(m, "MSSQLSERVER")?
    let r = m.apply_resource("mssql.instance", mixed)?
    allow_stop(m, "MSSQLSERVER")?
    status_is("security_mode, stop denied", r, "error")?
    converge(m, "security_mode after a failed restart", mixed)?
    expect("IsIntegratedSecurityOnly in use", sql(m, "SELECT SERVERPROPERTY('IsIntegratedSecurityOnly')")?, "0")?

    let tcp = Value::Map(#{ "port": Value::Int(14331) })
    deny_stop(m, "MSSQLSERVER")?
    let t = m.apply_resource("mssql.tcp", tcp)?
    allow_stop(m, "MSSQLSERVER")?
    status_is("port, stop denied", t, "error")?
    expect("port 14331 in use after the failed restart", listening(m, 14331)?, "False")?
    status_is("port, check after a failed restart", m.check_resource("mssql.tcp", tcp)?, "not_configured")?
    status_is("port, run after a failed restart", m.apply_resource("mssql.tcp", tcp)?, "configured")?
    expect("port 14331 in use", listening(m, 14331)?, "True")?
    status_is("port, second run", m.apply_resource("mssql.tcp", tcp)?, "already_configured")
}

// SQL Server 2022 setup brings the ODBC sqlcmd; moved away, the engine is one
// without any.
fn tools_added(m: Machine) -> Result[bool, string] {
    psh(m, "moving sqlcmd away", "Get-ChildItem 'C:\\Program Files\\Microsoft SQL Server\\Client SDK\\ODBC\\*\\Tools\\Binn\\SQLCMD.EXE' | Rename-Item -NewName SQLCMD.off")?
    let without = m.check_resource("mssql.instance", instance(#{ "install_tools": Value::Bool(false) }))?
    status_is("install_tools = false without sqlcmd", without, "error")?
    if !without.message.contains("sqlcmd is not installed") { return Err("install_tools = false without sqlcmd: " + without.message) }
    status_is("check without sqlcmd", m.check_resource("mssql.instance", instance(#{}))?, "not_configured")?
    status_is("run without sqlcmd", m.apply_resource("mssql.instance", instance(#{}))?, "configured")?
    expect("sqlcmd.exe installed", psh(m, "looking for sqlcmd", "Test-Path 'C:\\Program Files\\sqlcmd\\sqlcmd.exe'")?, "True")?
    status_is("second run", m.apply_resource("mssql.instance", instance(#{}))?, "already_configured")
}

fn features_added(m: Machine) -> Result[bool, string] {
    expect("full-text search before", sql(m, "SELECT SERVERPROPERTY('IsFullTextInstalled')")?, "0")?
    // Everything else is as wanted, so only the features differ.
    converge(m, "the engine alone", instance(#{}))?
    let want = instance(#{ "features": s("SQLENGINE,FULLTEXT,REPLICATION,DQ,ADVANCEDANALYTICS") })
    status_is("check with features added", m.check_resource("mssql.instance", want)?, "not_configured")?
    converge(m, "features added", want)?
    expect("full-text search after", sql(m, "SELECT SERVERPROPERTY('IsFullTextInstalled')")?, "1")?
    expect("replication after", sql(m, "DECLARE @i int; EXEC @i = sys.sp_MS_replication_installed; SELECT @i")?, "1")?
    // Fewer features than the instance has are not a difference.
    status_is("check with the engine alone", m.check_resource("mssql.instance", instance(#{}))?, "already_configured")
}

// The same for Analysis Services, which keeps its settings in msmdsrv.ini.
fn as_failed_restart(m: Machine) -> Result[bool, string] {
    let svc = "MSSQLServerOLAPService"
    converge(m, "Analysis Services added", instance(#{ "features": s("SQLENGINE,AS") }))?
    let old = pid(m, svc)?
    let want = instance(#{ "features": s("SQLENGINE,AS"), "as_collation": s("Latin1_General_CS_AS") })
    deny_stop(m, svc)?
    let r = m.apply_resource("mssql.instance", want)?
    allow_stop(m, svc)?
    status_is("as_collation, stop denied", r, "error")?
    expect("Analysis Services process while stop was denied", pid(m, svc)?, old)?
    status_is("as_collation, check after a failed restart", m.check_resource("mssql.instance", want)?, "not_configured")?
    converge(m, "as_collation after a failed restart", want)?
    if pid(m, svc)? == old { return Err("the run after a failed restart did not restart Analysis Services") }
    Ok(true)
}

fn state(m: Machine, id: string) -> Result[string, string] {
    psh(m, "reading the setup log",
        "$k = Get-Item 'HKLM:\\SOFTWARE\\Microsoft\\Microsoft SQL Server\\" + id + "\\ConfigurationState' -ErrorAction SilentlyContinue\n" +
        "if ($k) {{ 'RECORDED: ' + (($k.GetValueNames() | ForEach-Object {{ $_ + '=' + $k.GetValue($_) }}) -join ', ') }}\n" +
        "$log = 'C:\\Program Files\\Microsoft SQL Server\\160\\Setup Bootstrap\\Log'\n" +
        "Get-Content ($log + '\\Summary.txt') | Where-Object {{ $_.Trim() }} | Select-Object -First 90\n" +
        "$d = Get-ChildItem $log -Directory | Sort-Object LastWriteTime | Select-Object -Last 1\n" +
        "'DETAIL ' + $d.Name; Get-ChildItem $d.FullName -Filter Detail*.txt | Select-String -Pattern 'Exception type|Message:|Rule .* failed' | Select-Object -Last 15 | ForEach-Object {{ $_.Line }}")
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
    lab.log("installing the engine alone")
    converge(m, "install", instance(#{}))?

    let out = []
    for c in [["MSSQLSERVER", "/FEATURES=SQLENGINE,POLYBASE"], ["CWPB", ""]] {
        lab.log("trying POLYBASE on " + c[0] + " " + c[1])
        let r = m.apply_resource("mssql.instance", instance(#{ "instance": s(c[0]), "features": s("SQLENGINE,POLYBASE"), "extra_args": s(c[1]) }))?
        out.push("=== " + c[0] + " [" + c[1] + "] " + r.status + " (" + r.message + ")\n" + state(m, "MSSQL16." + c[0])?)
        if r.status == "configured" || r.status == "reboot_required" { break }
    }
    Err(out.join("\n"))
}
