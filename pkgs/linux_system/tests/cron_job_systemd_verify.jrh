use value
use fs

fn verify(facts: Value) -> Result[bool, string] {
    if fs::read("/etc/cron.d/cw-systemd")? != "# config-weave: cw-systemd\n5 * * * * nobody /bin/true\n" {
        return Err("unexpected systemd-cron job")
    }
    Ok(true)
}
