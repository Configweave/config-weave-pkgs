use value
use fs
use path
use shell
use common

// sudo's includedir skips any file whose name contains '.' or ends in '~',
// so a dotted user (john.doe) gets a drop-in named with '^' (john^doe). No
// account name contains '^', so no two users share a file. '^' sorts directly
// before '_', which earlier versions used: the file keeps its place in the
// order in which sudo reads the drop-ins, where the last match wins.
fn dropin_path(user: string) -> string {
    "/etc/sudoers.d/" + user.replace(".", "^")
}

// Where earlier versions put the rule: john.doe and john_doe shared john_doe.
fn old_path(user: string) -> string {
    "/etc/sudoers.d/" + user.replace(".", "_")
}

// A name sudo ignores (it contains '.'), so a half-written or invalid rule
// is never live.
fn temp_path(p: string) -> string { path::parent(p) + "/." + path::filename(p) + ".cw-tmp" }

fn rule_line(user: string, passwordless: bool, commands: string) -> string {
    let np = if passwordless { "NOPASSWD: " } else { "" }
    user + " ALL=(ALL:ALL) " + np + commands + "\n"
}

// `user` is a single sudoers token: an account name, or %group. Anything
// else (whitespace, '=', ',', '#', a line break) would change the rule.
fn valid_user(user: string) -> Result[unit, string] {
    if user == "" { return Err("missing 'user' parameter") }
    let name = if user.starts_with("%") { user.slice(1, user.len()) } else { user }
    common::valid_account("user", name)
}

fn valid_commands(commands: string) -> Result[unit, string] {
    common::one_line("commands", commands)?
    if commands.trim() == "" { return Err("'commands' must not be empty") }
    if commands.trim().ends_with("\\") { return Err("'commands' must not end in '\\' (a sudoers line continuation)") }
    Ok(())
}

fn desired(params: Value) -> Result[string, string] {
    let user = common::param_str(params, "user", "")
    let commands = common::param_str(params, "commands", "ALL")
    valid_commands(commands)?
    Ok(rule_line(user, common::param_bool(params, "passwordless", false), commands))
}

// The first word of each rule in the drop-in `p`, without comments. Content
// that is not UTF-8 is no rule that this resource wrote.
fn rule_heads(p: string) -> List[string] {
    let heads: List[string] = []
    if !fs::is_file(p) { return heads }
    for line in fs::read(p).unwrap_or("").split("\n") {
        let l = line.replace("\t", " ").trim()
        if l == "" || l.starts_with("#") { continue }
        heads.push(l.split(" ").get(0).unwrap_or(""))
    }
    heads
}

// The users with a rule in the drop-in `p` whose rules earlier versions kept
// in that same file.
fn rule_users(p: string) -> List[string] {
    let users: List[string] = []
    for head in rule_heads(p) {
        for u in head.split(",") {
            if old_path(u) == p && !users.contains(u) { users.push(u) }
        }
    }
    users
}

fn mixed_err(p: string, user: string) -> string {
    p + " holds a rule for " + user + " together with other rules: move each user's rules to a file of their own by hand"
}

// Whether a dotted user's rule is still in the file of an earlier version.
// That file can also belong to the user whose name has the '_'.
fn has_old_rule(user: string) -> Result[bool, string] {
    let p = old_path(user)
    if p == dropin_path(user) { return Ok(false) }
    let users = rule_users(p)
    if !users.contains(user) { return Ok(false) }
    if users.len() > 1 || rule_heads(p).get(0).unwrap_or("") != user { return Err(mixed_err(p, user)) }
    Ok(true)
}

// The dotted user whose rule an earlier version wrote into this user's
// drop-in, "" when there is none.
fn old_tenant(user: string) -> Result[string, string] {
    if user.contains(".") { return Ok("") }
    let p = dropin_path(user)
    let others = rule_users(p).filter(|u| u != user)
    if others.len() == 0 { return Ok("") }
    if others.len() > 1 || rule_users(p).contains(user) { return Err(mixed_err(p, others[0])) }
    Ok(others[0])
}

// sudo refuses (or ignores) a drop-in that is writable by anyone but root,
// so the mode and owner are part of the state.
fn attrs_ok(p: string) -> Result[bool, string] {
    let md = fs::metadata(p)?
    let mode = md.get("mode").unwrap_or(Value::Null).as_int().unwrap_or(-1)
    let uid = md.get("uid").unwrap_or(Value::Null).as_int().unwrap_or(-1)
    let gid = md.get("gid").unwrap_or(Value::Null).as_int().unwrap_or(-1)
    Ok(mode == 288 && uid == 0 && gid == 0)
}

fn check(params: Value) -> Result[CheckResult, string] {
    let user = common::param_str(params, "user", "")
    valid_user(user)?
    let p = dropin_path(user)
    let tenant = old_tenant(user)?
    let old = has_old_rule(user)?
    if !common::want_present(params)? {
        if old || (tenant == "" && fs::exists(p)) { return Ok(CheckResult::NotConfigured) }
        return Ok(CheckResult::AlreadyConfigured)
    }
    let want = desired(params)?
    if old || tenant != "" { return Ok(CheckResult::NotConfigured) }
    if !fs::is_file(p) { return Ok(CheckResult::NotConfigured) }
    // unreadable (non-UTF-8) content is drift, not an error
    if fs::read(p).unwrap_or("") != want { return Ok(CheckResult::NotConfigured) }
    if attrs_ok(p)? { Ok(CheckResult::AlreadyConfigured) } else { Ok(CheckResult::NotConfigured) }
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let user = common::param_str(params, "user", "")
    valid_user(user)?
    let p = dropin_path(user)
    let tenant = old_tenant(user)?
    let old = has_old_rule(user)?
    if !common::want_present(params)? {
        if tenant == "" && fs::exists(p) { fs::delete(p)? }
        if old { fs::delete(old_path(user))? }
        return Ok(ApplyResult::Success)
    }
    let want = desired(params)?
    fs::mkdir(path::parent(p))?
    // Build the rule under a name sudo ignores, secure and validate it
    // there, and only then rename it over the live drop-in: an invalid rule
    // never goes live, and a valid old rule stays in place on failure.
    let tmp = temp_path(p)
    fs::write(tmp, want)?
    let secured = match fs::chown(tmp, Value::Int(0), Value::Int(0)) {
        Ok(_) => fs::chmod(tmp, Value::String("0440")),
        Err(e) => Err(e)
    }
    if let Err(e) = secured {
        fs::delete(tmp).unwrap_or(())
        return Err(e)
    }
    if common::param_bool(params, "validate", true) && (fs::exists("/usr/sbin/visudo") || fs::exists("/usr/bin/visudo")) {
        let chk = shell::bash("visudo -cf " + common::q(tmp), Value::Null)?
        if !chk.success {
            fs::delete(tmp).unwrap_or(())
            return Err(common::cmd_err("visudo rejected the rule for " + user, chk))
        }
    }
    // The rule of the other user moves to that user's own file. When that
    // file exists already, it is the newer one.
    if tenant != "" && !fs::lexists(dropin_path(tenant)) {
        if let Err(e) = fs::move(p, dropin_path(tenant)) {
            fs::delete(tmp).unwrap_or(())
            return Err(e)
        }
    }
    if let Err(e) = fs::move(tmp, p) {
        fs::delete(tmp).unwrap_or(())
        return Err(e)
    }
    if old { fs::delete(old_path(user))? }
    Ok(ApplyResult::Success)
}
