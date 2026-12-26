use value
use fs
use log
use path
use shell
use common
use x509

// The files that private_key, csr and certificate make: a new file has its
// owner, group and mode before it gets its name.

struct Attrs {
    mode: int,
    owner: string,
    group: string,
}

// Mode as an int, from 3 or 4 octal digits (`600`, `0640`).
fn parse_mode(mode: string) -> Result[int, string] {
    let m = mode.trim()
    let v = 0
    for c in m.chars() {
        if c < '0' || c > '7' { return Err("invalid mode '" + mode + "' (expected 3 or 4 octal digits such as 0640)") }
        v = v * 8 + (int(c) - int('0'))
    }
    if m.len() < 3 || m.len() > 4 { return Err("invalid mode '" + mode + "' (expected 3 or 4 octal digits such as 0640)") }
    Ok(v)
}

fn principal(params: Value, key: string) -> Result[string, string] {
    let v = common::param_str(params, key, "")
    if v.starts_with("-") || v.contains(":") || v.contains(" ") || v.contains("\n") {
        return Err("invalid '" + key + "' value '" + v + "'")
    }
    Ok(v)
}

fn attrs(params: Value, mode: string) -> Result[Attrs, string] {
    Ok(Attrs {
        mode: parse_mode(common::param_str(params, "mode", mode))?,
        owner: principal(params, "owner")?,
        group: principal(params, "group")?,
    })
}

// Only a regular file is read and replaced: a rename onto a symlink would
// take the link away.
fn require_regular(p: string) -> Result[unit, string] {
    if fs::read_link(p).is_ok() { return Err(p + " is a symlink; give the path of the file itself") }
    if fs::lexists(p) && !fs::is_file(p) { return Err(p + " is not a regular file") }
    Ok(())
}

// A wrong path in the playbook must not cost a key or another file: only an
// empty file, or one that openssl's command `kind` (x509 or req) reads, may
// be replaced. `what` is the name of that kind in the error.
fn require_kind(p: string, kind: string, what: string) -> Result[unit, string] {
    if !fs::is_file(p) || shell::bash("test ! -s " + common::q(p), Value::Null)?.success { return Ok(()) }
    // A PEM file can hold a key beside the certificate.
    if shell::bash("LC_ALL=C grep -q -e 'BEGIN .*PRIVATE KEY' -- " + common::q(p), Value::Null)?.success {
        return Err(p + " holds a private key, not only " + what + ", and is not overwritten")
    }
    // Without openssl nothing is written: apply says that it is missing.
    if !x509::installed() || x509::reads(kind, p)? { return Ok(()) }
    Err(p + " is not " + what + " and is not overwritten")
}

// An owner or group matches by name or by numeric id.
fn attrs_ok(p: string, a: Attrs) -> Result[bool, string] {
    let out = shell::bash("stat -c '%a %u %U %g %G' -- " + common::q(p), Value::Null)?
    if !out.success { return Err(common::cmd_err("stat " + p, out)) }
    let f = out.stdout.trim().split(" ")
    if f.len() != 5 { return Err("cannot read the owner and mode of " + p) }
    if parse_stat_mode(f[0]) != a.mode { return Ok(false) }
    if a.owner != "" && f[1] != a.owner && f[2] != a.owner { return Ok(false) }
    if a.group != "" && f[3] != a.group && f[4] != a.group { return Ok(false) }
    Ok(true)
}

// stat prints the mode without leading zeros.
fn parse_stat_mode(s: string) -> int {
    let v = 0
    for c in s.chars() { v = v * 8 + (int(c) - int('0')) }
    v
}

// The owner first, so that the mode never opens the file to the old group.
// Neither call follows a link.
fn set_attrs(p: string, a: Attrs) -> Result[unit, string] {
    if a.owner != "" || a.group != "" {
        let spec = a.owner + (if a.group != "" { ":" + a.group } else { "" })
        let out = shell::bash("chown -h -- " + common::q(spec) + " " + common::q(p), Value::Null)?
        if !out.success { return Err(common::cmd_err("chown " + p, out)) }
    }
    fs::chmod(p, Value::Int(a.mode))
}

// The new file beside `p`: on the same file system, so a rename is atomic.
fn tmp_path(p: string) -> string { path::join(path::parent(p), "." + path::filename(p) + ".cw-tmp") }

// Runs `cmd` with its output in a new file beside `p`, which only the
// current user can read from the moment it exists: umask 077 gives mode
// 0600, and set -C fails when anything is at the name.
fn create(p: string, what: string, cmd: string, input: string) -> Result[string, string] {
    fs::mkdir(path::parent(p))?
    let tmp = tmp_path(p)
    discard(tmp)?
    let opts = Value::Map(#{ "stdin": Value::String(input) })
    let out = shell::bash("umask 077 && set -C && " + cmd + " > " + common::q(tmp), opts)?
    if !out.success {
        discard(tmp)?
        return Err(common::cmd_err(what, out))
    }
    Ok(tmp)
}

// What an interrupted run left at the temp name, or this one gave up.
fn discard(tmp: string) -> Result[unit, string] {
    if fs::lexists(tmp) { fs::delete(tmp) } else { Ok(()) }
}

fn finish(tmp: string, p: string, a: Attrs) -> Result[unit, string] {
    if fs::is_file(p) {
        // what the playbook does not manage stays as it was
        let md = fs::metadata(p)?
        fs::chown(tmp, md.get("uid").unwrap_or(Value::Null), md.get("gid").unwrap_or(Value::Null))?
    }
    set_attrs(tmp, a)?
    fs::move(tmp, p)
}

// Gives the file from `create` its owner, group and mode, and then its name.
fn install(tmp: string, p: string, a: Attrs) -> Result[unit, string] {
    let done = finish(tmp, p, a)
    if done.is_err() { discard(tmp).unwrap_or(()) }
    done
}

fn remove(p: string) -> Result[unit, string] {
    if !fs::lexists(p) { return Ok(()) }
    if fs::read_link(p).is_err() && fs::is_dir(p) { return Err(p + " is a directory") }
    log::info("deleting " + p)
    fs::delete(p)
}
