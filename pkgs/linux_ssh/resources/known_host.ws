use value
use common
use links
use fs
use path

// A known_hosts entry as [marker, hosts, type, blob]: marker is
// "@cert-authority", "@revoked" or "". None for blanks, comments and
// anything else.
fn parse_entry(line: string) -> Option[List[string]] {
    let s = line.trim()
    if s == "" || s.starts_with("#") { return None }
    let f = common::split_field(s)
    let marker = ""
    if f.get(0).unwrap_or("").starts_with("@") {
        marker = f.get(0).unwrap_or("")
        f = common::split_field(f.get(1).unwrap_or(""))
    }
    let hosts = f.get(0).unwrap_or("")
    let t = common::split_field(f.get(1).unwrap_or(""))
    let kind = t.get(0).unwrap_or("")
    let blob = common::split_field(t.get(1).unwrap_or("")).get(0).unwrap_or("")
    if hosts == "" || !common::is_key_type(kind) || !common::is_base64(blob) { return None }
    Some([marker, hosts, kind, blob])
}

// The same entry: marker, host list, key type and blob all equal. A
// different comment is the same entry with stale text.
fn same_entry(a: List[string], b: List[string]) -> bool {
    a.get(0) == b.get(0) && a.get(1) == b.get(1) && a.get(2) == b.get(2) && a.get(3) == b.get(3)
}

// A bare name can take its port from any matching alias in the supplied key.
fn host_token(name: string, hosts: string) -> string {
    if name == "" || name.starts_with("[") { return name }
    for h in hosts.split(",") {
        if h == name || h.starts_with("[" + name + "]:") { return h }
    }
    name
}

// Existing entries must match the resolved token exactly.
fn names_host(hosts: string, name: string) -> bool {
    for h in hosts.split(",") {
        if h == name { return true }
    }
    false
}

fn validate(params: Value) -> Result[unit, string] {
    for k in ["name", "key", "home", "path"] { common::one_line(k, common::param_str(params, k, ""))? }
    let name = common::param_str(params, "name", "")
    if name.contains(" ") || name.contains("\t") || name.contains(",") {
        return Err("'name' must be a single host name")
    }
    let key = common::param_str(params, "key", "").trim()
    if key != "" && parse_entry(key).is_none() {
        return Err("'key' is not a known_hosts line ([marker] hosts type base64 [comment])")
    }
    if common::want_present(params)? {
        if key == "" { return Err("missing 'key' parameter") }
    } else if key == "" && name == "" {
        return Err("removal needs 'key', 'name' or both")
    }
    let p = common::param_str(params, "path", "")
    if p != "" && !p.starts_with("/") { return Err("'path' must be an absolute path") }
    let h = common::param_str(params, "home", "")
    if h != "" { common::valid_home(h)? }
    Ok(())
}

// [file, owner-managed .ssh dir or ""]. Without `path` or `home` the file
// is in the home of the user this runs as, from its passwd entry. Links on
// the way that may be followed are replaced in both paths. A link at the
// known_hosts file itself is left for user_file to refuse, and one at .ssh is
// an error for a present entry: .ssh has to be 700 and owned by the user,
// which a link can never be.
fn target(params: Value) -> Result[List[string], string] {
    let p = common::param_str(params, "path", "")
    if p != "" { return Ok([path::join(links::resolve(path::parent(p))?, path::filename(p)), ""]) }
    let h = common::param_str(params, "home", "")
    let home = if h != "" { h } else { common::user_home(common::current_user()?)? }
    let dir = path::join(home, ".ssh")
    if common::want_present(params)? && links::is_link(dir)? {
        return Err(dir + " is a symlink; config-weave will not follow it to write known_hosts (replace it with a real directory or remove it)")
    }
    dir = links::resolve(dir)?
    Ok([path::join(dir, "known_hosts"), dir])
}

// Whether a line goes: it is the wanted entry with other text, a duplicate
// of it, an older key of the same type for `name` (rotation), or, when
// removing, the entry itself or any entry for `name`.
fn rewrite(text: string, params: Value) -> Result[string, string] {
    let present = common::want_present(params)?
    let key = common::param_str(params, "key", "").trim()
    let name = common::param_str(params, "name", "")
    let want = parse_entry(key)
    if let Some(w) = want {
        name = host_token(name, w.get(1).unwrap_or(""))
    }
    let lines = if text == "" { [] } else { text.split("\n") }
    if text.ends_with("\n") { let trailing = lines.pop() }
    let out = []
    let placed = !present
    for line in lines {
        let drop = false
        let keep_as_want = false
        if let Some(e) = parse_entry(line) {
            if let Some(w) = want {
                if same_entry(e, w) {
                    if present && !placed { keep_as_want = true } else { drop = true }
                } else if name != "" && names_host(e.get(1).unwrap_or(""), name) && e.get(0) == w.get(0) {
                    // the same host with another key: of the same type it
                    // is the rotated-out key, replaced where it stands;
                    // when removing by name, any key goes
                    if !present {
                        drop = true
                    } else if e.get(2) == w.get(2) {
                        if !placed { keep_as_want = true } else { drop = true }
                    }
                }
            } else if name != "" && names_host(e.get(1).unwrap_or(""), name) {
                drop = true
            }
        }
        if keep_as_want {
            out.push(key)
            placed = true
        } else if !drop {
            out.push(line)
        }
    }
    if !placed { out.push(key) }
    Ok(if out.is_empty() { "" } else { out.join("\n") + "\n" })
}


// The owner of the home a .ssh dir sits in, as uid:gid.
fn home_owner(dir: string) -> Result[string, string] {
    let s = common::stat_line(path::parent(dir))?
    if s == "" { return Err("home directory " + path::parent(dir) + " does not exist") }
    Ok(s.split(" ").get(1).unwrap_or(""))
}

fn check(params: Value) -> Result[CheckResult, string] {
    validate(params)?
    let t = target(params)?
    let p = t.get(0).unwrap_or("")
    let dir = t.get(1).unwrap_or("")
    let present = common::want_present(params)?
    // a symlink at the path is an error, not drift: apply refuses it too
    if !common::user_file(p)? {
        if present { return Ok(CheckResult::NotConfigured) }
        return Ok(CheckResult::AlreadyConfigured)
    }
    let text = if let Ok(x) = common::read_user_file(p) { x } else { return Ok(CheckResult::NotConfigured) }
    if rewrite(text, params)? != text { return Ok(CheckResult::NotConfigured) }
    if present && dir != "" {
        let owner = home_owner(dir)?
        if common::stat_line(dir)? != "700 " + owner { return Ok(CheckResult::NotConfigured) }
        if !common::stat_line(p)?.ends_with(" " + owner) { return Ok(CheckResult::NotConfigured) }
    }
    Ok(CheckResult::AlreadyConfigured)
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    validate(params)?
    let t = target(params)?
    let p = t.get(0).unwrap_or("")
    let dir = t.get(1).unwrap_or("")
    let present = common::want_present(params)?
    let existed = common::user_file(p)?
    if !present && !existed { return Ok(ApplyResult::Success) }
    let text = common::read_user_file(p)?
    let next = rewrite(text, params)?
    if present && !fs::is_dir(path::parent(p)) { fs::mkdir(path::parent(p))? }
    links::still_real(path::parent(p))?
    // the agent runs as root: in a home, .ssh and the file belong to the
    // home's owner, as if ssh itself had created them
    let owner = if present && dir != "" { home_owner(dir)? } else { "" }
    let owned = owner == "" || common::stat_line(p)?.ends_with(" " + owner)
    if next != text || !existed || !owned { common::write_atomic(p, next, owner, "")? }
    if owner != "" {
        fs::chmod(dir, Value::String("0700"))?
        common::chown_ids(dir, owner)?
    }
    Ok(ApplyResult::Success)
}
