use value
use common

// The failing step must have left the header in applicationHost.config, and
// no step may have created a directory. The header is read once the
// directory is back.
fn verify(facts: Value) -> Result[bool, string] {
    let out = common::ps_out(
        "if ((Test-Path C:\\weave-gone) -or (Test-Path C:\\weave-gonevd)) {{ 'a directory is there' }} else {{ " +
        "[void](mkdir C:\\weave-gone); " +
        "$n = @((Get-WebConfigurationProperty -PSPath 'MACHINE/WEBROOT/APPHOST' -Location 'weave-gone' -Filter 'system.webServer/httpProtocol/customHeaders' -Name '.').Collection | ForEach-Object {{ $_.name }}); " +
        "[string]($n -contains 'X-Weave-Kept') }}"
    )?
    if out != "True" { return Err("the header X-Weave-Kept is not where it was: " + out) }
    Ok(true)
}
