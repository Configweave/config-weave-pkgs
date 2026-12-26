use value
use fs

fn verify(facts: Value) -> Result[bool, string] {
    if fs::exists("/var/lib/config-weave/apt-cache-updated") { return Err("a failed refresh was recorded as fresh") }
    Ok(true)
}
