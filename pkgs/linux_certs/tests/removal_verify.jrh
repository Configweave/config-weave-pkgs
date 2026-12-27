use value
use fs
use shell

// openssl trusts a self-signed CA certificate only when it is in the store.
fn trusted(name: string) -> Result[bool, string] {
    Ok(shell::bash("openssl verify /root/cw-certs/" + name + ".pem", Value::Null)?.success)
}

fn verify(facts: Value) -> Result[bool, string] {
    if trusted("gone")? { return Err("gone.pem is still trusted") }
    if fs::exists("/root/cw-certs/copy.pem") && !trusted("copy")? {
        return Err("copy.pem is not trusted any more, but cw-other.crt has it")
    }
    Ok(true)
}
