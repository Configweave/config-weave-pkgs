use value
use fs
use shell
use common

fn version_of(binary: string) -> Result[string, string] {
    let out = shell::run("\"" + binary + "\" -NoProfile -NonInteractive -Command $PSVersionTable.PSVersion.ToString()", Value::Null)?
    if !out.success { return Err(binary + " does not run: " + out.stderr.trim()) }
    Ok(out.stdout.trim())
}

fn verify(facts: Value) -> Result[bool, string] {
    let stable = common::latest_release("stable", "")?
    let preview = common::latest_release("preview", "")?
    // Setup asked winget for the newest release it offers as an MSI and
    // wrote it here; the :winget step tracked it through latest_url.
    let offered = common::release_tag(fs::read("C:\\cw-latest\\metadata.json")?, "stable", "reading the served metadata failed: ", "")?
    if common::version_cmp(offered, "7.5.4") <= 0 { return Err("the newest MSI winget offers is " + offered + ", not newer than the 7.5.4 that setup installed") }
    let msi = version_of("C:\\Program Files\\PowerShell\\7\\pwsh.exe")?
    if msi != offered { return Err("the MSI root reports " + msi + ", not " + offered + ", the newest MSI winget offers") }
    // winget upgraded the MSI rather than adding the MSIX: one stable MSI
    // product, and no MSIX package.
    let out = shell::run("powershell -NoProfile -NonInteractive -Command \"@(Get-ItemProperty 'HKLM:\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\*' -ErrorAction SilentlyContinue | Where-Object {{ [string]$_.DisplayName -like 'PowerShell 7*' -and [string]$_.DisplayName -notlike '*preview*' }}).Count; @(Get-AppxPackage -AllUsers -Name Microsoft.PowerShell* -ErrorAction SilentlyContinue).Count\"", Value::Null)?
    let lines = out.stdout.trim().split("\n")
    if lines.len() < 2 || lines[0].trim() != "1" { return Err("expected one PowerShell 7 MSI product, found: " + out.stdout.trim()) }
    if lines[1].trim() != "0" { return Err("winget installed an MSIX package of PowerShell") }
    let stable_zip = version_of("C:\\cw-pwsh-stable\\pwsh.exe")?
    if stable_zip != stable { return Err("the stable zip root reports " + stable_zip + ", not the latest release " + stable) }
    let zip = version_of("C:\\cw-pwsh-preview\\pwsh.exe")?
    if zip != preview { return Err("the preview zip root reports " + zip + ", not the latest preview " + preview) }
    Ok(true)
}
