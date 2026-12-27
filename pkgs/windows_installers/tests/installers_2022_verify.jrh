use value
use shell

// Both Uninstall keys, and the installed program.
fn verify(facts: Value) -> Result[bool, string] {
    let out = shell::powershell(
        "$ErrorActionPreference = 'Stop'\n" +
        "$bad = New-Object System.Collections.Generic.List[string]\n" +
        "$key = 'HKLM:\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\'\n" +
        "if (-not (Test-Path 'C:\\Program Files\\7-Zip\\7z.exe')) {{ $bad.Add('7-Zip is not installed') }}\n" +
        "$have = (Get-ItemProperty -LiteralPath ($key + '{{23170F69-40C1-2702-2409-000001000000}}')).DisplayVersion\n" +
        "if ($have -ne '24.09.00.0') {{ $bad.Add('7-Zip is at ' + $have) }}\n" +
        "$have = (Get-ItemProperty -LiteralPath ($key + 'cw-exe-2022')).DisplayVersion\n" +
        "if ($have -ne '2.0') {{ $bad.Add('cw-exe-2022 is at ' + $have) }}\n" +
        "$bad -join '; '\n", Value::Null)?
    if !out.success { return Err("verify failed: " + out.stderr.trim()) }
    let problems = out.stdout.trim()
    if problems != "" { return Err(problems) }
    Ok(true)
}
