use value
use shell

// The settings, and the access lists by SID.
fn verify(facts: Value) -> Result[bool, string] {
    let out = shell::powershell(
        "$ErrorActionPreference = 'Stop'\n" +
        "$bad = New-Object System.Collections.Generic.List[string]\n" +
        "function Access($name) {{ (@(Get-SmbShareAccess -Name $name | ForEach-Object {{ ([Security.Principal.NTAccount]$_.AccountName).Translate([Security.Principal.SecurityIdentifier]).Value + '/' + $_.AccessControlType + '/' + $_.AccessRight }}) | Sort-Object) -join ',' }}\n" +
        "$d = Get-SmbShare -Name weave22-data\n" +
        "$have = @($d.Path, $d.Description, $d.EncryptData, $d.CachingMode, $d.FolderEnumerationMode, $d.ConcurrentUserLimit) -join '|'\n" +
        "if ($have -ne 'C:\\weave-share-2022-new|config-weave test share|True|None|AccessBased|5') {{ $bad.Add('weave22-data is ' + $have) }}\n" +
        "$have = Access 'weave22-data'\n" +
        "if ($have -ne 'S-1-1-0/Allow/Read,S-1-5-32-544/Allow/Full,S-1-5-32-545/Allow/Change') {{ $bad.Add('weave22-data grants ' + $have) }}\n" +
        "$have = [string](Get-SmbShare -Name weave22-drift).Description + '|' + (Access 'weave22-drift')\n" +
        "if ($have -ne 'new description|S-1-5-11/Allow/Read,S-1-5-32-544/Allow/Full') {{ $bad.Add('weave22-drift is ' + $have) }}\n" +
        "if (Get-SmbShare -Name weave22-gone -ErrorAction SilentlyContinue) {{ $bad.Add('weave22-gone still exists') }}\n" +
        "$bad -join '; '\n", Value::Null)?
    if !out.success { return Err("verify failed: " + out.stderr.trim()) }
    let problems = out.stdout.trim()
    if problems != "" { return Err(problems) }
    Ok(true)
}
