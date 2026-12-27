use testlab
use value

// mssql.instance checks what it downloads before it runs it. The setup here
// is a stand-in: it writes ran.txt and registers the instance CWDL under
// Instance Names, which is all features = "RS" is detected by. The MSI is the real go-sqlcmd one,
// and a copy with a changed product name, which breaks its signature.

fn s(v: string) -> Value { Value::String(v) }

fn psh(m: Machine, label: string, script: string) -> Result[string, string] {
    let r = m.powershell("$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'\n" + script)?
    if r.exit_code != 0 {
        return Err(label + " failed (exit " + str(r.exit_code) + "): " + r.stderr + " " + r.stdout)
    }
    Ok(r.stdout.trim())
}

fn base() -> string { "http://localhost:8099/" }

fn setup_props(file: string, sha256: string) -> Value {
    let p = #{ "setup_path": s(base() + file), "instance": s("CWDL"), "features": s("RS") }
    if sha256 != "" { p.insert("setup_sha256", s(sha256)) }
    Value::Map(p)
}

// The stand-in setup, pinned, as an engine install: the tools follow it.
fn tools_props(setup_sha: string, url: string, sha256: string) -> Value {
    let p = #{ "setup_path": s(base() + "unsigned.exe"), "setup_sha256": s(setup_sha), "instance": s("CWDL"), "features": s("SQLENGINE") }
    if url != "" { p.insert("tools_msi_url", s(url)) }
    if sha256 != "" { p.insert("tools_sha256", s(sha256)) }
    Value::Map(p)
}

// Back to a machine on which the stand-in setup never ran.
fn reset(m: Machine) -> Result[string, string] {
    psh(m, "removing the stand-in instance",
        "Remove-Item C:\\cw-dl\\ran.txt -ErrorAction SilentlyContinue\n" +
        "Remove-Item -Recurse 'HKLM:\\SOFTWARE\\Microsoft\\Microsoft SQL Server\\Instance Names' -ErrorAction SilentlyContinue")
}

fn setup_ran(m: Machine) -> Result[bool, string] {
    Ok(psh(m, "reading the instance", "Test-Path C:\\cw-dl\\ran.txt")? == "True")
}

fn sqlcmd_there(m: Machine) -> Result[bool, string] {
    Ok(psh(m, "looking for sqlcmd", "Test-Path 'C:\\Program Files\\sqlcmd\\sqlcmd.exe'")? == "True")
}

fn expect_message(what: string, status: string, message: string, why: string) -> Result[bool, string] {
    if !message.to_lower().contains(why.to_lower()) {
        return Err(what + ": expected an error with '" + why + "', got " + status + " (" + message + ")")
    }
    Ok(true)
}

fn setup_refused(m: Machine, what: string, props: Value, why: string) -> Result[bool, string] {
    let r = m.apply_resource("mssql.instance", props)?
    if setup_ran(m)? { return Err(what + ": the downloaded setup ran (" + r.status + ")") }
    expect_message(what, r.status, r.message, why)
}

fn msi_refused(m: Machine, what: string, props: Value, why: string) -> Result[bool, string] {
    reset(m)?
    let r = m.apply_resource("mssql.instance", props)?
    if sqlcmd_there(m)? { return Err(what + ": the downloaded MSI was installed (" + r.status + ")") }
    if !setup_ran(m)? { return Err(what + ": the setup before it did not run (" + r.message + ")") }
    expect_message(what, r.status, r.message, why)
}

fn sha_of(m: Machine, file: string) -> Result[string, string] {
    psh(m, "hashing " + file, "(Get-FileHash -Algorithm SHA256 C:\\cw-dl\\www\\" + file + ").Hash")
}

fn run(lab: Lab) -> Result[bool, string] {
    let m = lab.machine("dl01")?

    lab.log("building the files and serving them on localhost")
    psh(m, "building the setup files",
        "New-Item -ItemType Directory -Force C:\\cw-dl\\www | Out-Null; Set-Location C:\\cw-dl\\www\n" +
        "$src = 'using Microsoft.Win32; public class P {{ public static int Main() {{ ' +\n" +
        "  'System.IO.File.WriteAllText(@\"C:\\cw-dl\\ran.txt\", \"ran\"); ' +\n" +
        "  'foreach (string n in new[] {{ \"RS\", \"SQL\" }}) using (RegistryKey k = Registry.LocalMachine.CreateSubKey(@\"SOFTWARE\\Microsoft\\Microsoft SQL Server\\Instance Names\\\" + n)) {{ k.SetValue(\"CWDL\", \"MSRS13.CWDL\"); }} return 0; }} }}'\n" +
        "Add-Type -TypeDefinition $src -OutputType ConsoleApplication -OutputAssembly C:\\cw-dl\\www\\unsigned.exe\n" +
        "Copy-Item unsigned.exe other.exe\n" +
        "$c = New-SelfSignedCertificate -Type CodeSigningCert -Subject 'CN=Weave Test, O=Weave Test' -CertStoreLocation Cert:\\LocalMachine\\My\n" +
        "Export-Certificate -Cert $c -FilePath C:\\cw-dl\\weave.cer | Out-Null\n" +
        "Import-Certificate -FilePath C:\\cw-dl\\weave.cer -CertStoreLocation Cert:\\LocalMachine\\Root | Out-Null\n" +
        "$r = Set-AuthenticodeSignature -FilePath C:\\cw-dl\\www\\other.exe -Certificate $c\n" +
        "if ($r.Status -ne 'Valid') {{ throw ('signing other.exe: ' + $r.Status) }}\n" +
        "Copy-Item C:\\Windows\\System32\\where.exe microsoft.exe")?
    psh(m, "preparing the MSI",
        "[Net.ServicePointManager]::SecurityProtocol = 'Tls12'\n" +
        "$rel = Invoke-RestMethod -UseBasicParsing https://api.github.com/repos/microsoft/go-sqlcmd/releases/latest -Headers @{{ 'User-Agent' = 'config-weave' }}\n" +
        "$u = @($rel.assets | Where-Object {{ $_.name -like '*amd64.msi' }})[0].browser_download_url\n" +
        "Invoke-WebRequest -UseBasicParsing $u -OutFile C:\\cw-dl\\www\\changed.msi\n" +
        "$i = New-Object -ComObject WindowsInstaller.Installer\n" +
        "$db = $i.GetType().InvokeMember('OpenDatabase', 'InvokeMethod', $null, $i, @('C:\\cw-dl\\www\\changed.msi', 1))\n" +
        "$q = 'UPDATE Property SET Value = ''Weave sqlcmd'' WHERE Property = ''ProductName'''.Replace('Property SET Value', '`Property` SET `Value`').Replace('WHERE Property', 'WHERE `Property`')\n" +
        "$v = $db.GetType().InvokeMember('OpenView', 'InvokeMethod', $null, $db, @($q))\n" +
        "$v.GetType().InvokeMember('Execute', 'InvokeMethod', $null, $v, $null) | Out-Null\n" +
        "$v.GetType().InvokeMember('Close', 'InvokeMethod', $null, $v, $null) | Out-Null\n" +
        "$db.GetType().InvokeMember('Commit', 'InvokeMethod', $null, $db, $null) | Out-Null")?
    // A scheduled task, so the server outlives the command that starts it.
    psh(m, "starting the file server",
        "Set-Content C:\\cw-dl\\serve.ps1 @'\n" +
        "$l = New-Object Net.HttpListener; $l.Prefixes.Add('http://localhost:8099/'); $l.Start()\n" +
        "while ($true) {{\n" +
        "  $c = $l.GetContext()\n" +
        "  try {{\n" +
        "    $b = [IO.File]::ReadAllBytes('C:\\cw-dl\\www\\' + [IO.Path]::GetFileName($c.Request.Url.LocalPath))\n" +
        "    $c.Response.ContentLength64 = $b.Length; $c.Response.OutputStream.Write($b, 0, $b.Length)\n" +
        "  }} catch {{ $c.Response.StatusCode = 404 }}\n" +
        "  try {{ $c.Response.Close() }} catch {{ }}\n" +
        "}}\n" +
        "'@\n" +
        "$a = New-ScheduledTaskAction -Execute powershell.exe -Argument '-NoProfile -ExecutionPolicy Bypass -File C:\\cw-dl\\serve.ps1'\n" +
        "Register-ScheduledTask -TaskName cw-dl -Action $a -User SYSTEM -RunLevel Highest | Out-Null; Start-ScheduledTask cw-dl\n" +
        "for ($n = 0; $n -lt 30; $n++) {{ try {{ Invoke-WebRequest -UseBasicParsing http://localhost:8099/unsigned.exe -OutFile C:\\cw-dl\\probe.bin; exit 0 }} catch {{ Start-Sleep 1 }} }}\n" +
        "throw 'the file server does not answer'")?

    lab.log("setup_path: a file that fails the check does not run")
    setup_refused(m, "unsigned setup", setup_props("unsigned.exe", ""), "signature is NotSigned")?
    setup_refused(m, "setup signed by someone else", setup_props("other.exe", ""), "not Microsoft")?
    setup_refused(m, "setup with another setup_sha256", setup_props("unsigned.exe", sha_of(m, "microsoft.exe")?), "sha256")?

    // where.exe gets the setup arguments and exits 2, so its exit code in
    // the error shows that a Microsoft-signed file still runs without a hash.
    lab.log("setup_path: a file that passes the check runs")
    let signed = m.apply_resource("mssql.instance", setup_props("microsoft.exe", ""))?
    if !signed.message.contains("setup.exe failed (exit 2)") {
        return Err("Microsoft-signed setup without setup_sha256 did not run: " + signed.status + " (" + signed.message + ")")
    }
    let setup_sha = sha_of(m, "unsigned.exe")?
    let pinned = setup_props("unsigned.exe", setup_sha)
    let r = m.apply_resource("mssql.instance", pinned)?
    if r.status != "configured" || !setup_ran(m)? {
        return Err("setup matching setup_sha256 did not run: " + r.status + " (" + r.message + ")")
    }
    let r2 = m.apply_resource("mssql.instance", pinned)?
    if r2.status != "already_configured" { return Err("not idempotent: " + r2.status + " (" + r2.message + ")") }

    // The stand-in registers an engine without a service, so these runs end
    // in an error after the tools install, which is the part that counts.
    lab.log("tools_msi_url: only an MSI that passes the check is installed")
    let changed = sha_of(m, "changed.msi")?
    msi_refused(m, "changed MSI", tools_props(setup_sha, base() + "changed.msi", ""), "signature is")?
    msi_refused(m, "MSI with another tools_sha256", tools_props(setup_sha, base() + "changed.msi", sha_of(m, "microsoft.exe")?), "sha256")?
    reset(m)?
    let own = m.apply_resource("mssql.instance", tools_props(setup_sha, base() + "changed.msi", changed))?
    if !sqlcmd_there(m)? { return Err("the MSI matching tools_sha256 was not installed: " + own.status + " (" + own.message + ")") }

    psh(m, "uninstalling sqlcmd",
        "$p = Get-ItemProperty HKLM:\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\* | Where-Object {{ $_.DisplayName -eq 'Weave sqlcmd' }}\n" +
        "$x = Start-Process msiexec.exe -ArgumentList '/x', $p.PSChildName, '/qn', '/norestart' -Wait -PassThru\n" +
        "if ($x.ExitCode -ne 0) {{ throw ('msiexec exited ' + $x.ExitCode) }}")?
    if sqlcmd_there(m)? { return Err("sqlcmd is still there after its uninstall") }
    reset(m)?
    let latest = m.apply_resource("mssql.instance", tools_props(setup_sha, "", ""))?
    if !sqlcmd_there(m)? {
        return Err("the published go-sqlcmd MSI was not installed without tools_sha256: " + latest.status + " (" + latest.message + ")")
    }
    Ok(true)
}
