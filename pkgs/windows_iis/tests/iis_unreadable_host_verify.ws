use value
use common

// Repairs applicationHost.config and checks that the site still has the
// binding the failing step was to remove.
fn verify(facts: Value) -> Result[bool, string] {
    let old = "$b = $null; try {{ $b = @(Get-WebConfiguration -PSPath 'MACHINE/WEBROOT/APPHOST' -Filter 'system.applicationHost/sites/site[@name=''Default Web Site'']/bindings/binding' | Where-Object {{ [string]$_.protocol -eq 'http' -and [string]$_.bindingInformation -eq '*:80:' }})[0] }} catch {{ 'CAUGHT ' + $_.Exception.GetType().Name }}; if ($null -eq $b) {{ 'ABSENT' }} else {{ 'FOUND ' + $b.bindingInformation }}"
    let log = ""
    for i in 0..4 {
        match common::ps_out(old) {
            Ok(s) => { log = log + " ## OK " + s.replace("\r", "").replace("\n", " / ") }
            Err(e) => { log = log + " ## ERR " + e.replace("\r", "").replace("\n", " / ") }
        }
    }
    if log != "" { return Err("PROBE" + log) }
    let out = common::ps_out(
        "$f = Join-Path $env:windir 'system32\\inetsrv\\config\\applicationHost.config'; $t = [IO.File]::ReadAllText($f); " +
        "[IO.File]::WriteAllText($f, $t.Substring(0, $t.LastIndexOf('weave-broken'))); " +
        "@(Get-WebConfiguration -PSPath 'MACHINE/WEBROOT/APPHOST' -Filter 'system.applicationHost/sites/site/bindings/binding' | " +
        "ForEach-Object {{ [string]$_.bindingInformation }}) -contains '*:80:'"
    )?
    if out != "True" { return Err("the binding on port 80 is gone: " + out) }
    Ok(true)
}
