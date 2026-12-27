use value
use shell

// Content, the explicit rules by SID, and the link target.
fn verify(facts: Value) -> Result[bool, string] {
    let out = shell::powershell(
        "$ErrorActionPreference = 'Stop'\n" +
        "$bad = New-Object System.Collections.Generic.List[string]\n" +
        "if (-not (Test-Path -LiteralPath C:\\weave-files-2022\\new -PathType Container)) {{ $bad.Add('the directory is missing') }}\n" +
        "$text = [IO.File]::ReadAllText('C:\\weave-files-2022\\drift.txt')\n" +
        "if ($text -cne ('new content' + [char]10)) {{ $bad.Add('drift.txt holds ' + $text) }}\n" +
        "$text = [IO.File]::ReadAllText('C:\\weave-files-2022\\rendered.txt')\n" +
        "if ($text -cne ('host=weave' + [char]13 + [char]10)) {{ $bad.Add('rendered.txt holds ' + $text) }}\n" +
        "$acl = (Get-Item -LiteralPath C:\\weave-files-2022\\exact).GetAccessControl('Access')\n" +
        "$rules = @($acl.GetAccessRules($true, $false, [Security.Principal.SecurityIdentifier]) | ForEach-Object {{ $_.IdentityReference.Value + '/' + $_.AccessControlType + '/' + $_.FileSystemRights }} | Sort-Object) -join ','\n" +
        "if ($rules -cne 'S-1-5-18/Allow/FullControl,S-1-5-32-544/Allow/FullControl') {{ $bad.Add('exact holds ' + $rules) }}\n" +
        "$link = Get-Item -LiteralPath C:\\weave-files-2022\\link -Force\n" +
        "if ([string]$link.LinkType -ne 'SymbolicLink' -or [string]@($link.Target)[0] -ne 'C:\\weave-files-2022\\exact') {{ $bad.Add('link is ' + $link.LinkType + ' to ' + $link.Target) }}\n" +
        "$bad -join '; '\n", Value::Null)?
    if !out.success { return Err("verify failed: " + out.stderr.trim()) }
    let problems = out.stdout.trim()
    if problems != "" { return Err(problems) }
    Ok(true)
}
