use value
use shell

// openssl trusts a self-signed CA certificate only when it is in the store.
fn verify(facts: Value) -> Result[bool, string] {
    let out = shell::bash("openssl verify /usr/local/share/ca-certificates/cw-stale.crt", Value::Null)?
    if !out.success { return Err("cw-stale.crt is not trusted: " + out.stderr.trim()) }
    Ok(true)
}
