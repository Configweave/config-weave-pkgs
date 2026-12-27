use value
use shell

// Reads the folders back and prints what is wrong.
fn verify(facts: Value) -> Result[bool, string] {
    let out = shell::powershell(
        "$ErrorActionPreference = 'Stop'\n" +
        "$bad = New-Object System.Collections.Generic.List[string]\n" +
        "$service = New-Object -ComObject Schedule.Service\n" +
        "$service.Connect()\n" +
        "function Names($path) {{ return (@($service.GetFolder($path).GetFolders(0) | ForEach-Object {{ $_.Name }} | Where-Object {{ $path -ne '\\' -or $_ -like 'cw*' }} | Sort-Object) -join ',') }}\n" +
        "$root = ',' + (Names '\\') + ','\n" +
        "foreach ($want in 'cwtree', 'cwfull') {{ if (-not $root.Contains(',' + $want + ',')) {{ $bad.Add($want + ' is missing in ' + $root) }} }}\n" +
        "foreach ($gone in 'cwempty', 'cwghost') {{ if ($root.Contains(',' + $gone + ',')) {{ $bad.Add($gone + ' is there') }} }}\n" +
        "if ((Names '\\cwtree') -cne 'Sub folder') {{ $bad.Add('cwtree holds [' + (Names '\\cwtree') + ']') }}\n" +
        "if (@($service.GetFolder('\\cwfull').GetTasks(1)).Count -ne 1) {{ $bad.Add('cwfull lost its task') }}\n" +
        "$bad -join '; '\n", Value::Null)?
    if !out.success { return Err("verify failed: " + out.stderr.trim()) }
    let problems = out.stdout.trim()
    if problems != "" { return Err(problems) }
    Ok(true)
}
