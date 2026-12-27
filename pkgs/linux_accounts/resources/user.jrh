use value
use fs
use shell
use regex
use common

// Local users only: the entry is read from /etc/passwd, because id and
// getent also see LDAP/SSSD users that useradd, usermod and userdel cannot
// touch. Fields: name:x:uid:gid:gecos:home:shell.
fn user_entry(name: string) -> Result[Option[List[string]], string] {
    common::local_entry("/etc/passwd", name)
}

fn path_param(params: Value, key: string) -> Result[string, string] {
    let v = common::param_str(params, key, "")
    if v == "" { return Ok(v) }
    common::one_line(key, v)?
    if !v.starts_with("/") || v.contains(":") { return Err("'" + key + "' must be an absolute path without ':'") }
    Ok(v)
}

struct Want {
    name: string,
    uid: int,
    group: string,
    home: string,
    shell: string,
    system: bool,
    comment: string,
    // None: supplementary groups are not managed.
    groups: Option[List[string]],
    groups_exact: bool,
    create_home: bool,
    expires: string,
    password_hash: string,
    // None: the lock is not managed.
    locked: Option[bool],
}

fn groups_param(params: Value) -> Result[Option[List[string]], string] {
    if let Some(v) = params.get("groups") {
        if let Some(l) = v.as_list() {
            let out = []
            for item in l {
                let g = if let Some(i) = item.as_int() { str(i) } else { item.as_string().unwrap_or("") }
                if !common::is_digits(g) { common::valid_account("groups", g)? }
                out.push(g)
            }
            return Ok(Some(out))
        }
    }
    Ok(None)
}

// The day an `expires` date stands for, counted from 1970-01-01 as
// /etc/shadow does; -1 for "never".
fn expire_days(v: string) -> Result[int, string] {
    if v == "never" { return Ok(-1) }
    let bad = "invalid 'expires' value '" + v + "': use a date as YYYY-MM-DD, from 1970-01-02 on, or never"
    if !regex::is_match("^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$", v) || v.contains("\n") { return Err(bad) }
    let y = v.slice(0, 4).parse_int().unwrap_or(0)
    let m = v.slice(5, 7).parse_int().unwrap_or(0)
    let d = v.slice(8, 10).parse_int().unwrap_or(0)
    if y < 1970 || m < 1 || m > 12 || d < 1 { return Err(bad) }
    let leap = (y % 4 == 0 && y % 100 != 0) || y % 400 == 0
    let lengths = [31, if leap { 29 } else { 28 }, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    if d > lengths.get(m - 1).unwrap_or(0) { return Err(bad) }
    let past = y - 1
    // 719162 days lie between 0001-01-01 and 1970-01-01.
    let days = past * 365 + past / 4 - past / 100 + past / 400 - 719162
    for i in 0..(m - 1) { days = days + lengths.get(i).unwrap_or(0) }
    days = days + d - 1
    if days < 1 { return Err(bad) }
    Ok(days)
}

// The value is never repeated in an error: it may be a password somebody
// put here by mistake.
fn hash_param(params: Value) -> Result[string, string] {
    let v = common::param_str(params, "password_hash", "")
    if v == "" || v == "*" { return Ok(v) }
    if v.contains("\n") || !regex::is_match("^[$][0-9a-z]+[$][^\\s:;*!\\\\]*[$][^\\s:;*!\\\\]+$", v) {
        return Err("'password_hash' is not a crypt(3) hash such as $6$salt$hash or $y$params$salt$hash, nor '*'. It takes the hash, not the password; to lock the password use 'locked'")
    }
    Ok(v)
}

fn wanted(params: Value) -> Result[Want, string] {
    let name = common::param_str(params, "name", "")
    common::valid_account("name", name)?
    let uid = common::param_int(params, "uid", 0)
    if uid < 0 { return Err("'uid' must not be negative") }
    let group = common::param_str(params, "group", "")
    if group != "" && !common::is_digits(group) { common::valid_account("group", group)? }
    let comment = common::param_str(params, "comment", "")
    common::one_line("comment", comment)?
    if comment.contains(":") { return Err("'comment' must not contain ':'") }
    let groups = groups_param(params)?
    let mode = common::param_str(params, "groups_mode", "additive")
    if mode != "additive" && mode != "exact" { return Err("invalid 'groups_mode' value '" + mode + "' (expected :additive or :exact)") }
    if mode == "exact" && groups.is_none() { return Err("'groups_mode' = :exact needs 'groups'; an empty list removes the user from every supplementary group") }
    let expires = common::param_str(params, "expires", "")
    if expires != "" { let _day = expire_days(expires)? }
    let locked = if let Some(v) = params.get("locked") { v.as_bool() } else { None }
    Ok(Want {
        name: name,
        uid: uid,
        group: group,
        home: path_param(params, "home")?,
        shell: path_param(params, "shell")?,
        system: common::param_bool(params, "system", false),
        comment: comment,
        groups: groups,
        groups_exact: mode == "exact",
        create_home: common::param_bool(params, "create_home", true),
        expires: expires,
        password_hash: hash_param(params)?,
        locked: locked,
    })
}

// The gid a `group` param names: digits are the gid itself; a name is looked
// up locally, then through NSS (a primary group may live in a directory).
// Empty when the group does not exist yet.
fn group_gid(group: string) -> Result[string, string] {
    if common::is_digits(group) { return Ok(group) }
    if let Some(e) = common::local_entry("/etc/group", group)? { return Ok(common::field(e, 2)) }
    let out = shell::bash("getent group " + common::q(group), Value::Null)?
    if !out.success { return Ok("") }
    Ok(common::field(out.stdout.trim().split(":"), 2))
}

// UID_MIN from /etc/login.defs: ids below it are system accounts.
fn uid_min() -> int {
    if !fs::is_file("/etc/login.defs") { return 1000 }
    for line in fs::read("/etc/login.defs").unwrap_or("").split("\n") {
        let t = line.trim().replace("\t", " ")
        if !t.starts_with("UID_MIN ") { continue }
        if let Some(n) = t.slice(8, t.len()).trim().parse_int() { return n }
    }
    1000
}

// `system` only picks the id range at creation and cannot be changed later
// (that would mean a new uid). When `uid` is set it decides the range; when
// it is not, an existing account on the wrong side of UID_MIN is an error
// rather than drift nothing can fix. root (uid 0) passes either way.
fn system_drift(w: Want, entry: List[string]) -> Result[unit, string] {
    if w.uid > 0 { return Ok(()) }
    let uid = common::field(entry, 2).parse_int().unwrap_or(0)
    if uid == 0 { return Ok(()) }
    let is_system = uid < uid_min()
    if is_system != w.system {
        let have = if is_system { "a system account" } else { "a regular account" }
        return Err("user " + w.name + " is " + have + " (uid " + str(uid) + "); 'system' = " + str(w.system) + " cannot be reconciled on an existing user")
    }
    Ok(())
}

struct Groups {
    // The names of the listed groups that exist in /etc/group.
    names: List[string],
    // Those of `names` the user is not a member of.
    add: List[string],
    // Listed groups that /etc/group does not have.
    unknown: List[string],
    // Whether the user is a member of a group that is not listed.
    extra: bool,
}

// usermod edits /etc/group only, so only local groups count. The primary
// group is not a supplementary group: it counts only when the member list
// of its /etc/group line names the user.
fn group_state(w: Want, groups: List[string]) -> Result[Groups, string] {
    let names = []
    let add = []
    let found = []
    let extra = false
    for line in fs::read("/etc/group")?.split("\n") {
        let f = line.split(":")
        if f.len() < 4 { continue }
        let name = common::field(f, 0)
        let gid = common::field(f, 2)
        let member = common::field(f, 3).split(",").any(|m| m.trim() == w.name)
        let hits = groups.filter(|g| g == name || g == gid)
        if hits.len() == 0 {
            if member { extra = true }
            continue
        }
        for h in hits { found.push(h) }
        names.push(name)
        if !member { add.push(name) }
    }
    Ok(Groups { names: names, add: add, unknown: groups.filter(|g| !found.contains(g)), extra: extra })
}

// usermod and useradd end before any change when a group does not exist;
// this names the group and where it was looked for.
fn require_groups(w: Want) -> Result[unit, string] {
    if let Some(groups) = w.groups {
        let unknown = group_state(w, groups)?.unknown
        if unknown.len() > 0 { return Err("not in /etc/group: " + unknown.join(", ") + ". Create the group first") }
    }
    Ok(())
}

// The usermod flags that bring an existing entry to `w`; empty when it
// already matches.
fn usermod_args(w: Want, entry: List[string]) -> Result[string, string] {
    let args = ""
    if w.uid > 0 && common::field(entry, 2) != str(w.uid) { args = args + " -u " + str(w.uid) }
    if w.group != "" {
        let gid = group_gid(w.group)?
        if gid == "" || common::field(entry, 3) != gid { args = args + " -g " + common::q(w.group) }
    }
    if w.comment != "" && common::field(entry, 4) != w.comment { args = args + " -c " + common::q(w.comment) }
    if w.home != "" && common::field(entry, 5) != w.home {
        // usermod -m refuses a target that already exists, after it has
        // already rewritten passwd; adopt an existing directory as it is
        // and leave the old home where it was.
        let mv = if !w.create_home || fs::exists(w.home) { "" } else { " -m" }
        args = args + " -d " + common::q(w.home) + mv
    }
    if w.shell != "" && common::field(entry, 6) != w.shell { args = args + " -s " + common::q(w.shell) }
    if let Some(groups) = w.groups {
        let st = group_state(w, groups)?
        // An unknown group is drift: check runs before the step that
        // creates it. apply refuses it in require_groups.
        let missing = st.add.len() > 0 || st.unknown.len() > 0
        if w.groups_exact {
            if missing || st.extra { args = args + " -G " + common::q(st.names.join(",")) }
        } else if missing {
            args = args + " -a -G " + common::q(st.add.join(","))
        }
    }
    if w.expires != "" {
        let have = if let Some(e) = common::local_entry("/etc/shadow", w.name)? { common::field(e, 7).parse_int().unwrap_or(-1) } else { -1 }
        if have != expire_days(w.expires)? {
            args = args + " -e " + if w.expires == "never" { "''" } else { w.expires }
        }
    }
    Ok(args)
}

enum PasswordChange {
    Keep,
    // The complete new password field.
    Write(string),
    Lock,
    // The number of '!' to take off.
    Unlock(int),
}

fn no_password_error(name: string) -> string {
    "user " + name + " has no password, so 'locked' = false has nothing to unlock: set 'password_hash', or '*' there for an account without a password that is not locked"
}

// A lock is a '!' in front of the hash, as usermod -L writes it. A field of
// only '!' is an account that never got a password, and not a lock that a
// new hash has to keep.
fn password_change(w: Want, entry: List[string]) -> Result[PasswordChange, string] {
    if w.password_hash == "" && w.locked.is_none() { return Ok(PasswordChange::Keep) }
    let have = if let Some(e) = common::local_entry("/etc/shadow", w.name)? { common::field(e, 1) } else { common::field(entry, 1) }
    let hash = have
    while hash.starts_with("!") { hash = hash.slice(1, hash.len()) }
    let marks = have.len() - hash.len()
    let lock = w.locked.unwrap_or(marks > 0 && hash != "")
    if w.password_hash != "" && w.password_hash != hash {
        return Ok(PasswordChange::Write(if lock { "!" + w.password_hash } else { w.password_hash }))
    }
    if lock && marks == 0 { return Ok(PasswordChange::Lock) }
    if !lock && marks > 0 {
        if hash == "" { return Err(no_password_error(w.name)) }
        return Ok(PasswordChange::Unlock(marks))
    }
    Ok(PasswordChange::Keep)
}

fn change_password(w: Want, change: PasswordChange) -> Result[unit, string] {
    match change {
        PasswordChange::Keep => {}
        PasswordChange::Write(text) => {
            // On stdin: a command line is visible to every user.
            let out = shell::bash("chpasswd -e", Value::Map(#{ "stdin": Value::String(w.name + ":" + text + "\n") }))?
            if !out.success { return Err(common::cmd_err("chpasswd for " + w.name, out).replace(w.password_hash, "***")) }
        }
        PasswordChange::Lock => { common::run("usermod -L " + w.name, "usermod -L " + common::q(w.name))? }
        PasswordChange::Unlock(marks) => {
            for i in 0..marks { common::run("usermod -U " + w.name, "usermod -U " + common::q(w.name))? }
        }
    }
    Ok(())
}

fn reconcile(w: Want, entry: List[string]) -> Result[unit, string] {
    // The password first: a lock must not depend on the other changes.
    change_password(w, password_change(w, entry)?)?
    require_groups(w)?
    let args = usermod_args(w, entry)?
    if args == "" { return Ok(()) }
    // Without TZ=UTC some versions store the day before a date given to -e.
    common::run("usermod " + w.name, "TZ=UTC usermod" + args + " " + common::q(w.name))
}

fn check(params: Value) -> Result[CheckResult, string] {
    let w = wanted(params)?
    let entry = user_entry(w.name)?
    if !common::want_present(params)? {
        if entry.is_some() { return Ok(CheckResult::NotConfigured) }
        return Ok(CheckResult::AlreadyConfigured)
    }
    if let Some(e) = entry {
        system_drift(w, e)?
        let keep = match password_change(w, e)? { PasswordChange::Keep => true, _ => false }
        if usermod_args(w, e)? == "" && keep { return Ok(CheckResult::AlreadyConfigured) }
    } else {
        creatable(w)?
    }
    Ok(CheckResult::NotConfigured)
}

// A new account has no password, so there is nothing to unlock.
fn creatable(w: Want) -> Result[unit, string] {
    if w.password_hash == "" && !w.locked.unwrap_or(true) { return Err(no_password_error(w.name)) }
    Ok(())
}

fn remove(name: string, home: string, remove_home: bool) -> Result[unit, string] {
    let out = shell::bash("userdel" + (if remove_home { " -r" } else { "" }) + " " + common::q(name), Value::Null)?
    // userdel -r exits non-zero on an already-missing home or mail spool;
    // trust the re-probe instead: gone means done
    if !out.success && user_entry(name)?.is_some() { return Err(common::cmd_err("userdel " + name, out)) }
    // userdel deletes the account before the home directory, and leaves a
    // home it refuses to remove. / is the home of accounts without one.
    if remove_home && home != "" && home != "/" && fs::lexists(home) {
        let why = if out.stderr.trim() == "" { "" } else { ": " + out.stderr.trim() }
        return Err("user " + name + " is deleted, but its home directory " + home + " is still there. Check it before you remove it by hand, and keep it when it is a shared system directory" + why)
    }
    Ok(())
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let w = wanted(params)?
    let entry = user_entry(w.name)?
    if !common::want_present(params)? {
        if let Some(e) = entry { remove(w.name, common::field(e, 5), common::param_bool(params, "remove_home", false))? }
        return Ok(ApplyResult::Success)
    }
    if let Some(e) = entry {
        system_drift(w, e)?
        reconcile(w, e)?
        return Ok(ApplyResult::Success)
    }
    creatable(w)?
    require_groups(w)?
    let cmd = if w.create_home { "useradd -m" } else { "useradd -M" }
    if w.uid > 0 { cmd = cmd + " -u " + str(w.uid) }
    if w.group != "" { cmd = cmd + " -g " + common::q(w.group) }
    if w.home != "" { cmd = cmd + " -d " + common::q(w.home) }
    if w.shell != "" { cmd = cmd + " -s " + common::q(w.shell) }
    if w.system { cmd = cmd + " --system" }
    common::run("useradd " + w.name, cmd + " " + common::q(w.name))?
    // The other parameters are set the same way as on an existing user.
    if let Some(e) = user_entry(w.name)? { reconcile(w, e)? }
    Ok(ApplyResult::Success)
}
