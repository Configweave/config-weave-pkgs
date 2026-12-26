use value
use common

// sslFlags in the configuration and DefaultFlags in HTTP.sys for each
// binding. HTTP.sys numbers its flags differently: 2 negotiate client
// certificate, 16 HTTP/2, 32 QUIC, 64 TLS 1.3, 128 OCSP stapling, 1024
// legacy TLS.
fn verify(facts: Value) -> Result[bool, string] {
    let out = common::ps_out(
        "$r = @(); foreach ($b in CwHttps) {{ $p = ([string]$b.bindingInformation).Split(':'); " +
        "$ep = if (([int]$b.GetAttributeValue('sslFlags') -band 1) -ne 0) {{ 'hostnameport=' + $p[2] + ':' + $p[1] }} else {{ 'ipport=0.0.0.0:' + $p[1] }}; " +
        "$h = 'none'; if (((netsh http show sslcert $ep json=enable) -join '') -match '\"DefaultFlags\":\\s*(\\d+)') {{ $h = $Matches[1] }}; " +
        "$r += ($p[1] + '=' + [int]$b.GetAttributeValue('sslFlags') + '/' + $h) }}; ($r | Sort-Object) -join ' '"
    )?
    let want = "8441=96/1088 8442=97/1088 8443=124/1264 8444=96/1088 8445=64/1024 8446=193/1026"
    if out != want { return Err("the flags are " + out + ", expected " + want) }
    Ok(true)
}
