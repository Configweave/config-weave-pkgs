use value
use shell
use fs

fn verify(facts: Value) -> Result[bool, string] {
    // expect = "error" checks only apply. Recheck the staged playbook after
    // both removals have converged, leaving just the new job outstanding.
    let cmd = "/proc/$PPID/exe check \"$(tr '\\0' '\\n' < /proc/$PPID/cmdline | sed -n '3s,/pkgs/.*,,p')\" test --json"
    let out = shell::bash(cmd, Value::Null)?
    if !out.stdout.contains("not_configured") {
        return Err("expected not_configured without cron: " + out.stdout + out.stderr)
    }
    if fs::exists("/etc/cron.d/cw-stale") || fs::exists("/etc/cron.d/new") {
        return Err("unexpected cron.d file after removal or failed creation")
    }
    Ok(true)
}
