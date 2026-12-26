use value
use fs
use shell
use common

// Any unit type, with its file, enablement, runtime state and mask.

fn unit_path(unit: string) -> string { "/etc/systemd/system/" + unit }

// Scopes are left out: programs create them, and they have no unit file.
fn validate_name(unit: string) -> Result[unit, string] {
    if unit == "" { return Err("missing 'name' parameter") }
    common::require_segment("name", unit)?
    for t in ["service", "socket", "timer", "path", "mount", "automount", "swap", "target", "slice", "device"] {
        if unit.ends_with("." + t) { return Ok(()) }
    }
    Err("'name' must end in a unit type (.service, .socket, .timer, .path, .mount, .automount, .swap, .target, .slice or .device): " + unit)
}

fn desired_masked(params: Value) -> Result[string, string] {
    let m = common::param_str(params, "masked", "unmanaged")
    if m == "masked" || m == "unmasked" || m == "unmanaged" { return Ok(m) }
    Err("invalid 'masked' value '" + m + "' (expected :masked, :unmasked or :unmanaged)")
}

fn prepare(params: Value) -> Result[string, string] {
    let unit = common::param_str(params, "name", "")
    validate_name(unit)?
    if common::want_present(params)? && desired_masked(params)? == "masked" {
        if common::param_str(params, "content", "") != "" { return Err("masked = :masked cannot be combined with `content`: the mask takes the place of the unit file") }
        if common::desired_enabled(params)? == "enabled" { return Err("masked = :masked cannot be combined with enabled = :enabled") }
        if common::desired_state(params)? == "running" { return Err("masked = :masked cannot be combined with state = :running") }
    }
    if !common::has_systemctl()? { return Err("systemctl is not available on this host") }
    if !common::systemd_running() { return Err("systemd is not running on this host") }
    Ok(unit)
}

fn is_mask_state(state: string) -> bool { state == "masked" || state == "masked-runtime" }

// daemon-reload is all that a changed target, slice or device needs. A
// restart would stop every unit in a slice.
fn restarts(unit: string) -> bool {
    !(unit.ends_with(".target") || unit.ends_with(".slice") || unit.ends_with(".device"))
}

fn outdated(unit: string) -> Result[bool, string] {
    if restarts(unit) { common::stale(unit, unit_path(unit)) } else { common::needs_reload(unit) }
}

fn show(prop: string, unit: string) -> Result[string, string] {
    Ok(shell::bash("systemctl show -p " + prop + " --value " + common::q(unit), Value::Null)?.stdout.trim())
}

// systemd refuses to start a socket while the service it triggers runs, so
// that service is stopped for the restart and started again. With
// Accept=yes each connection has a service of its own, which can go on.
fn restart_socket(unit: string) -> Result[unit, string] {
    if show("Accept", unit)? == "yes" { return common::systemctl("restart", unit) }
    let services = []
    for s in show("Triggers", unit)?.split(" ") {
        if s != "" && !common::stopped(s)? { services.push(s) }
    }
    // The socket first, or a new connection starts the service again.
    common::systemctl("stop", unit)?
    for s in services { common::systemctl("stop", s)? }
    common::systemctl("start", unit)?
    for s in services { common::systemctl("start", s)? }
    Ok(())
}

fn restart(unit: string) -> Result[unit, string] {
    if !restarts(unit) { return Ok(()) }
    if unit.ends_with(".socket") { return restart_socket(unit) }
    common::systemctl("try-restart", unit)
}

fn mask(unit: string, params: Value) -> Result[unit, string] {
    let p = unit_path(unit)
    let state = common::enablement(unit)?
    // systemctl cannot put the mask where the unit file is.
    if state != "masked" && fs::lexists(p) {
        return Err(unit + " cannot be masked, because " + p + " exists; a unit with its file there is switched off with ensure = :absent, or with state = :stopped and enabled = :disabled")
    }
    if common::desired_state(params)? == "stopped" && !common::stopped(unit)? { common::systemctl("stop", unit)? }
    if common::desired_enabled(params)? == "disabled" { common::disable(unit, state)? }
    if state != "masked" { common::systemctl("mask", unit)? }
    Ok(())
}

// A mask can be in /etc, in /run (`mask --runtime`), or in both.
fn unmask(unit: string) -> Result[unit, string] {
    if common::enablement(unit)? == "masked" { common::systemctl("unmask", unit)? }
    if common::enablement(unit)? == "masked-runtime" { common::systemctl("unmask --runtime", unit)? }
    Ok(())
}

fn remove(unit: string) -> Result[unit, string] {
    let p = unit_path(unit)
    // Without its mask, a vendor unit can still be enabled.
    if common::is_masked(p)? {
        fs::delete(p)?
        common::daemon_reload()?
    }
    // Stop and disable while systemd can still read the unit file.
    if !common::stopped(unit)? { common::systemctl("stop", unit)? }
    common::disable(unit, common::enablement(unit)?)?
    // `disable` deletes the link of a linked unit itself.
    if fs::lexists(p) {
        fs::delete(p)?
        common::daemon_reload()?
    }
    Ok(())
}

fn check(params: Value) -> Result[CheckResult, string] {
    let unit = prepare(params)?
    let p = unit_path(unit)
    if !common::want_present(params)? {
        if fs::lexists(p) || !common::stopped(unit)? || common::is_on(common::enablement(unit)?) { return Ok(CheckResult::NotConfigured) }
        return Ok(CheckResult::AlreadyConfigured)
    }
    let st = common::desired_state(params)?
    let masked = desired_masked(params)?
    if st == "stopped" && !common::stopped(unit)? { return Ok(CheckResult::NotConfigured) }
    // A masked unit is off at boot, so :disabled holds too.
    if masked == "masked" {
        if common::enablement(unit)? == "masked" { return Ok(CheckResult::AlreadyConfigured) }
        return Ok(CheckResult::NotConfigured)
    }
    let body = common::param_str(params, "content", "")
    if body != "" && !common::has_content(p, body) { return Ok(CheckResult::NotConfigured) }
    if masked == "unmasked" && is_mask_state(common::enablement(unit)?) { return Ok(CheckResult::NotConfigured) }
    let en = common::desired_enabled(params)?
    if en != "unmanaged" && !common::satisfies(unit, common::enablement(unit)?, en)? { return Ok(CheckResult::NotConfigured) }
    if st == "running" {
        if !common::active(unit)? { return Ok(CheckResult::NotConfigured) }
        if body != "" && outdated(unit)? { return Ok(CheckResult::NotConfigured) }
    }
    Ok(CheckResult::AlreadyConfigured)
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let unit = prepare(params)?
    let p = unit_path(unit)
    if !common::want_present(params)? {
        remove(unit)?
        return Ok(ApplyResult::Success)
    }
    let masked = desired_masked(params)?
    if masked == "masked" {
        mask(unit, params)?
        return Ok(ApplyResult::Success)
    }
    if masked == "unmasked" { unmask(unit)? }
    let body = common::param_str(params, "content", "")
    let changed = false
    if body != "" {
        if !common::has_content(p, body) {
            common::write_unit(p, body)?
            changed = true
        }
        // systemd must read the new file before enable and start act on it.
        if changed || common::needs_reload(unit)? { common::daemon_reload()? }
    }
    if masked == "unmasked" && is_mask_state(common::enablement(unit)?) {
        return Err(unit + " is still masked, by a file outside /etc and /run; supply `content` to override it")
    }
    let en = common::desired_enabled(params)?
    if en != "unmanaged" { common::set_enabled(unit, en)? }
    let st = common::desired_state(params)?
    if st == "stopped" && !common::stopped(unit)? { common::systemctl("stop", unit)? }
    if st == "running" {
        if !common::active(unit)? {
            common::systemctl("start", unit)?
        } else if body != "" && (changed || outdated(unit)?) {
            restart(unit)?
        }
    }
    Ok(ApplyResult::Success)
}
