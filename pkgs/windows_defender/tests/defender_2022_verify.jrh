use value
use shell

// The exclusion, the preference and the state of the engine.
fn verify(facts: Value) -> Result[bool, string] {
    let out = shell::powershell(
        "$ErrorActionPreference = 'Stop'\n" +
        "$bad = New-Object System.Collections.Generic.List[string]\n" +
        "$p = Get-MpPreference\n" +
        "if (@($p.ExclusionPath) -notcontains 'C:\\weave-defender-2022') {{ $bad.Add('the path exclusion is missing') }}\n" +
        "if ([int]$p.ScanScheduleDay -ne 7) {{ $bad.Add('ScanScheduleDay is ' + $p.ScanScheduleDay) }}\n" +
        "if (-not (Get-MpComputerStatus).RealTimeProtectionEnabled) {{ $bad.Add('real-time protection is off') }}\n" +
        "$bad -join '; '\n", Value::Null)?
    if !out.success { return Err("verify failed: " + out.stderr.trim()) }
    let problems = out.stdout.trim()
    if problems != "" { return Err(problems) }
    Ok(true)
}
