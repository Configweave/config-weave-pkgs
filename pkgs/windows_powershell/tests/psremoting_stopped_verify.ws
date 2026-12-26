use value
use common

// The steps must have left WinRM stopped and disabled. With the service
// started again, Windows PowerShell lists the endpoints of every edition.
fn verify(facts: Value) -> Result[bool, string] {
    let script = "$svc = Get-Service WinRM\n[string]$svc.Status + '/' + $svc.StartType\nSet-Service WinRM -StartupType Automatic\nStart-Service WinRM\nforeach ($c in Get-PSSessionConfiguration) {{ ($c.Name + '=' + $c.Enabled).ToLower() }}"
    let out = common::run_ps("windows_powershell", script)?
    if !out.success { return Err(common::failure("listing the endpoints", out)) }
    let got = common::lines_of(out.stdout)
    for want in ["Stopped/Disabled", "microsoft.powershell=false", "microsoft.powershell32=true", "powershell.7=false", "powershell.7.5.4=false"] {
        if !got.contains(want) { return Err("expected " + want + ", got " + got.join(", ")) }
    }
    Ok(true)
}
