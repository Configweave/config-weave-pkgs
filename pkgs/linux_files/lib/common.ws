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
// (fs::temp_file lives in /tmp, which is often another filesystem).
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

// Make the empty directory `dir`, which only the current user can enter.
// mkdir(1) fails when anything is at `dir`. shell::bash is an Err only when
// the host has no shell to start; the mode is then set after the mkdir.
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

fn meta_int(p: string, key: string) -> int {
    if let Ok(md) = fs::metadata(p) { return md.get(key).unwrap_or(Value::Null).as_int().unwrap_or(-1) }
    -1
}

// The uid config-weave runs as. The final "." is there because /proc/self is
// a symlink, which fs::metadata does not follow.
fn own_uid() -> int { meta_int("/proc/self/.", "uid") }

// Err for a symlink that fs.protected_symlinks forbids to follow: one in a
// sticky, world-writable directory that belongs neither to the owner of that
// directory nor to the account config-weave runs as. The kernel applies the
// setting only to a link that it follows itself.
fn allowed_link(link: string) -> Result[unit, string] {
    if fs::read("/proc/sys/fs/protected_symlinks").unwrap_or("0").trim() == "0" { return Ok(()) }
    let dir = path::join(path::parent(link), ".")
    let mode = unix_mode(dir)
    let sticky = (mode / 512) % 2 == 1 && (mode / 2) % 2 == 1
    let owner = meta_int(link, "uid")
    if !sticky || owner == own_uid() || owner == meta_int(dir, "uid") { return Ok(()) }
    Err(link + " is a symlink of uid " + str(owner) + " in a sticky, world-writable directory, which fs.protected_symlinks forbids to follow")
}

// Put the components of `p` on `todo`, the first one last, where pop
// takes it.
fn push_parts(todo: List[string], p: string) {
    let parts = p.split("/").filter(|s| s != "" && s != ".")
    let i = parts.len()
    while i > 0 {
        i = i - 1
        todo.push(parts.get(i).unwrap_or(""))
    }
}

// The path that `p` leads to, with every symlink replaced. What does not
// exist yet is kept as it is.
fn real_path(p: string) -> Result[string, string] {
    let todo: List[string] = []
    push_parts(todo, p)
    let real = ""
    let hops = 0
    while !todo.is_empty() {
        let part = todo.pop().unwrap_or("")
        if part == ".." {
            real = path::parent(real)
            if real == "/" { real = "" }
            continue
        }
        let next = real + "/" + part
        if let Ok(target) = fs::read_link(next) {
            hops = hops + 1
            if hops > 40 { return Err(p + " has too many levels of symlinks") }
            if todo.is_empty() { allowed_link(next)? }
            if target.starts_with("/") { real = "" }
            push_parts(todo, target)
        } else {
            real = next
        }
    }
    Ok(if real == "" { "/" } else { real })
}

// The path to write for `p`: real_path, or an Err when `p` is a symlink to
// something that is not a regular file. A rename would replace a device or a
// named pipe there.
fn write_target(p: string) -> Result[string, string] {
    let real = real_path(p)?
    if fs::read_link(p).is_ok() && fs::lexists(real) && !fs::is_file(real) {
        return Err(p + " is a symlink to " + real + ", which is not a regular file")
    }
    Ok(real)
}

// An owner or group for fs::write_with. getent knows the accounts of every
// name service of the host. fs::write_with itself takes a numeric id, and
// looks a name up when there is no getent.
fn principal(what: string, db: string, name: string) -> Result[Value, string] {
    if name.parse_int().is_some() { return Ok(Value::String(name)) }
    if let Ok(out) = shell::bash("getent " + db + " " + q(name), Value::Null) {
        if out.success {
            if let Some(id) = out.stdout.trim().split(":").get(2).unwrap_or("").parse_int() { return Ok(Value::Int(id)) }
        }
        if out.code == 2 { return Err("unknown " + what + " '" + name + "'") }
    }
    Ok(Value::String(name))
}

// Whether `error`, from replacing the target of a symlink at `p`, means that
// the target can only be written in place: a file that is a mount point (EBUSY,
// EROFS), or one in a directory where a user other than root may not create
// files (EPERM, EACCES). EXDEV: the download is not beside its target, see
// private_dir_for.
fn in_place(p: string, error: string) -> bool {
    if fs::read_link(p).is_err() || !fs::is_file(p) { return false }
    let codes = if own_uid() == 0 { [16, 18, 30] } else { [1, 13, 16, 18, 30] }
    codes.any(|n| error.contains("(os error " + str(n) + ")"))
}

// The directory for a download to `real`, the path that `p` leads to: beside
// `real`, so that a rename puts the file in place. Where none can be made and
// `p` is a symlink, it is beside `p`.
fn private_dir_for(p: string, real: string) -> Result[string, string] {
    let dir = tmp_sibling(real)
    let made = private_dir(dir)
    if made.is_ok() { return Ok(dir) }
    if fs::read_link(p).is_err() { made? }
    dir = tmp_sibling(p)
    private_dir(dir)?
    Ok(dir)
}

// Put a finished download in place at `real`, the path that `p` leads to. It
// gets its owner, group and mode first and is then renamed, so an error
// leaves the old file, or no file.
fn install_tmp(tmp: string, p: string, real: string, a: Attrs) -> Result[unit, string] {
    set_tmp_attrs(tmp, real, a)?
    let moved = fs::move(tmp, real)
    if let Err(e) = moved {
        if in_place(p, e) {
            apply_attrs(real, a)?
            return fs::copy(tmp, real)
        }
    }
    moved
}

// Make `text` the content of the file that `p` leads to, with the owner,
// group and mode in `a`, in one step: they are set before the content is
// written, and an error leaves the old file, or no file. What `a` leaves
// empty stays as it is on an existing file. The symlinks on the way are
// followed first, and one that appears after that is an error. Only a target
// that nothing can be renamed over (see in_place) is written directly.
fn write_file(p: string, text: string, a: Attrs) -> Result[unit, string] {
    let real = write_target(p)?
    let opts: Map[string, Value] = #{ "follow_symlinks": Value::String("never") }
    if a.owner != "" { opts.insert("owner", principal("owner", "passwd", a.owner)?) }
    if a.group != "" { opts.insert("group", principal("group", "group", a.group)?) }
    if a.mode != "" { opts.insert("mode", Value::Int(parse_mode(a.mode)?)) }
    // what an interrupted run left
    let tmp = tmp_sibling(real)
    clear_tmp(tmp)?
    let done = fs::write_with(real, text, Value::Map(opts))
    if let Err(e) = done {
        if in_place(p, e) {
            apply_attrs(real, a)?
            return fs::write_with(real, text, Value::Map(#{ "follow_symlinks": Value::Bool(false) }))
        }
        if fs::read_link(p).is_err() && replace_unopened(tmp, real, text, opts).is_ok() { return Ok(()) }
    }
    done
}

// fs::write_with opens the old file for writing before it replaces it. That
// is refused for a read-only file when config-weave does not run as root, and
// for a file of another user in a sticky directory such as /tmp. A new file
// beside it and a rename need neither.
fn replace_unopened(tmp: string, p: string, text: string, opts: Map[string, Value]) -> Result[unit, string] {
    if fs::read_link(p).is_ok() { return Err(p + " is a symlink") }
    if carries_attrs(p) {
        let md = fs::metadata(p)?
        let chowned = opts.contains_key("owner") || opts.contains_key("group")
        if !opts.contains_key("owner") { opts.insert("owner", md.get("uid").unwrap_or(Value::Null)) }
        if !opts.contains_key("group") { opts.insert("group", md.get("gid").unwrap_or(Value::Null)) }
        if !opts.contains_key("mode") {
            // An old setuid or setgid bit does not go to a new owner or group.
            let m = unix_mode(p)
            opts.insert("mode", Value::Int(if chowned { m % 1024 } else { m }))
        }
    }
    fs::write_with(tmp, text, Value::Map(opts))?
    let done = fs::move(tmp, p)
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
