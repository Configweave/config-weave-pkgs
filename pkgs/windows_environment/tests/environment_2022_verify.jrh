use value
use shell

// Reads the variables back through .NET, not the host registry module.
fn verify(facts: Value) -> Result[bool, string] {
    let out = shell::powershell(
        "$ErrorActionPreference = 'Stop'\n" +
        "$bad = New-Object System.Collections.Generic.List[string]\n" +
        "$machine = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SYSTEM\\CurrentControlSet\\Control\\Session Manager\\Environment')\n" +
        "$stale = $machine.GetValue('CW22_STALE', $null, 'DoNotExpandEnvironmentNames')\n" +
        "if ($stale -cne '%SystemRoot%\\cw' -or [string]$machine.GetValueKind('CW22_STALE') -ne 'ExpandString') {{ $bad.Add('CW22_STALE is ' + $stale) }}\n" +
        "if (@($machine.GetValueNames()) -contains 'CW22_GONE') {{ $bad.Add('CW22_GONE is still there') }}\n" +
        "$user = [Microsoft.Win32.Registry]::Users.OpenSubKey('S-1-5-20\\Environment').GetValue('CW22_USER')\n" +
        "if ($user -cne 'network') {{ $bad.Add('CW22_USER is ' + $user) }}\n" +
        "$path = @($machine.GetValue('Path', '', 'DoNotExpandEnvironmentNames').Split(';'))\n" +
        "if (@($path | Where-Object {{ $_ -ceq 'C:\\Cw 2022\\bin' }}).Count -ne 1) {{ $bad.Add('PATH does not hold the entry one time') }}\n" +
        "if ($path -notcontains '%SystemRoot%\\system32') {{ $bad.Add('PATH lost system32') }}\n" +
        "$bad -join '; '\n", Value::Null)?
    if !out.success { return Err("verify failed: " + out.stderr.trim()) }
    let problems = out.stdout.trim()
    if problems != "" { return Err(problems) }
    Ok(true)
}
