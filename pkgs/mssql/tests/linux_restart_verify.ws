use value
use fs

// The stand-in systemctl counts restarts: one start, one restart.
fn verify(facts: Value) -> Result[bool, string] {
    let n = fs::read("/tmp/invocation")?.trim()
    if n != "2" { return Err("expected one restart of mssql-server, the count is " + n) }
    Ok(true)
}
