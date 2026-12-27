use value
use fs
use path
use data
use shell
use regex
use common

fn validate(params: Value, present: bool) -> Result[unit, string] {
    common::file_name("alias", common::param_str(params, "alias", ""))?
    if !present { return Ok(()) }
    let url = common::param_str(params, "url", "")
    if url == "" { return Err("missing 'url' parameter") }
    common::operand("url", url)?
    let name = common::param_str(params, "name", "")
    if name.contains("\n") || name.contains("\r") { return Err("'name' must not contain line breaks") }
    validate_login(params, url)
}

// The `user` or `user:password` part of a URL, "" when it has none.
fn userinfo(url: string) -> string {
    if let Some(m) = regex::captures("^[^:/?#]+://([^/?#]*)@", url) { return m[1] }
    ""
}

// The errors name the parameter only, never its value.
fn validate_login(params: Value, url: string) -> Result[unit, string] {
    if userinfo(url).contains(":") { return Err("'url' must not contain a password: set 'username' and 'password' instead") }
    let username = common::param_str(params, "username", "")
    let password = common::param_str(params, "password", "")
    if username == "" && password == "" { return Ok(()) }
    if username == "" || password == "" { return Err("set both 'username' and 'password', or neither") }
    for p in [["username", username], ["password", password]] {
        if p[1].contains("\n") || p[1].contains("\r") { return Err("'" + p[0] + "' must not contain line breaks") }
        // zypper trims the values it reads from a credentials file
        if p[1] != p[1].trim() { return Err("'" + p[0] + "' must not start or end with whitespace") }
    }
    if !["http://", "https://", "ftp://"].any(|s| url.starts_with(s)) { return Err("'username' and 'password' need an http://, https:// or ftp:// 'url'") }
    if userinfo(url) != "" { return Err("'url' must not contain a user name when 'username' is set") }
    if url.contains("#") { return Err("'url' must not contain a fragment when 'username' is set") }
    if regex::is_match("[?&]credentials=", url) { return Err("'url' must not contain credentials= when 'username' is set") }
    Ok(())
}

// The login is in a file of its own, which the stored URL names with
// zypper's credentials= option. The prefix keeps it apart from the files
// that other tools and users put into this directory, so the resource may
// delete it.
fn login_name(alias: string) -> string { "config-weave-" + alias }

fn login_path(alias: string) -> string { "/etc/zypp/credentials.d/" + login_name(alias) }

// What the credentials file has to hold, "" when there must be none.
fn login_text(params: Value) -> string {
    let username = common::param_str(params, "username", "")
    if username == "" { return "" }
    "username=" + username + "\npassword=" + common::param_str(params, "password", "") + "\n"
}

fn login_ok(alias: string, text: string) -> Result[bool, string] {
    let p = login_path(alias)
    if text == "" { return Ok(!fs::lexists(p)) }
    if !fs::lexists(p) { return Ok(false) }
    let md = fs::metadata(p)?
    if md.get("is_file") != Some(Value::Bool(true)) || md.get("mode") != Some(Value::Int(384)) || md.get("uid") != Some(Value::Int(0)) { return Ok(false) }
    if let Ok(have) = fs::read(p) { Ok(have == text) } else { Ok(false) }
}

// The file has mode 0600 from the moment it exists, and the text goes in on
// stdin, never on a command line.
fn write_login(alias: string, text: string) -> Result[unit, string] {
    let p = login_path(alias)
    let tmp = path::join(path::parent(p), "." + login_name(alias) + ".cw-tmp")
    fs::mkdir(path::parent(p))?
    let out = shell::bash("rm -f -- " + common::q(tmp) + " && umask 077 && set -C && cat > " + common::q(tmp), Value::Map(#{ "stdin": Value::String(text) }))?
    if !out.success {
        fs::delete(tmp).unwrap_or(())
        return Err(common::cmd_err("writing " + tmp, out))
    }
    if let Err(e) = fs::move(tmp, p) {
        fs::delete(tmp).unwrap_or(())
        return Err(e)
    }
    Ok(())
}

fn delete_login(alias: string) -> Result[unit, string] {
    if fs::lexists(login_path(alias)) { fs::delete(login_path(alias))? }
    Ok(())
}

fn flag(section: Value, key: string, fallback: bool) -> bool {
    if let Some(v) = section.get(key) {
        if let Some(s) = v.as_string() { return s == "1" }
    }
    fallback
}

fn text(section: Value, key: string) -> string {
    if let Some(v) = section.get(key) { if let Some(s) = v.as_string() { return s } }
    ""
}

// The repository as zypper stores it: its section in whichever
// /etc/zypp/repos.d file defines the alias. Defaults are zypper's for a
// key the file leaves out: enabled, no autorefresh, gpgcheck from
// zypp.conf (on), and the alias as the name.
fn current(alias: string) -> Result[Option[Map[string, string]], string] {
    if !fs::is_dir("/etc/zypp/repos.d") { return Ok(None) }
    for f in fs::glob("/etc/zypp/repos.d/*.repo")? {
        let parsed = if let Ok(t) = fs::read(f) { data::ini_parse(t) } else { continue }
        let ini = if let Ok(v) = parsed { v } else { continue }
        if let Some(sec) = ini.get(alias) {
            let name = if text(sec, "name") == "" { alias } else { text(sec, "name") }
            return Ok(Some(#{
                "url": text(sec, "baseurl"),
                "name": name,
                "enabled": str(flag(sec, "enabled", true)),
                "autorefresh": str(flag(sec, "autorefresh", false)),
                "gpgcheck": str(flag(sec, "gpgcheck", true)),
            }))
        }
    }
    Ok(None)
}

fn desired(params: Value) -> Map[string, string] {
    let alias = common::param_str(params, "alias", "")
    let name = common::param_str(params, "name", "")
    let url = common::param_str(params, "url", "")
    let login = if login_text(params) == "" { "" } else { (if url.contains("?") { "&" } else { "?" }) + "credentials=" + login_name(alias) }
    #{
        "url": url + login,
        "name": if name == "" { alias } else { name },
        "enabled": str(common::param_bool(params, "enabled", true)),
        "autorefresh": str(common::param_bool(params, "autorefresh", true)),
        "gpgcheck": str(common::param_bool(params, "gpgcheck", true)),
    }
}

fn same(a: Map[string, string], b: Map[string, string]) -> bool {
    for k in ["url", "name", "enabled", "autorefresh", "gpgcheck"] {
        if a.get(k) != b.get(k) { return false }
    }
    true
}

fn check(params: Value) -> Result[CheckResult, string] {
    let present = common::want_present(params)?
    validate(params, present)?
    let alias = common::param_str(params, "alias", "")
    let cur = current(alias)?
    if !login_ok(alias, if present { login_text(params) } else { "" })? { return Ok(CheckResult::NotConfigured) }
    if !present {
        if cur.is_some() { return Ok(CheckResult::NotConfigured) }
        return Ok(CheckResult::AlreadyConfigured)
    }
    if let Some(c) = cur {
        if same(c, desired(params)) { return Ok(CheckResult::AlreadyConfigured) }
    }
    Ok(CheckResult::NotConfigured)
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let present = common::want_present(params)?
    validate(params, present)?
    let alias = common::param_str(params, "alias", "")
    let cur = current(alias)?
    if !present {
        if cur.is_some() {
            let code = common::zypper("zypper removerepo " + alias, "removerepo " + common::q(alias), false)?
        }
        delete_login(alias)?
        return Ok(ApplyResult::Success)
    }
    let want = desired(params)
    let login = login_text(params)
    if login != "" && !login_ok(alias, login)? { write_login(alias, login)? }
    define(alias, cur, want)?
    // only now does no stored URL name the file any more
    if login == "" { delete_login(alias)? }
    Ok(ApplyResult::Success)
}

// Bring the repository zypper has in line with `want`.
fn define(alias: string, cur: Option[Map[string, string]], want: Map[string, string]) -> Result[unit, string] {
    let on = |k: string| want.get(k) == Some("true")
    let opts = "--name " + common::q(want.get("name").unwrap_or(alias)) +
        (if on("enabled") { " --enable" } else { " --disable" }) +
        (if on("autorefresh") { " --refresh" } else { " --no-refresh" }) +
        (if on("gpgcheck") { " --gpgcheck" } else { " --no-gpgcheck" })
    if let Some(c) = cur {
        // modifyrepo cannot change the URL, so a moved repository is
        // removed and added again
        if c.get("url") == want.get("url") {
            common::zypper("zypper modifyrepo " + alias, "modifyrepo " + opts + " " + common::q(alias), false)?
            return Ok(())
        }
        common::zypper("zypper removerepo " + alias, "removerepo " + common::q(alias), false)?
    }
    // addrepo has no --enable or --no-refresh; leaving them out is the same
    let add = opts.replace(" --enable", "").replace(" --no-refresh", "")
    // --no-check: do not probe the URL, so a repository can be declared
    // before it is reachable
    common::zypper("zypper addrepo " + alias, "addrepo --no-check " + add + " " + common::q(want.get("url").unwrap_or("")) + " " + common::q(alias), false)?
    Ok(())
}
