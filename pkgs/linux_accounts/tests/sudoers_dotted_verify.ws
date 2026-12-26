use value
use fs
use shell

fn rule(file: string, want: string) -> Result[unit, string] {
    let p = "/etc/sudoers.d/" + file
    if !fs::is_file(p) { return Err(p + " missing") }
    if fs::read(p)? != want { return Err(p + " holds " + fs::read(p)?) }
    let a = shell::bash("stat -c '%a %u %g' '" + p + "'", Value::Null)?.stdout.trim()
    if a != "440 0 0" { return Err(p + " is " + a) }
    Ok(())
}

fn verify(facts: Value) -> Result[bool, string] {
    let all = " ALL=(ALL:ALL) ALL\n"
    let id = " ALL=(ALL:ALL) /usr/bin/id\n"
    rule("cw^new", "cw.new ALL=(ALL:ALL) NOPASSWD: ALL\n")?
    rule("cw_new", "cw_new" + id)?
    rule("%cw^grp", "%cw.grp" + all)?
    rule("%cw_grp", "%cw_grp" + id)?
    rule("cw^moved", "cw.moved" + all)?
    rule("cw^both", "cw.both ALL=(ALL:ALL) NOPASSWD: ALL\n")?
    rule("cw_both", "cw_both" + id)?
    rule("cw^solo", "cw.solo" + all)?
    rule("cw_solo", "cw_solo" + all)?
    rule("cw_keep", "cw_keep" + all)?
    rule("cw_stay", "cw.stay" + all)?
    rule("cw_hand", "cw_hand" + all)?
    rule("cw_mix", "cw_mix" + all + "cw.mix" + all)?
    for n in ["cw_moved", "cw_gone", "cw^gone", "cw^keep", "cw^stay", "cw^mix"] {
        if fs::exists("/etc/sudoers.d/" + n) { return Err("/etc/sudoers.d/" + n + " exists") }
    }
    // sudo reads the file with '^' in its name
    let l = shell::bash("sudo -l -U cw.new", Value::Null)?
    if !l.stdout.contains("NOPASSWD: ALL") { return Err("sudo does not see the rule of cw.new: " + l.stdout + l.stderr) }
    let chk = shell::bash("visudo -c", Value::Null)?
    if !chk.success { return Err("visudo -c: " + chk.stdout + chk.stderr) }
    Ok(true)
}
