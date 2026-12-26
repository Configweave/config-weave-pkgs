use testlab
use value

// A restart that fails after the setting was written is done by the next
// run (mssql.tcp and mssql.analysis_services_setting). Both resources only
// need the registry entries and a service of the right name, so the services
// here are stand-ins and no SQL Server media is needed: MSSQL$CWRST with
// SQLAgent$CWRST depending on it, and MSOLAP$CWRST.

fn s(v: string) -> Value { Value::String(v) }

fn psh(m: Machine, label: string, script: string) -> Result[string, string] {
    let r = m.powershell("$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'\n" + script)?
    if r.exit_code != 0 {
        return Err(label + " failed (exit " + str(r.exit_code) + "): " + r.stderr + " " + r.stdout)
    }
    Ok(r.stdout.trim())
}

// The process id of a service, "0" when it is not running.
fn pid(m: Machine, svc: string) -> Result[string, string] {
    psh(m, "reading the process of " + svc, "(Get-CimInstance Win32_Service -Filter 'Name=''" + svc + "''').ProcessId")
}

// Denies everyone the right to stop a service, and gives it back.
fn deny_stop(m: Machine, svc: string) -> Result[string, string] {
    psh(m, "denying stop on " + svc,
        "$sd = (& sc.exe sdshow '" + svc + "' | Where-Object {{ $_ }}) -join ''\n" +
        "Set-Content -Path 'C:\\cw-rst\\sd.txt' -Value $sd\n" +
        "& sc.exe sdset '" + svc + "' $sd.Replace('D:', 'D:(D;;WP;;;WD)') | Out-Null\n" +
        "if ($LASTEXITCODE -ne 0) {{ throw 'sc.exe sdset failed' }}")
}

fn allow_stop(m: Machine, svc: string) -> Result[string, string] {
    psh(m, "allowing stop on " + svc,
        "& sc.exe sdset '" + svc + "' (Get-Content C:\\cw-rst\\sd.txt) | Out-Null\n" +
        "if ($LASTEXITCODE -ne 0) {{ throw 'sc.exe sdset failed' }}")
}

fn status_is(what: string, r: StepResult, want: string) -> Result[bool, string] {
    if r.status != want { return Err(what + ": expected " + want + ", got " + r.status + " (" + r.message + ")") }
    Ok(true)
}

fn expect(what: string, ok: bool) -> Result[bool, string] {
    if !ok { return Err(what) }
    Ok(true)
}

// Runs `key` through every way its restart can fail. props[0..4] ask for a
// different value each, so each of them has something to write.
fn retried(m: Machine, key: string, svc: string, props: List[Map[string, Value]]) -> Result[bool, string] {
    // The service cannot be stopped: it runs on with the old setting.
    let old = pid(m, svc)?
    deny_stop(m, svc)?
    let failed = m.apply_resource(key, Value::Map(props[0]))?
    allow_stop(m, svc)?
    status_is(key + ", stop denied", failed, "error")?
    expect(key + ": the service restarted although stop was denied", pid(m, svc)? == old)?
    status_is(key + ", check after a failed stop", m.check_resource(key, Value::Map(props[0]))?, "not_configured")?
    status_is(key + ", run after a failed stop", m.apply_resource(key, Value::Map(props[0]))?, "configured")?
    let now = pid(m, svc)?
    expect(key + ": the run after a failed stop did not restart the service", now != old && now != "0")?
    status_is(key + ", second run after a failed stop", m.apply_resource(key, Value::Map(props[0]))?, "already_configured")?
    expect(key + ": the service restarted again for nothing", pid(m, svc)? == now)?

    // The service stops and does not start again.
    psh(m, "disabling " + svc, "Set-Service '" + svc + "' -StartupType Disabled")?
    let down = m.apply_resource(key, Value::Map(props[1]))?
    psh(m, "enabling " + svc, "Set-Service '" + svc + "' -StartupType Manual")?
    status_is(key + ", start refused", down, "error")?
    expect(key + ": the service runs although its start was refused", pid(m, svc)? == "0")?
    status_is(key + ", check after a failed start", m.check_resource(key, Value::Map(props[1]))?, "not_configured")?
    status_is(key + ", run after a failed start", m.apply_resource(key, Value::Map(props[1]))?, "configured")?
    expect(key + ": the run after a failed start did not start the service", pid(m, svc)? != "0")?
    status_is(key + ", second run after a failed start", m.apply_resource(key, Value::Map(props[1]))?, "already_configured")?

    // A restart by hand puts the setting in use, so nothing is left to do.
    deny_stop(m, svc)?
    let hand = m.apply_resource(key, Value::Map(props[2]))?
    allow_stop(m, svc)?
    status_is(key + ", stop denied again", hand, "error")?
    psh(m, "restarting " + svc + " by hand", "Restart-Service '" + svc + "' -Force")?
    status_is(key + ", check after a restart by hand", m.check_resource(key, Value::Map(props[2]))?, "already_configured")?

    // restart = false never restarts, and converges.
    let quiet = props[3]
    quiet.insert("restart", Value::Bool(false))
    let before = pid(m, svc)?
    status_is(key + ", restart = false", m.apply_resource(key, Value::Map(quiet))?, "configured")?
    status_is(key + ", second run with restart = false", m.apply_resource(key, Value::Map(quiet))?, "already_configured")?
    expect(key + ": restart = false restarted the service", pid(m, svc)? == before)
}

fn tcp_props(port: int) -> Map[string, Value] {
    #{ "instance": s("CWRST"), "port": Value::Int(port) }
}

fn as_props(value: string) -> Map[string, Value] {
    #{ "instance": s("CWRST"), "setting": s("ThreadPool\\Process\\MaxThreads"), "value": s(value) }
}

fn run(lab: Lab) -> Result[bool, string] {
    let m = lab.machine("rst01")?

    lab.log("creating the stand-in services")
    psh(m, "creating the services",
        "New-Item -ItemType Directory -Force C:\\cw-rst\\OLAP\\Config | Out-Null\n" +
        "$src = 'public class S : System.ServiceProcess.ServiceBase {{ public static void Main() {{ Run(new S()); }} }}'\n" +
        "Add-Type -TypeDefinition $src -ReferencedAssemblies System.ServiceProcess -OutputType ConsoleApplication -OutputAssembly C:\\cw-rst\\svc.exe\n" +
        "New-Service 'MSSQL$CWRST' -BinaryPathName C:\\cw-rst\\svc.exe -StartupType Manual | Out-Null\n" +
        "New-Service 'SQLAgent$CWRST' -BinaryPathName C:\\cw-rst\\svc.exe -StartupType Manual -DependsOn 'MSSQL$CWRST' | Out-Null\n" +
        "New-Service 'MSOLAP$CWRST' -BinaryPathName C:\\cw-rst\\svc.exe -StartupType Manual | Out-Null\n" +
        "$root = 'HKLM:\\SOFTWARE\\Microsoft\\Microsoft SQL Server'\n" +
        "foreach ($k in 'Instance Names\\SQL', 'Instance Names\\OLAP', 'MSSQL16.CWRST\\MSSQLServer\\SuperSocketNetLib\\Tcp\\IPAll', 'MSAS16.CWRST\\Setup') {{ New-Item -Path \"$root\\$k\" -Force | Out-Null }}\n" +
        "Set-ItemProperty \"$root\\Instance Names\\SQL\" CWRST MSSQL16.CWRST\n" +
        "Set-ItemProperty \"$root\\Instance Names\\OLAP\" CWRST MSAS16.CWRST\n" +
        "Set-ItemProperty \"$root\\MSAS16.CWRST\\Setup\" SQLPath C:\\cw-rst\\OLAP\n" +
        "Set-Content C:\\cw-rst\\OLAP\\Config\\msmdsrv.ini '<ConfigurationSettings><ThreadPool><Process><MaxThreads>0</MaxThreads></Process></ThreadPool></ConfigurationSettings>'\n" +
        "Start-Service 'SQLAgent$CWRST'; Start-Service 'MSOLAP$CWRST'")?

    // Both are tried, so one failure does not hide the other.
    let bad = []
    lab.log("mssql.tcp: a restart that fails is done by the next run")
    if let Err(e) = retried(m, "mssql.tcp", "MSSQL$CWRST", [tcp_props(14331), tcp_props(14332), tcp_props(14333), tcp_props(14334)]) { bad.push(e) }
    if bad.is_empty() && pid(m, "SQLAgent$CWRST")? == "0" { bad.push("mssql.tcp: SQL Server Agent was left stopped after the failed start") }
    lab.log("mssql.analysis_services_setting: a restart that fails is done by the next run")
    if let Err(e) = retried(m, "mssql.analysis_services_setting", "MSOLAP$CWRST", [as_props("11"), as_props("12"), as_props("13"), as_props("14")]) { bad.push(e) }
    if !bad.is_empty() { return Err(bad.join("; ")) }
    Ok(true)
}
