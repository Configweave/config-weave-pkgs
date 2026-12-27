use value
use fs

fn verify(facts: Value) -> Result[bool, string] {
    for link in ["/opt/cw-bin/pwsh", "/usr/local/bin/cw-stale"] {
        if !fs::lexists(link) { return Err("missing link " + link) }
        if fs::read_link(link)? != "/opt/cw-pwsh/pwsh" { return Err("wrong target for " + link) }
    }
    Ok(true)
}
