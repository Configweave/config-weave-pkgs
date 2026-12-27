use value
use fs
use shell

fn sh(cmd: string) -> Result[string, string] {
    Ok(shell::bash(cmd, Value::Null)?.stdout.trim())
}

fn active(unit: string) -> Result[string, string] { sh("systemctl show -p ActiveState --value '" + unit + "'") }
fn enabled(unit: string) -> Result[string, string] { sh("systemctl is-enabled '" + unit + "'") }
fn pid(name: string) -> Result[string, string] { sh("systemctl show -p MainPID --value " + name + ".service") }
fn seeded(name: string) -> Result[string, string] { Ok(fs::read("/run/" + name + ".seeded")?.trim()) }
fn listens(p: string) -> Result[bool, string] { Ok(sh("ss -lx")?.contains(p)) }

// Every failed expectation, so one run shows them all.
fn problems() -> Result[List[string], string] {
    let errs = []
    let d = "/etc/systemd/system/"
    for unit in ["cw-new.timer", "cw-new.path", "cw-new.socket", "mnt-cw\\x2dnew.mount"] {
        if !fs::is_file(d + unit) { errs.push(unit + " missing") }
        if active(unit)? != "active" { errs.push(unit + " is " + active(unit)?) }
        if enabled(unit)? != "enabled" { errs.push(unit + " is " + enabled(unit)?) }
    }
    if !listens("/run/cw-new.sock")? { errs.push("cw-new.socket does not listen") }
    if sh("findmnt -n -o FSTYPE /mnt/cw-new")? != "tmpfs" { errs.push("/mnt/cw-new is not mounted") }

    // The changed units run with their new content.
    if !sh("systemctl show -p TimersCalendar --value cw-change.timer")?.contains("04:05:06") { errs.push("cw-change.timer has its old schedule") }
    if active("cw-change.timer")? != "active" { errs.push("cw-change.timer is " + active("cw-change.timer")?) }
    if !sh("findmnt -n -o OPTIONS /mnt/cw-change")?.contains("size=2048k") { errs.push("/mnt/cw-change has its old options") }
    if listens("/run/cw-old.sock")? { errs.push("cw-change.socket still listens on its old path") }
    if !listens("/run/cw-moved.sock")? { errs.push("cw-change.socket does not listen on its new path") }
    if active("cw-change.service")? != "active" { errs.push("the service of cw-change.socket is " + active("cw-change.service")?) }
    if pid("cw-change")? == seeded("cw-change")? { errs.push("the service of cw-change.socket kept its old socket") }
    if sh("systemctl show -p TasksMax --value cw-change.slice")? != "77" { errs.push("cw-change.slice was not reloaded") }
    if pid("cw-insliced")? != seeded("cw-insliced")? { errs.push("the change of cw-change.slice restarted a service in it") }

    if active("cw-stop.timer")? != "inactive" { errs.push("cw-stop.timer is " + active("cw-stop.timer")?) }
    if enabled("cw-stop.timer")? != "disabled" { errs.push("cw-stop.timer is " + enabled("cw-stop.timer")?) }
    if active("cw-tpl@a.timer")? != "active" { errs.push("cw-tpl@a.timer is " + active("cw-tpl@a.timer")?) }
    if enabled("cw-tpl@a.timer")? != "enabled" { errs.push("cw-tpl@a.timer is " + enabled("cw-tpl@a.timer")?) }

    for unit in ["cw-gone.timer", "cw-gone.socket", "cw-vendor.timer"] {
        if fs::lexists(d + unit) { errs.push(unit + " still present") }
        if active(unit)? != "inactive" { errs.push(unit + " is " + active(unit)?) }
        let left = sh("find /etc/systemd/system -type l -name " + unit)?
        if left != "" { errs.push(unit + " left " + left) }
    }
    if listens("/run/cw-gone.sock")? { errs.push("cw-gone.socket still listens") }
    if !fs::is_file("/usr/lib/systemd/system/cw-vendor.timer") { errs.push("the vendor unit cw-vendor.timer was deleted") }
    Ok(errs)
}

fn verify(facts: Value) -> Result[bool, string] {
    let errs = problems()?
    if !errs.is_empty() { return Err(errs.join("; ")) }
    Ok(true)
}
