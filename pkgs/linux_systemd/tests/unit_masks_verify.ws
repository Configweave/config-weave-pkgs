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

fn sh(cmd: string) -> Result[string, string] {
    Ok(shell::bash(cmd, Value::Null)?.stdout.trim())
}

fn active(unit: string) -> Result[string, string] { sh("systemctl show -p ActiveState --value " + unit) }
fn enabled(unit: string) -> Result[string, string] { sh("systemctl is-enabled " + unit) }
fn links(unit: string) -> Result[string, string] { sh("find /etc/systemd/system/*.wants -name " + unit) }

// Every failed expectation, so one run shows them all.
fn problems() -> Result[List[string], string] {
    let errs = []
    let d = "/etc/systemd/system/"
    for unit in ["cw-off.service", "cw-only.service", "cw-runtime.timer", "cw-nofile.timer"] {
        if fs::read_link(d + unit).unwrap_or("") != "/dev/null" { errs.push(unit + " is not masked in /etc") }
        if enabled(unit)? != "masked" { errs.push(unit + " is " + enabled(unit)?) }
    }
    if active("cw-off.service")? != "inactive" { errs.push("cw-off.service is " + active("cw-off.service")?) }
    if links("cw-off.service")? != "" { errs.push("cw-off.service left " + links("cw-off.service")?) }
    if shell::bash("systemctl start cw-off.service", Value::Null)?.success { errs.push("cw-off.service can be started") }
    // Only the mask was asked for.
    if active("cw-only.service")? != "active" { errs.push("masking stopped cw-only.service") }
    if links("cw-only.service")? == "" { errs.push("masking disabled cw-only.service") }

    for unit in ["cw-back.timer", "cw-backrun.timer", "cw-pkgmask.timer"] {
        if active(unit)? != "active" { errs.push(unit + " is " + active(unit)?) }
        if enabled(unit)? != "enabled" { errs.push(unit + " is " + enabled(unit)?) }
    }
    if enabled("cw-bare.timer")? != "disabled" { errs.push("cw-bare.timer is " + enabled("cw-bare.timer")?) }
    if fs::lexists(d + "cw-gone.timer") { errs.push("the mask of cw-gone.timer is still there") }
    if enabled("cw-gone.timer")? != "disabled" { errs.push("cw-gone.timer is " + enabled("cw-gone.timer")?) }

    let out = rerun()?
    for text in ["cw-local.timer cannot be masked", "cw-pkgonly.timer is still masked", "cw-keep.timer is masked", "cannot be combined with state = :running", "must end in a unit type"] {
        if !out.contains(text) { errs.push("no error with '" + text + "'") }
    }
    if active("cw-local.timer")? != "active" { errs.push("the failed mask stopped cw-local.timer") }
    if fs::read_link(d + "cw-keep.timer").unwrap_or("") != "/dev/null" { errs.push("cw-keep.timer is no longer masked") }
    Ok(errs)
}

fn verify(facts: Value) -> Result[bool, string] {
    let errs = problems()?
    if !errs.is_empty() { return Err(errs.join("; ")) }
    Ok(true)
}
