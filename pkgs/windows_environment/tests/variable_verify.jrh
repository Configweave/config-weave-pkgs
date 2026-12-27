use value
use shell

// Reads the variables back through .NET, not the host registry module the
// resource uses, and prints what is wrong.
fn verify(facts: Value) -> Result[bool, string] {
    let out = shell::powershell(
        "$ErrorActionPreference = 'Stop'\n" +
        "$bad = New-Object System.Collections.Generic.List[string]\n" +
        "$machine = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SYSTEM\\CurrentControlSet\\Control\\Session Manager\\Environment')\n" +
        "$users = [Microsoft.Win32.Registry]::Users\n" +
        "$own = $users.OpenSubKey('S-1-5-18\\Environment')\n" +
        "$local = $users.OpenSubKey('S-1-5-19\\Environment')\n" +
        "$network = $users.OpenSubKey('S-1-5-20\\Environment')\n" +
        "function Want($key, $name, $kind, $data) {{\n" +
        "  $have = $key.GetValue($name, $null, 'DoNotExpandEnvironmentNames')\n" +
        "  if ($null -eq $have) {{ $bad.Add($name + ' is missing in ' + $key.Name); return }}\n" +
        "  if ([string]$key.GetValueKind($name) -ne $kind -or $have -cne $data) {{ $bad.Add($name + ' in ' + $key.Name + ' is ' + $key.GetValueKind($name) + ' [' + $have + ']') }}\n" +
        "}}\n" +
        "Want $machine 'CW_NEW' 'String' ('it''s \"quoted\" ' + [char]0xE9 + ' & 100%')\n" +
        "Want $machine 'CW_REFERENCE' 'ExpandString' '%SystemRoot%\\cw'\n" +
        "Want $machine 'CW_LITERAL' 'String' '%SystemRoot%\\cw'\n" +
        "Want $machine 'CW_EXPAND' 'ExpandString' 'plain'\n" +
        "Want $machine 'CW_STALE' 'String' 'new'\n" +
        "Want $machine 'CW_KIND' 'ExpandString' '%SystemRoot%\\cw'\n" +
        "Want $machine 'CW_EITHER' 'ExpandString' 'plain'\n" +
        "Want $own 'CW_USER' 'String' 'own'\n" +
        "Want $network 'CW_USER' 'String' 'network'\n" +
        "Want $local 'CW_USER' 'String' 'local'\n" +
        "foreach ($name in 'CW_GONE', 'CW_NUMBER', 'CW_NEVER', 'CW_EMPTY', 'CW_WRONG', 'CW_USER') {{ if (@($machine.GetValueNames()) -contains $name) {{ $bad.Add($name + ' should not be a machine variable') }} }}\n" +
        "if (@($network.GetValueNames()) -contains 'CW_GONE') {{ $bad.Add('the user variable CW_GONE is still there') }}\n" +
        "if ($machine.GetValue('Path') -eq 'C:\\only') {{ $bad.Add('PATH was replaced') }}\n" +
        // Twelve steps change something, and each sends one message.
        "$heard = @(Get-Content C:\\cw-env\\variable.log | Where-Object {{ $_ -eq 'Environment' }}).Count\n" +
        "if ($heard -ne 12) {{ $bad.Add('a running program heard ' + $heard + ' changes, wanted 12') }}\n" +
        "$bad -join '; '\n", Value::Null)?
    if !out.success { return Err("verify failed: " + out.stderr.trim()) }
    let problems = out.stdout.trim()
    if problems != "" { return Err(problems) }
    Ok(true)
}
