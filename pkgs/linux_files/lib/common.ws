use value
use fs
use path
use shell

// Helpers shared by linux_files' resources and gatherers. Imported with
// `use common`; nothing here is package-external.

fn param_str(params: Value, key: string, fallback: string) -> string {
    if let Some(v) = params.get(key) { if let Some(s) = v.as_string() { return s } }
    fallback
}

fn param_bool(params: Value, key: string, fallback: bool) -> bool {
    if let Some(v) = params.get(key) { if let Some(b) = v.as_bool() { return b } }
    fallback
}

fn param_int(params: Value, key: string, fallback: int) -> int {
    if let Some(v) = params.get(key) { if let Some(i) = v.as_int() { return i } }
    fallback
}

fn q(s: string) -> string { "'" + s.replace("'", "'\\''") + "'" }

fn want_present(params: Value) -> Result[bool, string] {
    let e = param_str(params, "ensure", "present")
    if e == "present" { return Ok(true) }
    if e == "absent" { return Ok(false) }
    Err("invalid 'ensure' value '" + e + "' (expected :present or :absent)")
}

// A failed command's error: stderr, else stdout (many tools report there),
// always with the exit code.
fn cmd_err(what: string, out: CmdOutput) -> string {
    let text = if out.stderr.trim() != "" { out.stderr.trim() } else { out.stdout.trim() }
    let head = what + " failed (exit " + str(out.code) + ")"
    if text == "" { head } else { head + ": " + text }
}

fn run(what: string, cmd: string) -> Result[unit, string] {
    let out = shell::bash(cmd, Value::Null)?
    if !out.success { return Err(cmd_err(what, out)) }
    Ok(())
}

// A path param: absolute, and free of `..` segments so it cannot walk out
// of the tree it names.
fn require_path(key: string, p: string) -> Result[unit, string] {
    if p == "" { return Err("missing '" + key + "' parameter") }
    if !p.starts_with("/") { return Err("'" + key + "' must be an absolute path: " + p) }
    for seg in p.split("/") {
        if seg == ".." { return Err("'" + key + "' must not contain '..' segments: " + p) }
    }
    if p.contains("\n") || p.contains("\r") { return Err("'" + key + "' must not contain line breaks") }
    Ok(())
}

// `/` and every top-level directory (`/etc`, `/usr`, `/home`, ...) are never
// deleted recursively, whatever the playbook says.
fn refuse_critical(key: string, p: string) -> Result[unit, string] {
    let n = path::normalize(p)
    let segs = n.split("/").filter(|s| s != "")
    if segs.len() <= 1 {
        return Err("refusing to delete '" + p + "': '" + key + "' is / or a top-level directory")
    }
    Ok(())
}

// Mode as an int, from 3 or 4 octal digits (`644`, `0644`, `2775`).
fn parse_mode(mode: string) -> Result[int, string] {
    let m = mode.trim()
    if m.len() < 3 || m.len() > 4 {
        return Err("invalid mode '" + mode + "' (expected 3 or 4 octal digits such as 0644)")
    }
    let v = 0
    for c in m.chars() {
        if c < '0' || c > '7' {
            return Err("invalid mode '" + mode + "' (expected 3 or 4 octal digits such as 0644)")
        }
        v = v * 8 + (int(c) - int('0'))
    }
    Ok(v)
}

// Same parse for stat's `%a`, which prints octal without a leading zero.
fn octal(s: string) -> int {
    let v = 0
    for c in s.trim().chars() {
        if c < '0' || c > '7' { return -1 }
        v = v * 8 + (int(c) - int('0'))
    }
    v
}

// owner/group may be a name or a numeric id.
fn require_principal(key: string, v: string) -> Result[unit, string] {
    if v == "" { return Ok(()) }
    if v.starts_with("-") || v.contains(":") || v.contains(" ") || v.contains("\n") {
        return Err("invalid '" + key + "' value '" + v + "'")
    }
    Ok(())
}

// The optional mode/owner/group triple most resources take, validated.
struct Attrs {
    mode: string,
    owner: string,
    group: string,
}

fn attrs(params: Value) -> Result[Attrs, string] {
    let a = Attrs {
        mode: param_str(params, "mode", "").trim(),
        owner: param_str(params, "owner", ""),
        group: param_str(params, "group", ""),
    }
    if a.mode != "" { let bits = parse_mode(a.mode)? }
    require_principal("owner", a.owner)?
    require_principal("group", a.group)?
    Ok(a)
}

// stat -L: chmod, chown and writes all follow a symlink at `p`, so the
// comparison must read the same inode they change. An owner or group
// matches either by name or by numeric id, so `owner = "1000"` and an id
// with no passwd entry (which stat names UNKNOWN) both converge.
fn attrs_ok(p: string, a: Attrs) -> Result[bool, string] {
    if a.mode == "" && a.owner == "" && a.group == "" { return Ok(true) }
    let out = shell::bash("stat -L -c '%a %u %U %g %G' -- " + q(p), Value::Null)?
    if !out.success { return Ok(false) }
    let f = out.stdout.trim().split(" ")
    if a.mode != "" && octal(f.get(0).unwrap_or("")) != parse_mode(a.mode)? { return Ok(false) }
    if a.owner != "" && f.get(1).unwrap_or("") != a.owner && f.get(2).unwrap_or("") != a.owner { return Ok(false) }
    if a.group != "" && f.get(3).unwrap_or("") != a.group && f.get(4).unwrap_or("") != a.group { return Ok(false) }
    Ok(true)
}

fn chown_spec(owner: string, group: string) -> string {
    if owner != "" && group != "" { owner + ":" + group } else if owner != "" { owner } else { ":" + group }
}

fn apply_attrs(p: string, a: Attrs) -> Result[unit, string] {
    // chown first: changing ownership clears setuid/setgid bits, which the
    // chmod then puts back.
    if a.owner != "" || a.group != "" {
        run("chown " + p, "chown -- " + q(chown_spec(a.owner, a.group)) + " " + q(p))?
    }
    if a.mode != "" { run("chmod " + p, "chmod -- " + q(a.mode) + " " + q(p))? }
    Ok(())
}

// File content equals `want`. A file that cannot be read as UTF-8 text
// cannot equal a string param, so it is drift rather than an error.
fn content_is(p: string, want: string) -> bool {
    if let Ok(text) = fs::read(p) { text == want } else { false }
}

// The temp name beside `p`: same filesystem, so a rename onto `p` is atomic
// (fs::temp_file lives in /tmp, which is often another filesystem). It holds
// a file for text and a private directory for a download.
fn tmp_sibling(p: string) -> string {
    path::join(path::parent(p), "." + path::filename(p) + ".cw-tmp")
}

fn unix_mode(p: string) -> int {
    if let Ok(meta) = fs::metadata(p) {
        if let Some(v) = meta.get("mode") { if let Some(m) = v.as_int() { return m } }
    }
    0
}

// Remove whatever is at the temp name: an interrupted run's file or
// directory, or a link, which is removed and never followed.
fn clear_tmp(tmp: string) -> Result[unit, string] {
    if !fs::lexists(tmp) { return Ok(()) }
    if fs::read_link(tmp).is_err() && fs::is_dir(tmp) { return fs::delete_dir(tmp) }
    fs::delete(tmp)
}

fn write_no_follow(p: string, text: string) -> Result[unit, string] {
    fs::write_with(p, text, Value::Map(#{ "follow_symlinks": Value::Bool(false) }))
}

// Write `text` to a new file that only the current user can read, from the
// moment the file exists. The host API cannot create a file with a mode, so
// the shell does: umask 077 gives mode 0600, and set -C makes the open fail
// when anything is at `tmp`. The text goes in on stdin, never on the command
// line. shell::bash is an Err only when the host has no shell to start; the
// mode is then set on the empty file, before the text goes in.
fn write_private(tmp: string, text: string) -> Result[unit, string] {
    let opts = Value::Map(#{ "stdin": Value::String(text) })
    if let Ok(out) = shell::bash("umask 077 && set -C && cat > " + q(tmp), opts) {
        if !out.success { return Err(cmd_err("write " + tmp, out)) }
        return Ok(())
    }
    write_no_follow(tmp, "")?
    fs::chmod(tmp, Value::String("0600"))?
    write_no_follow(tmp, text)
}

// Make the empty directory `dir`, which only the current user can enter.
// mkdir(1) fails when anything is at `dir`. Without a shell: as above.
fn private_dir(dir: string) -> Result[unit, string] {
    clear_tmp(dir)?
    if let Ok(out) = shell::bash("umask 077 && mkdir -- " + q(dir), Value::Null) {
        if !out.success { return Err(cmd_err("mkdir " + dir, out)) }
        return Ok(())
    }
    fs::mkdir(dir)?
    fs::chmod(dir, Value::String("0700"))
}

// Whether `p` is a file whose owner, group and mode a new file at `p` takes
// over. A host without Unix permissions reports mode 0.
fn carries_attrs(p: string) -> bool { fs::is_file(p) && unix_mode(p) != 0 }

// Give the temp file its final owner, group and mode: what the playbook
// manages from `a`, the rest from the old file at `p`. The mode comes last,
// because chown clears setuid/setgid bits. Nothing here follows a link at
// `tmp`.
fn set_tmp_attrs(tmp: string, p: string, a: Attrs) -> Result[unit, string] {
    let keep = carries_attrs(p)
    let chowned = a.owner != "" || a.group != ""
    if keep && (a.owner == "" || a.group == "") {
        let md = fs::metadata(p)?
        let uid = if a.owner == "" { md.get("uid").unwrap_or(Value::Null) } else { Value::Null }
        let gid = if a.group == "" { md.get("gid").unwrap_or(Value::Null) } else { Value::Null }
        fs::chown(tmp, uid, gid)?
    }
    if chowned { run("chown " + p, "chown -h -- " + q(chown_spec(a.owner, a.group)) + " " + q(tmp))? }
    if a.mode != "" { return fs::chmod(tmp, Value::Int(parse_mode(a.mode)?)) }
    if keep {
        // An old setuid or setgid bit does not go to a new owner or group.
        let m = unix_mode(p)
        return fs::chmod(tmp, Value::Int(if chowned { m % 1024 } else { m }))
    }
    Ok(())
}

// The path that a chain of symlinks at `p` ends at, which may not exist.
fn link_target(p: string) -> string {
    let cur = p
    let hops = 0
    while hops < 40 {
        if let Ok(t) = fs::read_link(cur) {
            cur = if t.starts_with("/") { t } else { path::join(path::parent(cur), t) }
        } else {
            return cur
        }
        hops = hops + 1
    }
    cur
}

// Before new content goes through a symlink at `p`: the target gets its
// owner first, so a bad owner changes nothing, and is closed to other users
// (mode 0600) when the playbook sets a mode. apply_attrs sets that mode
// after the write.
fn prepare_target(p: string, a: Attrs) -> Result[unit, string] {
    // >> creates a missing target and leaves an existing one as it is.
    if a.mode != "" { run("create " + p, "umask 077 && : >> " + q(p))? }
    if fs::is_file(p) && (a.owner != "" || a.group != "") {
        run("chown " + p, "chown -- " + q(chown_spec(a.owner, a.group)) + " " + q(p))?
    }
    if a.mode != "" { run("chmod " + p, "chmod -- 0600 " + q(p))? }
    Ok(())
}

// Put a finished temp file in place at `p` with its owner, group and mode.
// A plain path is replaced by an atomic rename, after the temp file has
// all its attributes. A symlink at `p` is written through, like every other
// write in this package, so the link itself survives and its target keeps
// the attributes the playbook does not manage.
fn install_tmp(tmp: string, p: string, a: Attrs) -> Result[unit, string] {
    if fs::read_link(p).is_ok() {
        prepare_target(p, a)?
        // fs::copy gives the target the temp file's mode.
        let target = link_target(p)
        if carries_attrs(target) { fs::chmod(tmp, Value::Int(unix_mode(target)))? }
        fs::copy(tmp, p)?
        return apply_attrs(p, a)
    }
    set_tmp_attrs(tmp, p, a)?
    fs::move(tmp, p)
}

// Make `text` the content of `p`, with the owner, group and mode in `a`.
// What `a` leaves empty stays as it is on an existing file (the target, when
// `p` is a symlink). When this fails, a plain path is left as it was.
fn write_file(p: string, text: string, a: Attrs) -> Result[unit, string] {
    if fs::read_link(p).is_ok() {
        prepare_target(p, a)?
        fs::write(p, text)?
        return apply_attrs(p, a)
    }
    let tmp = tmp_sibling(p)
    clear_tmp(tmp)?
    // With no mode to set or keep, the file gets the default mode anyway.
    let private = a.mode != "" || carries_attrs(p)
    let written = if private { write_private(tmp, text) } else { write_no_follow(tmp, text) }
    let done = if written.is_ok() { install_tmp(tmp, p, a) } else { written }
    if done.is_err() { clear_tmp(tmp).unwrap_or(()) }
    done
}

// write_file for a text-edit resource, which has no mode, owner or group
// params.
fn write_edited(p: string, text: string) -> Result[unit, string] {
    write_file(p, text, Attrs { mode: "", owner: "", group: "" })
}

// The file's lines without the terminator after the last one: "" gives no
// lines, "a\nb\n" and "a\nb" both give ["a", "b"].
fn split_lines(text: string) -> List[string] {
    let out: List[string] = []
    if text == "" { return out }
    let parts = text.split("\n")
    let n = parts.len()
    if text.ends_with("\n") { n = n - 1 }
    let i = 0
    while i < n {
        out.push(parts.get(i).unwrap_or(""))
        i = i + 1
    }
    out
}

// The lines joined with "\n", each line ended by "\n"; no lines give "".
fn join_lines(lines: List[string]) -> string {
    if lines.is_empty() { return "" }
    lines.join("\n") + "\n"
}

// A file that cannot be read as UTF-8 text is an error, not drift: a
// rewrite would destroy content this resource does not understand. `who`
// names the resource in the error ("line_in_file", ...).
fn read_text(p: string, who: string) -> Result[string, string] {
    if let Ok(text) = fs::read(p) { return Ok(text) }
    Err("cannot read '" + p + "' as UTF-8 text; " + who + " edits text files only")
}
