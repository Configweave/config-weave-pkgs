use value
use shell

// Reads the services back through WMI.
fn verify(facts: Value) -> Result[bool, string] {
    let out = shell::powershell(
        "$ErrorActionPreference = 'Stop'\n" +
        "$bad = New-Object System.Collections.Generic.List[string]\n" +
        "function Service($name) {{ Get-CimInstance Win32_Service | Where-Object {{ $_.Name -eq $name }} }}\n" +
        "$s = Service 'weave22-new'\n" +
        "$have = @($s.PathName, $s.Description, $s.StartName, $s.StartMode, $s.DelayedAutoStart, $s.State) -join '|'\n" +
        "$want = [char]34 + 'C:\\weave svc 2022\\weave-svc.exe' + [char]34 + ' --cw new|created by config-weave|NT AUTHORITY\\LocalService|Auto|True|Running'\n" +
        "if ($have -ne $want) {{ $bad.Add('weave22-new is ' + $have) }}\n" +
        "$s = Service 'weave22-acct'\n" +
        "$have = @($s.StartName, $s.StartMode, $s.State) -join '|'\n" +
        "if ($have -ne '.\\weavesvc22|Manual|Running') {{ $bad.Add('weave22-acct is ' + $have) }}\n" +
        "if (Service 'weave22-gone') {{ $bad.Add('weave22-gone still exists') }}\n" +
        "$bad -join '; '\n", Value::Null)?
    if !out.success { return Err("verify failed: " + out.stderr.trim()) }
    let problems = out.stdout.trim()
    if problems != "" { return Err(problems) }
    Ok(true)
}
