use value
use common

// Repairs applicationHost.config and checks that the site still has the
// binding the failing step was to remove.
fn verify(facts: Value) -> Result[bool, string] {
    let out = common::ps_out(
        "$f = Join-Path $env:windir 'system32\\inetsrv\\config\\applicationHost.config'; $t = [IO.File]::ReadAllText($f); " +
        "[IO.File]::WriteAllText($f, $t.Substring(0, $t.LastIndexOf('weave-broken'))); " +
        "@(Get-WebConfiguration -PSPath 'MACHINE/WEBROOT/APPHOST' -Filter 'system.applicationHost/sites/site/bindings/binding' | " +
        "ForEach-Object {{ [string]$_.bindingInformation }}) -contains '*:80:'"
    )?
    if out != "True" { return Err("the binding on port 80 is gone: " + out) }
    Ok(true)
}
