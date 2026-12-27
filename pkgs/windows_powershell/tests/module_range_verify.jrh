use value
use shell
use fs
use path

// The installed versions of each module and script the test names, as
// "name=version,version" lines from the machine-wide directories.
fn verify(facts: Value) -> Result[bool, string] {
    let dir = fs::temp_dir()?
    let file = path::join(dir, "versions.ps1")
    fs::write(file, "$ErrorActionPreference = 'Stop'\nforeach ($n in 'CwUp','CwWild','CwIn','CwOnly','CwBeta','CwBetaPin','CwBetaNew') {{ Write-Output ($n + '=' + ((Get-Module -ListAvailable -Name $n | ForEach-Object {{ [string]$_.Version }} | Sort-Object) -join ',')) }}\nforeach ($n in 'CwScriptUp','CwScriptIn','CwScriptBeta') {{ Write-Output ($n + '=' + (Test-PSScriptFileInfo -Path ('/usr/local/share/powershell/Scripts/' + $n + '.ps1')) + ',' + (Get-InstalledPSResource -Name $n -Scope AllUsers).Version.ToString(3)) }}")?
    let out = shell::run("pwsh -NoProfile -NonInteractive -File \"" + file + "\"", Value::Null)
    fs::delete_dir(dir)?
    let result = out?
    if !result.success { return Err("listing the installed versions failed: " + result.stderr.trim()) }
    let have = result.stdout.split("\n").map(|l| l.trim())
    let want = [
        "CwUp=1.0.0,2.1.0",
        "CwWild=2.1.0",
        "CwIn=1.0.0",
        "CwOnly=1.0.0",
        "CwBeta=1.0.0,1.5.0",
        "CwBetaPin=1.5.0",
        "CwBetaNew=1.5.0",
        "CwScriptUp=True,2.1.0",
        "CwScriptIn=True,1.0.0",
        "CwScriptBeta=True,1.5.0"
    ]
    for w in want {
        if !have.contains(w) { return Err("expected " + w + ", found: " + have.join(" ")) }
    }
    Ok(true)
}
