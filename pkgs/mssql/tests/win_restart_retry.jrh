use testlab
use value

// A restart that fails after the setting was written is done by the next
// run (mssql.tcp and mssql.analysis_services_setting). Both resources only
// need the registry entries and a service of the right name, so the services
// here are stand-ins and no SQL Server media is needed: MSSQL$CWRST with
// SQLAgent$CWRST depending on it, and MSOLAP$CWRST. For mssql.instance and
// mssql.availability_group, which ask the engine too, a stand-in sqlcmd
// answers, and a stand-in setup.exe records what it is told to.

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

// Both ask the engine through sqlcmd. The stand-in reports the group and
// every property as wanted, and HADR as the registry has it. The stand-in
// setup records FULLTEXT and POLYBASE under their names and DQ under another
// one, and writes a line to setup.log each time it runs. setup.exe has the
// versions of the one of SQL Server 2022, setup15.exe those of 2019.
fn stand_in_tools(m: Machine) -> Result[string, string] {
    psh(m, "building the stand-in sqlcmd and setup",
        "New-Item -ItemType Directory -Force 'C:\\Program Files\\sqlcmd' | Out-Null\n" +
        "$key = 'SOFTWARE\\Microsoft\\Microsoft SQL Server\\MSSQL16.CWRST\\'\n" +
        "$sql = 'public class Q {{ public static int Main() {{ string q = System.Console.In.ReadToEnd(); string a = \"1\"; ' +\n" +
        "  'if (q.Contains(\"ROW\")) a = \"ROW\"; ' +\n" +
        "  'else if (q.Contains(\"Collation\")) a = \"SQL_Latin1_General_CP1_CI_AS|Developer Edition (64-bit)\"; ' +\n" +
        "  'else if (q.Contains(\"IsHadrEnabled\")) a = System.Convert.ToString(Microsoft.Win32.Registry.GetValue(@\"HKEY_LOCAL_MACHINE\\' + $key + 'MSSQLServer\\HADR\", \"HADR_Enabled\", 0)); ' +\n" +
        "  'System.Console.WriteLine(a); return 0; }} }}'\n" +
        "Add-Type -TypeDefinition $sql -OutputType ConsoleApplication -OutputAssembly 'C:\\Program Files\\sqlcmd\\sqlcmd.exe'\n" +
        "$setup = 'public class P {{ public static int Main(string[] a) {{ string f = System.IO.File.ReadAllText(a[0].Substring(a[0].IndexOf((char)61) + 1)); ' +\n" +
        "  'System.IO.File.AppendAllText(@\"C:\\cw-rst\\setup.log\", \"ran\\r\\n\"); ' +\n" +
        "  'using (Microsoft.Win32.RegistryKey k = Microsoft.Win32.Registry.LocalMachine.CreateSubKey(@\"' + $key + 'ConfigurationState\")) {{ ' +\n" +
        "  'if (f.Contains(\"FULLTEXT\")) k.SetValue(\"SQL_FullText_Adv\", 1); if (f.Contains(\"DQ\")) k.SetValue(\"CW_Other_Name\", 1); ' +\n" +
        "  'if (f.Contains(\"POLYBASE\")) k.SetValue(\"SQL_Polybase_Core_Inst\", 1); }} return 0; }} }}'\n" +
        "Add-Type -TypeDefinition ('[assembly: System.Reflection.AssemblyFileVersion(\"2022.160.1000.6\")] [assembly: System.Reflection.AssemblyInformationalVersion(\"16.0.1000.6\")] ' + $setup) -OutputType ConsoleApplication -OutputAssembly C:\\cw-rst\\setup.exe\n" +
        "Add-Type -TypeDefinition ('[assembly: System.Reflection.AssemblyFileVersion(\"2019.150.2000.5\")] [assembly: System.Reflection.AssemblyInformationalVersion(\"15.0.2000.5\")] ' + $setup.Replace('class P', 'class P15')) -OutputType ConsoleApplication -OutputAssembly C:\\cw-rst\\setup15.exe\n" +
        "$root = 'HKLM:\\' + $key\n" +
        "New-Item -Path ($root + 'MSSQLServer\\HADR') -Force | Out-Null; New-Item -Path ($root + 'ConfigurationState') -Force | Out-Null\n" +
        "Set-ItemProperty ($root + 'MSSQLServer') LoginMode 1; Set-ItemProperty ($root + 'MSSQLServer\\SuperSocketNetLib\\Tcp') Enabled 1\n" +
        "Set-ItemProperty ($root + 'ConfigurationState') SQL_Engine_Core_Inst 1")
}

fn agent() -> string { "SQLAgent$CWRST" }

fn hadr_off(m: Machine) -> Result[string, string] {
    psh(m, "turning HADR off", "Set-ItemProperty 'HKLM:\\SOFTWARE\\Microsoft\\Microsoft SQL Server\\MSSQL16.CWRST\\MSSQLServer\\HADR' HADR_Enabled 0")
}

// Applies `props` while SQL Server Agent cannot start: the engine restarts,
// and the Agent stays stopped. Every resource needs something to write, and
// availability_group only ever writes HADR_Enabled.
fn agent_start_refused(m: Machine, key: string, props: Value) -> Result[bool, string] {
    hadr_off(m)?
    psh(m, "disabling the Agent", "Set-Service 'SQLAgent$CWRST' -StartupType Manual; Start-Service 'SQLAgent$CWRST'; Set-Service 'SQLAgent$CWRST' -StartupType Disabled")?
    let old = pid(m, "MSSQL$CWRST")?
    let r = m.apply_resource(key, props)?
    status_is(key + ", Agent start refused", r, "error")?
    let now = pid(m, "MSSQL$CWRST")?
    expect(key + ": the engine did not restart", now != old && now != "0")?
    expect(key + ": the Agent runs although its start was refused", pid(m, agent())? == "0")
}

fn agent_enabled(m: Machine) -> Result[string, string] {
    psh(m, "enabling the Agent", "Set-Service 'SQLAgent$CWRST' -StartupType Manual")
}

// The engine restarted and the Agent did not: the next runs start the Agent,
// or say that it does not start, and leave the engine alone. props[0..3] ask
// for a different value each.
fn agent_left(m: Machine, key: string, props: List[Value]) -> Result[bool, string] {
    agent_start_refused(m, key, props[0])?
    let engine = pid(m, "MSSQL$CWRST")?
    status_is(key + ", check with the Agent left stopped", m.check_resource(key, props[0])?, "not_configured")?
    let again = m.apply_resource(key, props[0])?
    status_is(key + ", Agent start refused again", again, "error")?
    expect(key + ": the error does not name the Agent: " + again.message, again.message.contains(agent()))?
    agent_enabled(m)?
    status_is(key + ", run with the Agent left stopped", m.apply_resource(key, props[0])?, "configured")?
    expect(key + ": the Agent was left stopped", pid(m, agent())? != "0")?
    expect(key + ": the engine restarted again for the Agent", pid(m, "MSSQL$CWRST")? == engine)?
    status_is(key + ", second run", m.apply_resource(key, props[0])?, "already_configured")?

    // Another setting is written while the Agent is left stopped.
    agent_start_refused(m, key, props[1])?
    agent_enabled(m)?
    hadr_off(m)?
    status_is(key + ", next setting with the Agent left stopped", m.apply_resource(key, props[2])?, "configured")?
    expect(key + ": the Agent was left stopped after the next setting", pid(m, agent())? != "0")?

    // Someone starts the Agent, and stops it later: it stays stopped.
    agent_start_refused(m, key, props[3])?
    agent_enabled(m)?
    psh(m, "starting the Agent by hand", "Start-Service 'SQLAgent$CWRST'")?
    status_is(key + ", check after the Agent was started by hand", m.check_resource(key, props[3])?, "already_configured")?
    psh(m, "stopping the Agent by hand", "Stop-Service 'SQLAgent$CWRST'")?
    status_is(key + ", check after the Agent was stopped by hand", m.check_resource(key, props[3])?, "already_configured")?

    // A restart does not start it either.
    hadr_off(m)?
    status_is(key + ", restart with the Agent stopped by hand", m.apply_resource(key, props[0])?, "configured")?
    expect(key + ": an Agent that was stopped by hand was started", pid(m, agent())? == "0")?
    status_is(key + ", second run with the Agent stopped by hand", m.apply_resource(key, props[0])?, "already_configured")
}

fn instance_props(extra: Map[string, Value]) -> Value {
    extra.insert("instance", s("CWRST"))
    extra.insert("setup_path", s("C:\\cw-rst\\setup.exe"))
    Value::Map(extra)
}

fn setup_runs(m: Machine) -> Result[string, string] {
    psh(m, "counting the setup runs", "@(Get-Content C:\\cw-rst\\setup.log -ErrorAction SilentlyContinue).Count")
}

fn state_value(m: Machine, name: string, value: string) -> Result[string, string] {
    psh(m, "recording " + name, "Set-ItemProperty 'HKLM:\\SOFTWARE\\Microsoft\\Microsoft SQL Server\\MSSQL16.CWRST\\ConfigurationState' " + name + " " + value)
}

// Setup succeeds and does not record DQ under the expected name.
fn feature_not_recorded(m: Machine) -> Result[bool, string] {
    let want = instance_props(#{ "features": s("SQLENGINE,FULLTEXT,DQ") })
    let says = |what: string, r: StepResult| -> Result[bool, string] {
        status_is(what, r, "error")?
        expect(what + ": the error does not name DQ and what setup recorded: " + r.message,
            r.message.contains("DQ") && r.message.contains("CW_Other_Name"))
    }
    says("feature not recorded", m.apply_resource("mssql.instance", want)?)?
    expect("setup did not run once", setup_runs(m)? == "1")?
    says("feature not recorded, check", m.check_resource("mssql.instance", want)?)?
    says("feature not recorded, next run", m.apply_resource("mssql.instance", want)?)?
    expect("the next run started setup again", setup_runs(m)? == "1")?
    status_is("the features that setup recorded", m.apply_resource("mssql.instance", instance_props(#{ "features": s("SQLENGINE,FULLTEXT") }))?, "already_configured")?

    // Setup is tried again once the record is another one.
    state_value(m, "CW_By_Hand", "1")?
    says("feature not recorded, after a change", m.apply_resource("mssql.instance", want)?)?
    expect("setup did not run again after a change", setup_runs(m)? == "2")?
    state_value(m, "SQL_DQ_Full", "1")?
    status_is("feature recorded", m.apply_resource("mssql.instance", want)?, "already_configured")
}

// A feature, or the engine, that setup recorded as not completely installed is
// an error in check and apply, and setup does not start for it.
fn feature_incomplete(m: Machine) -> Result[bool, string] {
    let want = instance_props(#{ "features": s("SQLENGINE,FULLTEXT,DQ") })
    let runs = setup_runs(m)?
    for c in [["SQL_FullText_Adv", "FULLTEXT", "2", "/FEATURES=FULLTEXT'"], ["SQL_Engine_Core_Inst", "SQLENGINE", "3", "/FEATURES=SQLENGINE,FULLTEXT,DQ'"]] {
        state_value(m, c[0], c[2])?
        let results = [m.check_resource("mssql.instance", want)?, m.apply_resource("mssql.instance", want)?]
        state_value(m, c[0], "1")?
        for r in results {
            status_is(c[1] + " not completely installed", r, "error")?
            for part in [c[1], c[0] + " = " + c[2], "/ACTION=Uninstall /INSTANCENAME=CWRST " + c[3]] {
                expect(c[1] + " not completely installed: the error does not have '" + part + "': " + r.message, r.message.contains(part))?
            }
        }
    }
    expect("setup ran for a feature that is not completely installed", setup_runs(m)? == runs)?
    status_is("all features complete again", m.check_resource("mssql.instance", want)?, "already_configured")
}

// This test runs as SYSTEM, for which SQL Server 2022 setup cannot add POLYBASE.
fn polybase_refused(m: Machine) -> Result[bool, string] {
    let want = instance_props(#{ "features": s("SQLENGINE,FULLTEXT,DQ,POLYBASE") })
    let runs = setup_runs(m)?
    status_is("POLYBASE as SYSTEM, check", m.check_resource("mssql.instance", want)?, "not_configured")?
    let r = m.apply_resource("mssql.instance", want)?
    status_is("POLYBASE as SYSTEM", r, "error")?
    expect("POLYBASE as SYSTEM: the error does not say what to do: " + r.message, r.message.contains("POLYBASE") && r.message.contains("SYSTEM"))?
    expect("setup ran for POLYBASE as SYSTEM", setup_runs(m)? == runs)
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

// One setup run adds POLYBASE and does not record DQ. The step is an error, and
// once DQ is out of the features the next run restarts the engine, which does
// not see PolyBase before.
fn polybase_restart_kept(m: Machine) -> Result[bool, string] {
    let svc = "MSSQL$CWRST"
    psh(m, "taking DQ out of the record", "Remove-ItemProperty 'HKLM:\\SOFTWARE\\Microsoft\\Microsoft SQL Server\\MSSQL16.CWRST\\ConfigurationState' SQL_DQ_Full; Start-Service '" + svc + "'")?
    // The record is another one than at the last try, so setup runs for DQ.
    state_value(m, "CW_Polybase", "1")?
    let old = pid(m, svc)?
    let runs = setup_runs(m)?
    let r = apply_as_admin(m, instance_props(#{ "features": s("SQLENGINE,FULLTEXT,DQ,POLYBASE") }))?
    expect("POLYBASE with a feature that setup did not record: " + r, r.starts_with("error|") && r.contains("did not record DQ"))?
    expect("setup did not run for POLYBASE", setup_runs(m)? != runs)?
    expect("the engine restarted in the run that failed", pid(m, svc)? == old)?
    let want = instance_props(#{ "features": s("SQLENGINE,FULLTEXT,POLYBASE") })
    status_is("POLYBASE without the feature that setup did not record", m.apply_resource("mssql.instance", want)?, "configured")?
    let now = pid(m, svc)?
    expect("the engine did not restart after POLYBASE was added", now != old && now != "0")?
    status_is("POLYBASE without the feature that setup did not record, second run", m.apply_resource("mssql.instance", want)?, "already_configured")?
    expect("the engine restarted again for nothing", pid(m, svc)? == now)
}

// A new instance: SYSTEM is refused before setup starts, but only for the
// setup of SQL Server 2022. The stand-in setup makes no instance, so a step
// for which it does start fails after it.
fn polybase_new_instance(m: Machine) -> Result[bool, string] {
    let want = |setup: string| -> Value {
        Value::Map(#{ "instance": s("CWNEW"), "setup_path": s("C:\\cw-rst\\" + setup), "features": s("SQLENGINE,POLYBASE") })
    }
    let runs = setup_runs(m)?
    let r = m.apply_resource("mssql.instance", want("setup.exe"))?
    status_is("new instance with POLYBASE as SYSTEM", r, "error")?
    expect("setup ran for a new instance with POLYBASE as SYSTEM: " + r.message, setup_runs(m)? == runs)?
    expect("new instance with POLYBASE as SYSTEM: the error does not say what to do: " + r.message, r.message.contains("cannot add POLYBASE to instance CWNEW when it runs as SYSTEM"))?
    m.apply_resource("mssql.instance", want("setup15.exe"))?
    let older = setup_runs(m)?
    expect("setup of SQL Server 2019 did not run for a new instance with POLYBASE", older != runs)?
    apply_as_admin(m, want("setup.exe"))?
    expect("setup did not run for a new instance with POLYBASE as an administrator", setup_runs(m)? != older)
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

    stand_in_tools(m)?
    lab.log("SQL Server Agent that did not start after a restart is started by the next run")
    if let Err(e) = agent_left(m, "mssql.tcp", [14341, 14342, 14343, 14344].map(|p| Value::Map(tcp_props(p)))) { bad.push(e) }
    if let Err(e) = agent_left(m, "mssql.instance", ["b1", "b2", "b3", "b4"].map(|d| instance_props(#{ "backup_dir": s("C:\\cw-rst\\" + d) }))) { bad.push(e) }
    let ag = Value::Map(#{ "name": s("cw_ag"), "instance": s("CWRST") })
    if let Err(e) = agent_left(m, "mssql.availability_group", [ag, ag, ag, ag]) { bad.push(e) }
    lab.log("mssql.instance: a feature that setup did not record is an error, and setup runs once")
    if let Err(e) = feature_not_recorded(m) { bad.push(e) }
    lab.log("mssql.instance: a feature that is not completely installed is an error")
    if let Err(e) = feature_incomplete(m) { bad.push(e) }
    lab.log("mssql.instance: POLYBASE on an existing engine is refused for SYSTEM")
    if let Err(e) = polybase_refused(m) { bad.push(e) }
    psh(m, "creating a local administrator",
        "New-LocalUser cwadm -Password (ConvertTo-SecureString 'Local-Adm-7731!' -AsPlainText -Force) | Out-Null\n" +
        "Add-LocalGroupMember -SID S-1-5-32-544 -Member cwadm")?
    lab.log("mssql.instance: the restart after POLYBASE is kept when setup did not record another feature")
    if let Err(e) = polybase_restart_kept(m) { bad.push(e) }
    lab.log("mssql.instance: a new instance with POLYBASE is refused for SYSTEM")
    if let Err(e) = polybase_new_instance(m) { bad.push(e) }
    if !bad.is_empty() { return Err(bad.join("; ")) }
    Ok(true)
}
