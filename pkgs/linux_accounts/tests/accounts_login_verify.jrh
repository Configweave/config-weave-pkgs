use value
use fs

fn new_hash() -> string { "$6$cwnewsalt$rGg55zykwXj11TPD1fIAf7B0hYSzYsN43OR35q8s5kO44/fH8WMxDOLDp08N0Rj5huQmEY8gP7Y41WOIvPasq/" }
fn old_hash() -> string { "$6$cwoldsalt$6WuoAckJ/yW4meizOjdW.7nS4YDyL.Bilyc9CgqKoKPAZuncMU2.JRq.xLFfUtFF0ojeSiL7eFj6izqcro3iD0" }

fn entry(db: string, name: string) -> List[string] {
    for line in fs::read(db).unwrap_or("").split("\n") {
        let f = line.split(":")
        if f.get(0).unwrap_or("") == name { return f }
    }
    []
}

fn expect(db: string, name: string, i: int, want: string) -> Result[unit, string] {
    let have = entry(db, name).get(i).unwrap_or("(no entry)")
    if have != want { return Err(name + " in " + db + ", field " + str(i) + ": '" + have + "', expected '" + want + "'") }
    Ok(())
}

fn shadow(name: string, password: string, expires: string) -> Result[unit, string] {
    expect("/etc/shadow", name, 1, password)?
    expect("/etc/shadow", name, 7, expires)
}

fn members(group: string, want: List[string]) -> Result[unit, string] {
    let have = entry("/etc/group", group).get(3).unwrap_or("(no entry)").split(",").filter(|m| m != "")
    if have.len() != want.len() || want.any(|m| !have.contains(m)) {
        return Err(group + " has the members " + have.join(",") + ", expected " + want.join(","))
    }
    Ok(())
}

fn verify(facts: Value) -> Result[bool, string] {
    members("cwg1", ["cwnew", "cwadd", "cwexact", "cwquiet"])?
    members("cwg2", ["cwnew", "cwadd", "cwexact"])?
    members("cwg3", ["cwkeep", "cwadd", "cwquiet"])?
    members("cwlate", ["cwkeep"])?

    expect("/etc/passwd", "cwnew", 4, "Config Weave, test")?
    expect("/etc/passwd", "cwnew", 5, "/home/cwnew")?
    if fs::exists("/home/cwnew") { return Err("cwnew got a home directory") }
    shadow("cwnew", "!" + new_hash(), "22339")?
    shadow("cwopen", new_hash(), "")?
    if !fs::is_dir("/home/cwopen") { return Err("cwopen has no home directory") }
    if !entry("/etc/shadow", "cwnokey").get(1).unwrap_or("").starts_with("!") { return Err("cwnokey is not locked") }
    expect("/etc/shadow", "cwnokey", 7, "")?

    expect("/etc/passwd", "cwdrift", 4, "New name")?
    shadow("cwdrift", new_hash(), "22704")?
    expect("/etc/shadow", "cwnever", 7, "")?
    shadow("cwheld", "!" + new_hash(), "")?
    shadow("cwlock", "!" + old_hash(), "")?
    expect("/etc/shadow", "cwlock", 2, "12345")?
    shadow("cwunlock", old_hash(), "")?
    expect("/etc/shadow", "cwunlock", 2, "12345")?
    shadow("cwstar", "*", "")?
    expect("/etc/passwd", "cwentry", 5, "/srv/cwentry")?
    if fs::exists("/srv/cwentry") || !fs::is_dir("/home/cwentry") { return Err("cwentry's home directory was moved") }

    expect("/etc/passwd", "cwquiet", 4, "Quiet")?
    shadow("cwquiet", "!" + old_hash(), "22279")?
    if entry("/etc/passwd", "cwbad").len() > 0 { return Err("cwbad was created by a step that failed") }

    let commands = fs::read("/var/tmp/cw-commands")?
    if !commands.contains("chpasswd -e") || !commands.contains("usermod -L") { return Err("the commands were not recorded") }
    if commands.contains("$6$") { return Err("a password hash is on a command line") }
    Ok(true)
}
