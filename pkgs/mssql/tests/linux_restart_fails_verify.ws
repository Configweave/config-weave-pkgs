use value
use fs

// The port is written, and the mark names the start of the service that
// does not use it yet.
fn verify(facts: Value) -> Result[bool, string] {
    if !fs::read("/var/opt/mssql/mssql.conf")?.contains("tcpport = 14331") { return Err("the port was not written") }
    let mark = fs::read("/var/lib/config-weave/mssql/restart/mssql-server")?.trim()
    if mark != "1" { return Err("expected the mark to name start 1 of the service, got '" + mark + "'") }
    Ok(true)
}
