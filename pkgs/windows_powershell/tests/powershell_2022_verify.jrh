use value
use shell

// The installed version, its endpoints, and both policies.
fn verify(facts: Value) -> Result[bool, string] {
    let out = shell::powershell(
        "$ErrorActionPreference = 'Stop'\n" +
        "$bad = New-Object System.Collections.Generic.List[string]\n" +
        "$pwsh = 'C:\\Program Files\\PowerShell\\7\\pwsh.exe'\n" +
        "$version = & $pwsh -NoProfile -NonInteractive -Command '$PSVersionTable.PSVersion.ToString()'\n" +
        "if ($version -ne '7.5.4') {{ $bad.Add('pwsh reports ' + $version) }}\n" +
        "if (@(Get-PSSessionConfiguration -Name PowerShell.7* -ErrorAction SilentlyContinue).Count -lt 1) {{ $bad.Add('no PowerShell 7 endpoint is registered') }}\n" +
        "$policy = (Get-Content -Raw 'C:\\Program Files\\PowerShell\\7\\powershell.config.json' | ConvertFrom-Json).'Microsoft.PowerShell:ExecutionPolicy'\n" +
        "if ($policy -ne 'AllSigned') {{ $bad.Add('the PowerShell 7 machine policy is ' + $policy) }}\n" +
        "$policy = [string](Get-ItemProperty HKCU:\\Software\\Microsoft\\PowerShell\\1\\ShellIds\\Microsoft.PowerShell).ExecutionPolicy\n" +
        "if ($policy -ne 'RemoteSigned') {{ $bad.Add('the Windows PowerShell user policy is ' + $policy) }}\n" +
        "$bad -join '; '\n", Value::Null)?
    if !out.success { return Err("verify failed: " + out.stderr.trim()) }
    let problems = out.stdout.trim()
    if problems != "" { return Err(problems) }
    Ok(true)
}
