use value
use fs
use shell

// The message of each failed step, from one more run of the staged playbook:
// `expect = "error"` accepts any error. Bash is a child of `config-weave
// __verify <playbook>/pkgs/...`, which gives both the binary and the playbook.
fn rerun() -> Result[string, string] {
    let cmd = "/proc/$PPID/exe apply \"$(tr '\\0' '\\n' < /proc/$PPID/cmdline | sed -n '3s,/pkgs/.*,,p')\" --json --continue-on-error"
    let out = shell::bash(cmd, Value::Null)?
    Ok(out.stdout + out.stderr)
}

fn is_link(p: string) -> bool { fs::read_link(p).is_ok() }

// Every failed expectation, so one run shows them all.
fn problems() -> Result[List[string], string] {
    let errs = []
    let d = "/etc/systemd/system/"
    let v = "/usr/lib/systemd/system/"
    let out = rerun()?
    for name in ["cw-masked.timer", "cw-relmask.timer", "cw-part.service.d/x.conf"] {
        if !out.contains(d + name + " is masked") { errs.push("no masked error for " + name + ": " + out) }
        if !is_link(d + name) { errs.push(name + " is no longer masked") }
    }
    for name in ["cw-alias.timer", "cw-dangling.timer"] {
        if is_link(d + name) { errs.push(name + " is still a link") }
        if fs::read(d + name)? != "[Unit]\nDescription=ours\n" { errs.push(name + " content") }
    }
    if fs::read(v + "cw-vendor.timer")? != "vendor\n" { errs.push("the vendor unit behind the link was overwritten") }
    if fs::exists(v + "cw-nowhere.timer") { errs.push("the missing target of a link was created") }
    if !is_link(d + "cw-same.timer") { errs.push("a link with the wanted content was replaced") }
    let left = shell::bash("find /etc/systemd/system -name '*.cw-tmp'", Value::Null)?.stdout.trim()
    if left != "" { errs.push("temp file left behind: " + left) }
    Ok(errs)
}

fn verify(facts: Value) -> Result[bool, string] {
    let errs = problems()?
    if !errs.is_empty() { return Err(errs.join("; ")) }
    Ok(true)
}
