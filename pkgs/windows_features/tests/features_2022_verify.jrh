use value
use shell

// The state of each feature, from the cmdlet that owns it.
fn verify(facts: Value) -> Result[bool, string] {
    let out = shell::powershell(
        "$ErrorActionPreference = 'Stop'\n" +
        "$bad = New-Object System.Collections.Generic.List[string]\n" +
        "function Same($name, $have, $want) {{ if ([string]$have -ne $want) {{ $bad.Add($name + ' is ' + $have + ', wanted ' + $want) }} }}\n" +
        "Same 'Telnet-Client' (Get-WindowsFeature -Name Telnet-Client).InstallState 'Installed'\n" +
        "Same 'TFTP' (Get-WindowsOptionalFeature -Online -FeatureName TFTP).State 'Enabled'\n" +
        "Same 'SimpleTCP' (Get-WindowsOptionalFeature -Online -FeatureName SimpleTCP).State 'Disabled'\n" +
        "Same 'OpenSSH.Client' (Get-WindowsCapability -Online -Name 'OpenSSH.Client~~~~0.0.1.0').State 'NotPresent'\n" +
        "$bad -join '; '\n", Value::Null)?
    if !out.success { return Err("verify failed: " + out.stderr.trim()) }
    let problems = out.stdout.trim()
    if problems != "" { return Err(problems) }
    Ok(true)
}
