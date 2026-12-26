use value
use shell
use common

// dnf4 and yum print one lock per line as a NEVRA pattern: dnf4 as
// name-epoch:version-release.arch ("hello-0:2.10-14.fc38.*"), yum as
// epoch:name-version-release.arch ("0:hello-2.10-1.el7.*"). A leading '!'
// marks an exclude, which is not a hold. Returns "" for anything else,
// such as dnf's "Last metadata expiration check" line.
fn nevra_name(line: string, bin: string) -> string {
    let l = line.trim()
    if l == "" || l.starts_with("!") || l.starts_with("#") || l.contains(" ") { return "" }
    if bin == "yum" {
        // drop the epoch, then the version and release
        let rest = if let Some(i) = l.find(":") { l.slice(i + 1, l.len()) } else { l }
        let parts = rest.split("-")
        if parts.len() < 3 { return "" }
        return parts.slice(0, parts.len() - 2).join("-")
    }
    // dnf4: the name is everything before the '-' that precedes the epoch
    if let Some(i) = l.find(":") {
        let head = l.slice(0, i)
        let parts = head.split("-")
        if parts.len() < 2 { return "" }
        return parts.slice(0, parts.len() - 1).join("-")
    }
    ""
}

// Without the plugin dnf and yum know no versionlock command. dnf5 has it built in.
fn no_plugin(out: CmdOutput) -> bool { !out.success && (out.stdout + out.stderr).contains("No such command") }

fn is_held(name: string, bin: string, out: CmdOutput) -> Result[bool, string] {
    if !out.success { return Err(list_err(bin, out)) }
    for l in out.stdout.split("\n") {
        // dnf5 prints a block per lock, headed "Package name: <name>"
        if bin == "dnf5" {
            if l.trim() == "Package name: " + name { return Ok(true) }
        } else if nevra_name(l, bin) == name {
            return Ok(true)
        }
    }
    Ok(false)
}

fn list_err(bin: string, out: CmdOutput) -> string {
    common::cmd_err(bin + " versionlock list (is the versionlock plugin installed? python3-dnf-plugin-versionlock, dnf5-plugins or yum-plugin-versionlock)", out)
}

fn check(params: Value) -> Result[CheckResult, string] {
    let name = common::param_str(params, "name", "")
    common::operand("name", name)?
    let present = common::want_present(params)?
    let front_end = common::lock_bin()
    if let Err(why) = front_end { return Ok(common::later(why)) }
    let bin = front_end?
    let out = shell::bash("LC_ALL=C " + bin + " versionlock list", Value::Null)?
    if no_plugin(out) { return Ok(common::later(list_err(bin, out))) }
    if is_held(name, bin, out)? == present { Ok(CheckResult::AlreadyConfigured) } else { Ok(CheckResult::NotConfigured) }
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let name = common::param_str(params, "name", "")
    common::operand("name", name)?
    let bin = common::lock_bin()?
    let verb = if common::want_present(params)? { "add" } else { "delete" }
    common::run(bin + " versionlock " + verb + " " + name, bin + " versionlock " + verb + " " + common::q(name))?
    Ok(ApplyResult::Success)
}
