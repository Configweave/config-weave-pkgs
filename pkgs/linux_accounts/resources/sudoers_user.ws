use value
use fs
use path
use regex
use encoding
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

// sudo reads "#include", "#includedir" and "#<uid>" as content, and any other
// '#' as the start of a comment.
fn is_comment(l: string) -> bool {
    l.starts_with("#") && !regex::is_match("^#(-?[0-9]|include(dir)?[ \t])", l)
}

// The drop-in `p` with each byte outside ASCII as '?', so a comment in Latin-1
// hides no rule. Names and syntax that matter here are ASCII. A NUL byte means
// that the file is no text (UTF-16, for example).
fn text(p: string) -> Result[string, string] {
    let bytes = match fs::read_bytes(p) {
        Ok(b) => b,
        Err(e) => { return Err("cannot read " + p + ": " + e + ". Nothing is changed") }
    }
    if bytes.contains(0) { return Err(p + " is not a text file. Nothing is changed: correct or remove it by hand") }
    encoding::from_utf8(bytes.map(|b| if b < 128 { b } else { 63 }))
}

// Everything in the drop-in `p` except comments and empty lines, one entry for
// each line. A rule that '\' continues on the next line is one entry. After a
// '#' or a double '\' the lines stay apart: then a file counts as holding more,
// never less.
fn entries(p: string) -> Result[List[string], string] {
    let found: List[string] = []
    if !fs::is_file(p) { return Ok(found) }
    let open = ""
    for line in text(p)?.split("\n") {
        let l = (open + line).replace("\t", " ")
        if open == "" && (l.trim() == "" || is_comment(l.trim())) { continue }
        if l.ends_with("\\") && !l.ends_with("\\\\") && !l.contains("#") {
            open = l.slice(0, l.len() - 1) + " "
            continue
        }
        found.push(l.trim())
        open = ""
    }
    if open != "" { found.push(open.trim()) }
    Ok(found)
}

// The user list at the start of an entry: names with commas between them, with
// or without spaces around each comma. A name can be quoted or hold a '\'
// escape, both are taken off. A '!' in front of a name stays.
fn users_of(entry: string) -> List[string] {
    let name = "[! ]*(\\\\.|\"[^\"]*\"|[^ ,\"\\\\])+"
    let list = regex::find("^" + name + "( *, *" + name + ")*", entry).unwrap_or("")
    regex::find_all(name, list).map(|u| u.replace("\"", "").replace("\\", "").trim())
}

// Whether the drop-in `p` holds one rule, for `user` alone, and nothing else
// but comments and empty lines. Only such a file may be deleted or replaced.
fn only_rule_of(p: string, user: string) -> Result[bool, string] {
    let found = entries(p)?
    if found.len() != 1 { return Ok(false) }
    let users = users_of(found[0])
    Ok(users.len() == 1 && users[0] == user)
}

// The users with a rule in the drop-in `p` whose rules earlier versions kept
// in that same file.
fn rule_users(p: string) -> Result[List[string], string] {
    let users: List[string] = []
    for e in entries(p)? {
        for listed in users_of(e) {
            let u = listed.replace("!", "").trim()
            if old_path(u) == p && !users.contains(u) { users.push(u) }
        }
    }
    Ok(users)
}

fn mixed_err(p: string, user: string) -> string {
    p + " holds more than one rule for " + user + " alone. Nothing is changed: move everything else to another file by hand"
}

// Whether a dotted user's rule is still in the file of an earlier version.
// That file can also belong to the user whose name has the '_'.
fn has_old_rule(user: string) -> Result[bool, string] {
    let p = old_path(user)
    if p == dropin_path(user) { return Ok(false) }
    if !rule_users(p)?.contains(user) { return Ok(false) }
    if !only_rule_of(p, user)? { return Err(mixed_err(p, user)) }
    Ok(true)
}

// The dotted user whose rule an earlier version wrote into this user's
// drop-in, "" when there is none. A :present step replaces that file, so then
// it must hold nothing else; an :absent step leaves it alone.
fn old_tenant(user: string, present: bool) -> Result[string, string] {
    let p = dropin_path(user)
    let users = rule_users(p)?
    if user.contains(".") { return Ok("") }
    let others = users.filter(|u| u != user)
    if others.len() == 0 { return Ok("") }
    if others.len() > 1 || users.contains(user) || (present && !only_rule_of(p, others[0])?) { return Err(mixed_err(p, others[0])) }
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
    let present = common::want_present(params)?
    let tenant = old_tenant(user, present)?
    let old = has_old_rule(user)?
    if !present {
        if old || (tenant == "" && fs::exists(p)) { return Ok(CheckResult::NotConfigured) }
        return Ok(CheckResult::AlreadyConfigured)
    }
    let want = desired(params)?
    if old || tenant != "" { return Ok(CheckResult::NotConfigured) }
    if !fs::is_file(p) { return Ok(CheckResult::NotConfigured) }
    // content that is not UTF-8 is not the wanted rule
    if fs::read(p).unwrap_or("") != want { return Ok(CheckResult::NotConfigured) }
    if attrs_ok(p)? { Ok(CheckResult::AlreadyConfigured) } else { Ok(CheckResult::NotConfigured) }
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let user = common::param_str(params, "user", "")
    valid_user(user)?
    let p = dropin_path(user)
    let present = common::want_present(params)?
    let tenant = old_tenant(user, present)?
    let old = has_old_rule(user)?
    if !present {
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
