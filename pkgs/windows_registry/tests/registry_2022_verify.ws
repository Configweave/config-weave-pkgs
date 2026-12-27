use value
use shell

// Reads everything back through .NET, not the host registry module.
fn verify(facts: Value) -> Result[bool, string] {
    let out = shell::powershell(
        "$ErrorActionPreference = 'Stop'\n" +
        "$bad = New-Object System.Collections.Generic.List[string]\n" +
        "$k = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\\ConfigWeaveTest2022')\n" +
        "$have = [string]$k.GetValueKind('expand') + ' ' + $k.GetValue('expand', '', 'DoNotExpandEnvironmentNames')\n" +
        "if ($have -cne 'ExpandString %SystemRoot%\\cw') {{ $bad.Add('expand is ' + $have) }}\n" +
        "$have = [string]$k.GetValueKind('big') + ' ' + $k.GetValue('big')\n" +
        "if ($have -cne 'QWord -1') {{ $bad.Add('big is ' + $have) }}\n" +
        "if (@($k.GetValueNames()) -contains 'gone') {{ $bad.Add('gone still exists') }}\n" +
        "if (@($k.GetSubKeyNames()) -contains 'Doomed') {{ $bad.Add('Doomed still exists') }}\n" +
        "$rules = @($k.OpenSubKey('Exact').GetAccessControl().GetAccessRules($true, $false, [Security.Principal.SecurityIdentifier]) | ForEach-Object {{ $_.IdentityReference.Value + '/' + $_.AccessControlType + '/' + $_.RegistryRights }}) -join ','\n" +
        "if ($rules -cne 'S-1-5-32-545/Allow/ReadKey') {{ $bad.Add('Exact holds ' + $rules) }}\n" +
        "$bad -join '; '\n", Value::Null)?
    if !out.success { return Err("verify failed: " + out.stderr.trim()) }
    let problems = out.stdout.trim()
    if problems != "" { return Err(problems) }
    Ok(true)
}
