use value
use fs
use shell

fn attrs(p: string) -> Result[string, string] {
    Ok(shell::bash("stat -c '%a %u %g' '" + p + "'", Value::Null)?.stdout.trim())
}

fn verify(facts: Value) -> Result[bool, string] {
    for n in ["defaults", "third", "second", "include", "uid", "shared", "twin", "stay"] {
        let p = "/etc/sudoers.d/cw_" + n
        if !fs::is_file(p) { return Err(p + " missing") }
        if fs::read(p)? != fs::read("/srv/before/cw_" + n)? { return Err(p + " was changed: " + fs::read(p)?) }
        if attrs(p)? != "440 0 0" { return Err(p + " is " + attrs(p)?) }
        if fs::exists("/etc/sudoers.d/cw^" + n) { return Err("/etc/sudoers.d/cw^" + n + " exists") }
    }
    let moved = "/etc/sudoers.d/cw^note"
    if fs::read(moved)? != "cw.note ALL=(ALL:ALL) ALL\n" { return Err(moved + " holds " + fs::read(moved)?) }
    if attrs(moved)? != "440 0 0" { return Err(moved + " is " + attrs(moved)?) }
    for n in ["cw_note", "cw_drop", "cw^drop"] {
        if fs::exists("/etc/sudoers.d/" + n) { return Err("/etc/sudoers.d/" + n + " exists") }
    }
    let chk = shell::bash("visudo -c", Value::Null)?
    if !chk.success { return Err("visudo -c: " + chk.stdout + chk.stderr) }
    Ok(true)
}
