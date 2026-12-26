use value
use common
use fs
use shell

// firewall-cmd talks to the daemon over D-Bus, for --permanent too, so
// firewalld must be running. What an earlier step can still bring comes back
// as text, "" when nothing is missing. 252 is firewall-cmd's NOT_RUNNING.
fn missing() -> Result[string, string] {
    if !fs::exists("/usr/bin/firewall-cmd") && !fs::exists("/bin/firewall-cmd") {
        return Ok("firewall-cmd not found; is firewalld installed?")
    }
    let out = shell::bash("firewall-cmd --state", Value::Null)?
    if out.success { return Ok("") }
    let why = common::cmd_err("firewall-cmd --state", out) + "; start the firewalld service first"
    if out.code == 252 { Ok(why) } else { Err(why) }
}

fn zone_arg(params: Value) -> Result[string, string] {
    let zone = common::param_str(params, "zone", "")
    if zone == "" { return Ok("") }
    common::token("zone", zone)?
    if zone.starts_with("-") { return Err("invalid 'zone' value '" + zone + "'") }
    Ok(" --zone=" + common::q(zone))
}

// The rule kind is whichever single selector param is set: [kind, value].
fn selector(params: Value) -> Result[List[string], string] {
    let kinds = []
    for k in ["service", "port", "source", "rich_rule"] {
        let v = common::param_str(params, k, "")
        if v == "" { continue }
        if k == "rich_rule" { common::one_line(k, v)? } else { common::token(k, v)? }
        if v.starts_with("-") { return Err("invalid '" + k + "' value '" + v + "'") }
        kinds.push([k.replace("_", "-"), v])
    }
    if kinds.len() != 1 {
        return Err("exactly one of 'service', 'port', 'source' or 'rich_rule' must be set")
    }
    Ok(kinds.get(0).unwrap_or([]))
}

// The configurations the rule is managed in: the running firewall always,
// and the saved one too when permanent = true.
fn configs(params: Value) -> List[string] {
    if common::param_bool(params, "permanent", true) { ["", " --permanent"] } else { [""] }
}

fn query_cmd(cfg: string, zone: string, kind: string, val: string) -> string {
    "firewall-cmd" + cfg + zone + " --query-" + kind + "=" + common::q(val)
}

// --query-* exits 0 when the rule is there and 1 when it is not; anything
// else (an unknown zone or service, a malformed rich rule) is an error.
fn answer(cmd: string, out: CmdOutput) -> Result[bool, string] {
    if out.code == 0 { return Ok(true) }
    if out.code == 1 { return Ok(false) }
    Err(common::cmd_err(cmd, out))
}

// INVALID_SERVICE and INVALID_ZONE: an earlier step can still define it.
fn undefined(out: CmdOutput) -> bool { out.code == 101 || out.code == 112 }

fn check(params: Value) -> Result[CheckResult, string] {
    let sel = selector(params)?
    let zone = zone_arg(params)?
    let want = common::want_present(params)?
    let why = missing()?
    if why != "" { return Ok(common::later(why)) }
    for cfg in configs(params) {
        let cmd = query_cmd(cfg, zone, sel.get(0).unwrap_or(""), sel.get(1).unwrap_or(""))
        let out = shell::bash(cmd, Value::Null)?
        if undefined(out) { return Ok(common::later(common::cmd_err(cmd, out))) }
        if answer(cmd, out)? != want { return Ok(CheckResult::NotConfigured) }
    }
    Ok(CheckResult::AlreadyConfigured)
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let sel = selector(params)?
    let zone = zone_arg(params)?
    let want = common::want_present(params)?
    let why = missing()?
    if why != "" { return Err(why) }
    let kind = sel.get(0).unwrap_or("")
    let val = sel.get(1).unwrap_or("")
    let verb = if want { " --add-" } else { " --remove-" }
    for cfg in configs(params) {
        let cmd = query_cmd(cfg, zone, kind, val)
        if answer(cmd, shell::bash(cmd, Value::Null)?)? == want { continue }
        let out = common::run("firewall-cmd" + cfg + verb + kind, "firewall-cmd" + cfg + zone + verb + kind + "=" + common::q(val))?
    }
    Ok(ApplyResult::Success)
}
