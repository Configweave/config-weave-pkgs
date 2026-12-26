use value
use fs

fn verify(facts: Value) -> Result[bool, string] {
    let hosts = fs::read("/tmp/cw-port-hosts")?
    if hosts != "[alias.example]:2222,[cw-port.example]:2222 ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINewPortKey\n" {
        return Err("expected only the rotated key on port 2222")
    }
    Ok(true)
}
