use value
use shell

// Compares each PATH as one string, through .NET, so a changed, lost or
// moved entry fails: the other entries must be exactly what setup.ps1 left.
fn verify(facts: Value) -> Result[bool, string] {
    let out = shell::powershell(
        "$ErrorActionPreference = 'Stop'\n" +
        "$bad = New-Object System.Collections.Generic.List[string]\n" +
        "$machine = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SYSTEM\\CurrentControlSet\\Control\\Session Manager\\Environment')\n" +
        "$users = [Microsoft.Win32.Registry]::Users\n" +
        "function Want($key, $data) {{\n" +
        "  $have = $key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')\n" +
        "  if ($have -cne $data) {{ $bad.Add('PATH in ' + $key.Name + ' is [' + $have + '], wanted [' + $data + ']') }}\n" +
        "  if ([string]$key.GetValueKind('Path') -ne 'ExpandString') {{ $bad.Add('PATH in ' + $key.Name + ' is a ' + $key.GetValueKind('Path')) }}\n" +
        "}}\n" +
        "$base = [IO.File]::ReadAllText('C:\\cw-env\\machine-path.txt').TrimEnd(';')\n" +
        "Want $machine ($base + ';C:\\CwKeep\\;C:\\Program Files\\Cw Tool\\bin;%ProgramData%\\cw\\')\n" +
        "Want $users.OpenSubKey('S-1-5-20\\Environment') 'C:\\Cw Keep;\"C:\\cw;semi\";;C:/CwDup/;c:\\cwdup;%USERPROFILE%\\bin'\n" +
        "Want $users.OpenSubKey('S-1-5-19\\Environment') 'C:\\CwOnly'\n" +
        "$own = @($users.OpenSubKey('S-1-5-18\\Environment').GetValue('Path', '', 'DoNotExpandEnvironmentNames') -split ';')\n" +
        "if ($own[-1] -cne 'C:\\CwOwn') {{ $bad.Add('the PATH of SYSTEM is ' + ($own -join ';')) }}\n" +
        // Seven steps change something, and each sends one message.
        "$heard = @(Get-Content C:\\cw-env\\path.log | Where-Object {{ $_ -eq 'Environment' }}).Count\n" +
        "if ($heard -ne 7) {{ $bad.Add('a running program heard ' + $heard + ' changes, wanted 7') }}\n" +
        "$bad -join '; '\n", Value::Null)?
    if !out.success { return Err("verify failed: " + out.stderr.trim()) }
    let problems = out.stdout.trim()
    if problems != "" { return Err(problems) }
    Ok(true)
}
