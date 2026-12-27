use value
use fs
use shell

fn sh(cmd: string) -> Result[string, string] {
    Ok(shell::bash(cmd, Value::Null)?.stdout.trim())
}

fn active(unit: string) -> Result[string, string] { sh("systemctl show -p ActiveState --value " + unit) }

// Every link to `unit` below /etc/systemd/system, dead ones too.
fn links(unit: string) -> Result[string, string] { sh("find /etc/systemd/system -type l -name " + unit) }

// Every failed expectation, so one run shows them all.
fn problems() -> Result[List[string], string] {
    let errs = []
    let d = "/etc/systemd/system/"
    for unit in ["cw-live.timer", "cw-live.socket", "cw-linked.timer"] {
        if fs::lexists(d + unit) { errs.push(unit + " still present") }
        if active(unit)? != "inactive" { errs.push(unit + " is " + active(unit)?) }
        if links(unit)? != "" { errs.push(unit + " left " + links(unit)?) }
    }
    if fs::exists("/run/cw-live.sock") && sh("ss -lx")?.contains("/run/cw-live.sock") { errs.push("cw-live.socket still listens") }
    if !fs::is_file("/opt/cw-linked.timer") { errs.push("the target of the linked unit was deleted") }

    // Only the override is gone: the vendor unit goes on as it was.
    if fs::lexists(d + "cw-over.timer") { errs.push("cw-over.timer still present") }
    if active("cw-over.timer")? != "active" { errs.push("the vendor unit behind cw-over.timer was stopped") }
    if sh("systemctl is-enabled cw-over.timer")? != "enabled" { errs.push("the vendor unit behind cw-over.timer was disabled") }

    // Only the alias is gone: the unit it names goes on.
    if fs::lexists(d + "cw-nick.timer") { errs.push("cw-nick.timer still present") }
    if active("cw-named.timer")? != "active" { errs.push("the unit behind the alias was stopped") }
    if sh("systemctl is-enabled cw-named.timer")? != "enabled" { errs.push("the unit behind the alias was disabled") }

    // The template and the slice still exist without the deleted file.
    if active("cw-tpl@a.timer")? != "active" { errs.push("cw-tpl@a.timer was stopped, although its template is there") }
    if sh("systemctl is-enabled cw-tpl@a.timer")? != "enabled" { errs.push("cw-tpl@a.timer was disabled, although its template is there") }
    if fs::lexists(d + "cw-room.slice") { errs.push("cw-room.slice still present") }
    if active("cw-inroom.service")? != "active" { errs.push("deleting cw-room.slice stopped the service in it") }

    // A file without a unit type is no unit, whatever systemctl makes of it.
    if fs::lexists(d + "cw-stray") { errs.push("cw-stray still present") }
    if active("cw-stray.service")? != "active" { errs.push("deleting the file cw-stray stopped cw-stray.service") }
    if sh("systemctl is-enabled cw-stray.service")? != "enabled" { errs.push("deleting the file cw-stray disabled cw-stray.service") }
    Ok(errs)
}

fn verify(facts: Value) -> Result[bool, string] {
    let errs = problems()?
    if !errs.is_empty() { return Err(errs.join("; ")) }
    Ok(true)
}
