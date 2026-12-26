// When an update step last ran, kept in the registry. The packages that need
// it carry the same copy of this file: windows_updates, windows_packages and
// windows_powershell.
//
// An elevated run records the time under HKLM, which only administrators can
// write. A run that is not elevated records it under HKCU, and that record
// counts only for runs of the same account that are not elevated.
use value
use env
use registry
use time

fn key(hive: string) -> string { hive + "\\SOFTWARE\\config-weave\\update-stamps" }

// Unix seconds, 0 when there is no record.
fn recorded(hive: string, name: string) -> Result[int, string] {
    if let Some(v) = registry::read(key(hive), name)? { return Ok(v.as_int().unwrap_or(0)) }
    Ok(0)
}

fn fresh(name: string, max_age_secs: int) -> Result[bool, string] {
    let last = recorded("HKLM", name)?
    if !env::is_elevated() {
        let own = recorded("HKCU", name)?
        if own > last { last = own }
    }
    Ok(last > 0 && time::now_millis() / 1000 - last <= max_age_secs)
}

fn touch(name: string) -> Result[unit, string] {
    let k = key(if env::is_elevated() { "HKLM" } else { "HKCU" })
    registry::create_key(k)?
    registry::write(k, name, Value::Int(time::now_millis() / 1000), "qword")
}
