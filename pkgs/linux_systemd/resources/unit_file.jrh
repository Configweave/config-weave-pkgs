use value
use fs
use path
use common

fn unit_path(name: string) -> string { "/etc/systemd/system/" + name }

// A unit file, or a file inside a drop-in or .wants directory
// (`foo.service.d/override.conf`): relative, every segment a plain name.
fn validate(name: string) -> Result[unit, string] {
    if name == "" { return Err("missing 'name' parameter") }
    for seg in name.split("/") { common::require_segment("name", seg)? }
    Ok(())
}

// The unit a file belongs to: itself, or the unit whose `.d`, `.wants`,
// `.requires` or `.upholds` directory holds it.
fn owning_unit(name: string) -> string {
    let first = name.split("/").get(0).unwrap_or("")
    if !name.contains("/") { return first }
    for suffix in [".d", ".wants", ".requires", ".upholds"] {
        if first.ends_with(suffix) { return first.replace(suffix, "") }
    }
    first
}

// daemon-reload needs systemd running; without it there is nothing to
// reload, and the file is read at the next boot.
fn reloading(params: Value) -> Result[bool, string] {
    if !common::param_bool(params, "daemon_reload", false) { return Ok(false) }
    Ok(common::has_systemctl()? && common::systemd_running())
}

// Whether deleting the file leaves no unit of that name. A drop-in or a
// file without a unit type is no unit, a mask hides one, an alias link only
// names another one, and slices and devices exist without a file. The same
// file in another directory of systemd takes over, and so does the template
// of an instance.
fn takes_unit_away(name: string, p: string) -> Result[bool, string] {
    if name.contains("/") || !common::has_unit_type(name) { return Ok(false) }
    if name.ends_with(".slice") || name.ends_with(".device") { return Ok(false) }
    if !fs::lexists(p) || common::is_masked(p)? { return Ok(false) }
    if let Ok(target) = fs::read_link(p) {
        if path::filename(target) != name { return Ok(false) }
    }
    let dirs = ["/run/systemd/system", "/run/systemd/transient", "/run/systemd/generator.early", "/run/systemd/generator", "/run/systemd/generator.late", "/usr/local/lib/systemd/system", "/usr/lib/systemd/system", "/lib/systemd/system"]
    for dir in dirs {
        if fs::exists(dir + "/" + name) { return Ok(false) }
    }
    let at = name.split("@")
    if at.len() > 1 {
        let parts = name.split(".")
        let template = at.get(0).unwrap_or("") + "@." + parts.get(parts.len() - 1).unwrap_or("")
        if template != name {
            dirs.push("/etc/systemd/system")
            for dir in dirs {
                if fs::exists(dir + "/" + template) { return Ok(false) }
            }
        }
    }
    Ok(true)
}

// Once its file is gone, systemd cannot disable a unit and its links in the
// .wants directories are dead. `systemctl disable` also works without a
// running systemd, for example in a chroot.
fn stop_and_disable(unit: string) -> Result[unit, string] {
    if !common::has_systemctl()? { return Ok(()) }
    if common::systemd_running() && !common::stopped(unit)? { common::systemctl("stop", unit)? }
    common::disable(unit, common::enablement(unit)?)
}

// `content` is optional only for :absent.
fn content(params: Value) -> Result[string, string] {
    let c = common::param_str(params, "content", "")
    if c == "" { return Err("'content' is required when ensure = :present") }
    Ok(c)
}

fn check(params: Value) -> Result[CheckResult, string] {
    let name = common::param_str(params, "name", "")
    validate(name)?
    let p = unit_path(name)
    if !common::want_present(params)? {
        if fs::lexists(p) { Ok(CheckResult::NotConfigured) } else { Ok(CheckResult::AlreadyConfigured) }
    } else {
        if !common::has_content(p, content(params)?) { return Ok(CheckResult::NotConfigured) }
        if reloading(params)? && common::needs_reload(owning_unit(name))? { return Ok(CheckResult::NotConfigured) }
        Ok(CheckResult::AlreadyConfigured)
    }
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let name = common::param_str(params, "name", "")
    validate(name)?
    let p = unit_path(name)
    if !common::want_present(params)? {
        if takes_unit_away(name, p)? { stop_and_disable(name)? }
        // `disable` deletes the link of a linked unit itself.
        if fs::lexists(p) { fs::delete(p)? }
        // An emptied drop-in directory goes too.
        if name.contains("/") {
            let dir = path::parent(p)
            if fs::is_dir(dir) && fs::list_dir(dir)?.is_empty() { fs::delete_dir(dir)? }
        }
        if reloading(params)? { common::daemon_reload()? }
        return Ok(ApplyResult::Success)
    }
    let body = content(params)?
    if !common::has_content(p, body) {
        fs::mkdir(path::parent(p))?
        common::write_unit(p, body)?
    }
    if reloading(params)? { common::daemon_reload()? }
    Ok(ApplyResult::Success)
}
