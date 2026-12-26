use value
use fs
use shell

// The message of each failed step, from one more run of the staged playbook:
// `expect = "error"` accepts any error. Bash is a child of `config-weave
// __verify <playbook>/pkgs/...`, which gives both the binary and the playbook.
fn rerun() -> Result[string, string] {
    let cmd = "script=$(tr '\\0' '\\n' < /proc/$PPID/cmdline | sed -n 3p) && /proc/$PPID/exe apply \"${script%%/pkgs/*}\" --json --continue-on-error"
    Ok(shell::bash(cmd, Value::Null)?.stdout)
}

fn show(prop: string, name: string) -> Result[string, string] {
    Ok(shell::bash("systemctl show -p " + prop + " --value " + name + ".service", Value::Null)?.stdout.trim())
}

// Every failed expectation, so one run shows them all.
fn problems() -> Result[List[string], string] {
    let errs = []
    let d = "/etc/systemd/system/"
    for name in ["cw-loop", "cw-loopgone", "cw-starting", "cw-stopping"] {
        let state = show("ActiveState", name)?
        if state != "inactive" && state != "failed" { errs.push(name + " is " + state) }
    }
    if fs::lexists(d + "cw-loopgone.service") { errs.push("cw-loopgone.service still present") }

    if !rerun()?.contains(d + "cw-masked.service is masked") { errs.push("no masked error for cw-masked") }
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
