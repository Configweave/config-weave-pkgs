use value
use fs
use shell

fn verify(facts: Value) -> Result[bool, string] {
    // files that no step may change, compared as bytes: some hold Latin-1
    for n in ["list", "tight", "space", "tabs", "quote", "escape", "not", "cont", "left", "lmix", "nul", "nulgone"] {
        let p = "/etc/sudoers.d/cw_" + n
        if !fs::is_file(p) { return Err(p + " missing") }
        if fs::read_bytes(p)? != fs::read_bytes("/srv/before/cw_" + n)? { return Err(p + " was changed") }
        if fs::exists("/etc/sudoers.d/cw^" + n) { return Err("/etc/sudoers.d/cw^" + n + " exists") }
    }
    // the dotted user's rule moved with its comment, and the other user has a file too
    if fs::read_bytes("/etc/sudoers.d/cw^latin")? != fs::read_bytes("/srv/before/cw_latin")? { return Err("cw^latin is not the old file") }
    if fs::read("/etc/sudoers.d/cw_latin")? != "cw_latin ALL=(ALL:ALL) ALL\n" { return Err("cw_latin holds " + fs::read("/etc/sudoers.d/cw_latin")?) }
    if fs::read("/etc/sudoers.d/cw^lmove")? != "cw.lmove ALL=(ALL:ALL) ALL\n" { return Err("cw^lmove holds " + fs::read("/etc/sudoers.d/cw^lmove")?) }
    for n in ["cw_lmove", "cw_lgone", "cw^lgone"] {
        if fs::exists("/etc/sudoers.d/" + n) { return Err("/etc/sudoers.d/" + n + " exists") }
    }
    let chk = shell::bash("visudo -c", Value::Null)?
    if !chk.success { return Err("visudo -c: " + chk.stdout + chk.stderr) }
    Ok(true)
}
