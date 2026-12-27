use value
use common

// Closes the tags of the broken web.config and reads the header back: the
// failing steps must have left it alone, and it was there all the time.
fn verify(facts: Value) -> Result[bool, string] {
    let out = common::ps_out(
        "$f = 'C:\\inetpub\\wwwroot\\broken\\web.config'; $t = [IO.File]::ReadAllText($f); " +
        "[IO.File]::WriteAllText($f, $t + '</customHeaders></httpProtocol></system.webServer></configuration>'); " +
        "(Get-WebConfigurationProperty -PSPath 'IIS:\\Sites\\Default Web Site\\broken' -Filter 'system.webServer/httpProtocol/customHeaders' -Name '.').Collection.name -contains 'X-Weave-Hidden'"
    )?
    if out != "True" { return Err("the header X-Weave-Hidden is gone: " + out) }
    Ok(true)
}
