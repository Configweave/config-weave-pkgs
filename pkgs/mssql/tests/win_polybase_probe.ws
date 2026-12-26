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

// One value from the engine, through .NET, so it needs no sqlcmd.
fn sql(m: Machine, query: string) -> Result[string, string] {
    psh(m, "querying the engine",
        "$c = New-Object Data.SqlClient.SqlConnection 'Server=(local);Integrated Security=true;TrustServerCertificate=true;Connect Timeout=60'\n" +
        "$c.Open(); $q = $c.CreateCommand(); $q.CommandText = '" + query.replace("'", "''") + "'; [string]$q.ExecuteScalar()")
}


// Runs setup with `args` as SYSTEM or as a local administrator, and says how it ended.
fn setup(m: Machine, who: string, label: string, args: string) -> Result[string, string] {
    let sc = "C:\\media\\s.ps1"
    let out = psh(m, label,
        "Set-Content " + sc + " @'\n" + (if who == "ENV" { "$env:USERDOMAIN = 'NT AUTHORITY'; $env:USERNAME = 'SYSTEM'\n" } else { "" }) +
        "$p = Start-Process C:\\sqlsetup\\SETUP.EXE -ArgumentList '" + args + "' -Wait -PassThru\n" +
        "('{0} [{1}]' -f $p.ExitCode, (whoami)) | Set-Content C:\\media\\s.out\n'@\n" +
        "Remove-Item C:\\media\\s.out -ErrorAction SilentlyContinue\n" +
        (if who == "ADMIN" {
            "$a = New-ScheduledTaskAction -Execute powershell.exe -Argument '-NoProfile -ExecutionPolicy Bypass -File " + sc + "'\n" +
            "$null = Register-ScheduledTask -Force -TaskName cwp -Action $a -User ($env:COMPUTERNAME + '\\cwadm') -Password 'Local-Adm-7731!' -RunLevel Highest\n" +
            "Start-ScheduledTask cwp; $i = 0; while (-not (Test-Path C:\\media\\s.out)) {{ if (++$i -gt 500) {{ throw 'no end' }}; Start-Sleep 2 }}; Start-Sleep 1\n"
        } else { "powershell.exe -NoProfile -ExecutionPolicy Bypass -File " + sc + "\n" }) +
        "'EXIT ' + (Get-Content C:\\media\\s.out -Raw).Trim()\n" +
        "foreach ($id in 'MSSQL16.MSSQLSERVER', 'MSSQL16.CWPB') {{ $k = Get-Item ('HKLM:\\SOFTWARE\\Microsoft\\Microsoft SQL Server\\' + $id + '\\ConfigurationState') -ErrorAction SilentlyContinue\n" +
        "if ($k) {{ $id + ': ' + (($k.GetValueNames() | ForEach-Object {{ $_ + '=' + $k.GetValue($_) }}) -join ', ') }} }}\n" +
        "$log = 'C:\\Program Files\\Microsoft SQL Server\\160\\Setup Bootstrap\\Log'\n" +
        "Get-Content ($log + '\\Summary.txt') | Select-String 'Exit message|Next step|^  FEATURES|Requested action|Final result' | ForEach-Object {{ $_.Line.Trim() }}\n" +
        "$d = Get-ChildItem $log -Directory | Sort-Object LastWriteTime | Select-Object -Last 1\n" +
        "Get-ChildItem $d.FullName -Filter Detail*.txt | Select-String -Pattern 'SqlException|Exception type|HResult|Message:$|Cannot find' -Context 0,1 | Select-Object -First 12 | ForEach-Object {{ $_.Line; $_.Context.PostContext }}\n" +
        "'SERVICES ' + ((Get-Service | Where-Object Name -match 'SQLPB|SQLPolyBase|MSSQL' | ForEach-Object {{ $_.Name + '=' + $_.Status }}) -join ', ')")?
    Ok("\n=== " + who + " " + label + "\n" + out)
}

fn run(lab: Lab) -> Result[bool, string] {
    let iso = media(lab)?
    let m = lab.machine("rec01")?
    psh(m, "prepare dirs", "New-Item -ItemType Directory -Force C:\\media,C:\\sqlsetup | Out-Null")?
    m.copy_in(iso, "C:\\media\\sql.iso")?
    psh(m, "unpacking the media",
        "$img = Mount-DiskImage -ImagePath C:\\media\\sql.iso -PassThru\n" +
        "Copy-Item -Path (($img | Get-Volume).DriveLetter + ':\\*') -Destination C:\\sqlsetup -Recurse -Force\n" +
        "Dismount-DiskImage -ImagePath C:\\media\\sql.iso | Out-Null\n" +
        "New-LocalUser cwadm -Password (ConvertTo-SecureString 'Local-Adm-7731!' -AsPlainText -Force) | Out-Null; Add-LocalGroupMember Administrators cwadm")?
    let r0 = m.apply_resource("mssql.instance", instance(#{}))?
    let out = ["install: " + r0.status + " " + r0.message]
    let q = "/Q /IACCEPTSQLSERVERLICENSETERMS /UPDATEENABLED=False /INSTANCENAME=MSSQLSERVER "
    let add = q + "/ACTION=Install /FEATURES=SQLENGINE,POLYBASE"
    let gone = "/Q /ACTION=Uninstall /INSTANCENAME=MSSQLSERVER /FEATURES=POLYBASE"
    let steps = [
        ["SYSTEM", "add with engine", add],
        ["SYSTEM", "add again on the half state", add],
        ["SYSTEM", "repair the half state", "/Q /ACTION=Repair /INSTANCENAME=MSSQLSERVER"],
        ["SYSTEM", "uninstall 1", gone],
        ["ADMIN", "add alone", q + "/ACTION=Install /FEATURES=POLYBASE"],
        ["ADMIN", "add with engine", add],
        ["SYSTEM", "uninstall 2", gone],
        ["ENV", "add with engine, changed environment", add],
        ["SYSTEM", "uninstall 3", gone],
        ["SYSTEM", "add with engine and service accounts", add + " /PBENGSVCACCOUNT=\"NT AUTHORITY\\NETWORK SERVICE\" /PBDMSSVCACCOUNT=\"NT AUTHORITY\\NETWORK SERVICE\""],
        ["ADMIN", "repair the half state", "/Q /ACTION=Repair /INSTANCENAME=MSSQLSERVER"],
        ["SYSTEM", "uninstall 4", gone],
        ["SYSTEM", "new instance", "/Q /IACCEPTSQLSERVERLICENSETERMS /UPDATEENABLED=False /ACTION=Install /INSTANCENAME=CWPB /FEATURES=SQLENGINE,POLYBASE /TCPENABLED=1 /SQLSYSADMINACCOUNTS=BUILTIN\\Administrators"]
    ]
    for c in steps {
        lab.log(c[0] + ": " + c[1])
        match setup(m, c[0], c[1], c[2]) {
            Ok(t) => out.push(t),
            Err(e) => out.push("\n=== " + c[0] + " " + c[1] + " PROBE ERROR " + e)
        }
        if c[1].starts_with("add") {
            out.push("IsPolyBaseInstalled " + sql(m, "SELECT SERVERPROPERTY('IsPolyBaseInstalled')").unwrap_or("query failed"))
        }
    }
    Err(out.join("\n"))
}
