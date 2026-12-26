// Following symlinks on the way to a file in a user's tree, from an engine
// that usually runs as root.
//
// linux_ssh, linux_kde and git each carry this file, because a package is
// vendored on its own: keep the three copies the same.
//
// The rule: a symlink that belongs to root or to the account config-weave
// runs as is followed. A symlink of anyone else is followed only when the
// directory it leads to belongs to the owner of the link, who can then
// change the files there without config-weave too (a ~/.config or
// ~/.gitconfig kept in a dotfiles directory, for example). Every other
// symlink is an error naming it. The whole path is walked, and so is the
// target of each link.
//
// resolve returns the path with every link replaced, and callers read and
// write that path, never the one they were given. Paths are checked before
// they are opened, not while: a directory that its owner replaces with a
// link between the last check and the open is still followed.
use value
use fs
use path
use shell

fn is_link(p: string) -> Result[bool, string] {
    if !fs::lexists(p) { return Ok(false) }
    Ok(fs::metadata(p)?.get("is_symlink").unwrap_or(Value::Bool(false)).as_bool().unwrap_or(false))
}

// The uid that owns a path itself, not the target of a link.
fn uid(p: string) -> Result[int, string] {
    if let Some(n) = fs::metadata(p)?.get("uid").unwrap_or(Value::Null).as_int() { return Ok(n) }
    Err("cannot read the owner of " + p)
}

fn own_uid() -> Result[int, string] {
    let out = shell::run("id -u", Value::Null)?
    if let Some(n) = out.stdout.trim().parse_int() { return Ok(n) }
    Err("cannot read the uid config-weave runs as: " + out.stderr.trim())
}

// Put the components of `p` on `todo`, the first one last, where pop
// takes it.
fn push_parts(todo: List[string], p: string) {
    let parts = p.split("/")
    let i = parts.len()
    while i > 0 {
        i = i - 1
        todo.push(parts.get(i).unwrap_or(""))
    }
}

// `p` as an absolute path without links; components that do not exist yet
// are kept as they are. Err for a link that the rule above refuses.
fn resolve(p: string) -> Result[string, string] {
    let todo: List[string] = []
    push_parts(todo, if p.starts_with("/") { p } else { path::absolutize(p)? })
    let real = ""
    let links: List[string] = []
    let hops = 0
    while !todo.is_empty() {
        let part = todo.pop().unwrap_or("")
        if part == "" || part == "." { continue }
        if part == ".." {
            real = path::parent(real)
            if real == "/" { real = "" }
            continue
        }
        let next = real + "/" + part
        if !is_link(next)? {
            real = next
            continue
        }
        hops = hops + 1
        if hops > 40 { return Err(p + " has too many levels of symlinks") }
        if uid(next)? != 0 { links.push(next) }
        let target = fs::read_link(next)?
        if target.starts_with("/") { real = "" }
        push_parts(todo, target)
    }
    if real == "" { real = "/" }
    if links.is_empty() { return Ok(real) }

    // the directory a write would change: the path itself when it is one,
    // else the nearest parent that exists
    let dir = real
    while dir != "/" && !fs::is_dir(dir) { dir = path::parent(dir) }
    let holder = uid(dir)?
    let me = own_uid()?
    for link in links {
        let owner = uid(link)?
        if owner != me && owner != holder {
            return Err(link + " is a symlink of uid " + str(owner) + " that leads to " + dir + ", a directory of uid " + str(holder) + "; config-weave will not follow it to reach " + p + " (replace it with a real file or directory, or remove it)")
        }
    }
    Ok(real)
}

// Err when a path that resolve returned leads somewhere else by now. Run it
// after creating directories, right before the write.
fn still_real(real: string) -> Result[unit, string] {
    if resolve(real)? != real { return Err(real + " was replaced by a symlink while config-weave worked on it") }
    Ok(())
}
