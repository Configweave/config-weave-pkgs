use value
use fs
use shell

// The message of each failed step, from one more run of the staged playbook:
// `expect = "error"` accepts any error. Bash is a child of `config-weave
// __verify <playbook>/pkgs/...`, which gives both the binary and the playbook.
fn rerun() -> Result[string, string] {
    let cmd = "/proc/$PPID/exe apply \"$(tr '\\0' '\\n' < /proc/$PPID/cmdline | sed -n '3s,/pkgs/.*,,p')\" test --json --continue-on-error"
    let out = shell::bash(cmd, Value::Null)?
    Ok(out.stdout + out.stderr)
}

fn show(prop: string, name: string) -> Result[string, string] {
    Ok(shell::bash("systemctl show -p " + prop + " --value " + name + ".service", Value::Null)?.stdout.trim())
}

// Every failed expectation, so one run shows them all.
fn problems() -> Result[List[string], string] {
    let errs = []
    let d = "/etc/systemd/system/"
    for name in ["cw-loop", "cw-loopgone", "cw-starting", "cw-startgone", "cw-stopping"] {
        let state = show("ActiveState", name)?
        if state != "inactive" && state != "failed" { errs.push(name + " is " + state) }
    }
    for name in ["cw-loopgone", "cw-startgone"] {
        if fs::lexists(d + name + ".service") { errs.push(name + ".service still present") }
    }
    let pid = fs::read("/run/cw-startgone.seeded")?.trim()
    if shell::bash("kill -0 " + pid, Value::Null)?.success { errs.push("cw-startgone's process (pid " + pid + ") is still running") }

    let out = rerun()?
    if !out.contains(d + "cw-masked.service is masked") { errs.push("no masked error for cw-masked: " + out) }
    if fs::read_link(d + "cw-masked.service").unwrap_or("") != "/dev/null" { errs.push("cw-masked is no longer masked") }

    if fs::read_link(d + "cw-alias.service").is_ok() { errs.push("cw-alias.service is still a link") }
    if fs::read("/usr/lib/systemd/system/cw-real.service")? != fs::read("/run/cw-real.seeded")? { errs.push("the vendor unit behind cw-alias was overwritten") }
    if show("ActiveState", "cw-real")? != "active" { errs.push("cw-real is not running") }
    let cmdline = shell::bash("tr '\\0' ' ' < /proc/" + show("MainPID", "cw-alias")? + "/cmdline", Value::Null)?.stdout
    if !cmdline.contains("7200") { errs.push("cw-alias does not run its own unit: " + cmdline) }
    Ok(errs)
}

fn verify(facts: Value) -> Result[bool, string] {
    let errs = problems()?
    if !errs.is_empty() { return Err(errs.join("; ")) }
    Ok(true)
}
