use value
use fs
use common

// This resource owns .service units only; `unit` covers timers, sockets and
// every other unit type. A trailing ".service" is accepted and not
// doubled.
fn unit_name(name: string) -> string {
    if name.ends_with(".service") { name } else { name + ".service" }
}

fn unit_path(name: string) -> string { "/etc/systemd/system/" + unit_name(name) }

fn prepare(params: Value) -> Result[string, string] {
    let name = common::param_str(params, "name", "")
    if name == "" { return Err("missing 'name' parameter") }
    common::require_segment("name", name)?
    if unit_name(name) == ".service" { return Err("'name' must name a service") }
    if !common::has_systemctl()? { return Err("systemctl is not available on this host") }
    if !common::systemd_running() { return Err("systemd is not running on this host") }
    Ok(name)
}

fn check(params: Value) -> Result[CheckResult, string] {
    let name = prepare(params)?
    let unit = unit_name(name)
    let p = unit_path(name)
    if !common::want_present(params)? {
        if fs::lexists(p) { return Ok(CheckResult::NotConfigured) }
        if !common::stopped(unit)? { return Ok(CheckResult::NotConfigured) }
        if common::is_on(common::enablement(unit)?) { return Ok(CheckResult::NotConfigured) }
        return Ok(CheckResult::AlreadyConfigured)
    }
    // An empty `unit` means "manage a unit that already exists" — which
    // includes vendor units under /lib, so the file under /etc is only
    // required when this resource is the one writing it.
    let body = common::param_str(params, "unit", "")
    if body != "" && !common::has_content(p, body) { return Ok(CheckResult::NotConfigured) }
    let en = common::desired_enabled(params)?
    if en != "unmanaged" && !common::satisfies(unit, common::enablement(unit)?, en)? {
        return Ok(CheckResult::NotConfigured)
    }
    let st = common::desired_state(params)?
    if st == "stopped" && !common::stopped(unit)? { return Ok(CheckResult::NotConfigured) }
    if st == "running" {
        if !common::active(unit)? { return Ok(CheckResult::NotConfigured) }
        if body != "" && common::stale(unit, p)? { return Ok(CheckResult::NotConfigured) }
    }
    Ok(CheckResult::AlreadyConfigured)
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let name = prepare(params)?
    let unit = unit_name(name)
    let p = unit_path(name)
    if !common::want_present(params)? {
        // Stop and disable while the unit file is still there — systemd
        // cannot resolve a unit it can no longer read.
        if !common::stopped(unit)? { common::systemctl("stop", unit)? }
        common::disable(unit, common::enablement(unit)?)?
        if fs::lexists(p) {
            fs::delete(p)?
            common::daemon_reload()?
        }
        return Ok(ApplyResult::Success)
    }
    let body = common::param_str(params, "unit", "")
    let changed = false
    if body != "" {
        if !common::has_content(p, body) {
            common::write_unit(p, body)?
            changed = true
        }
        // The unit must be re-read before enable/start act on the new file.
        if changed || common::needs_reload(unit)? { common::daemon_reload()? }
    }
    let en = common::desired_enabled(params)?
    if en != "unmanaged" { common::set_enabled(unit, en)? }
    let st = common::desired_state(params)?
    if st == "stopped" && !common::stopped(unit)? { common::systemctl("stop", unit)? }
    if st == "running" {
        if !common::active(unit)? {
            common::systemctl("start", unit)?
        } else if body != "" && (changed || common::stale(unit, p)?) {
            // Running from the unit as it was before the write.
            common::systemctl("try-restart", unit)?
        }
    }
    Ok(ApplyResult::Success)
}
