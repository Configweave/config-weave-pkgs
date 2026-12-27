use value
use log
use fs
use path
use shell

// Helpers shared by linux_systemd's resources. Imported with `use common`;
// nothing here is package-external.

fn param_str(params: Value, key: string, fallback: string) -> string {
    if let Some(v) = params.get(key) { if let Some(s) = v.as_string() { return s } }
    fallback
}

fn param_bool(params: Value, key: string, fallback: bool) -> bool {
    if let Some(v) = params.get(key) { if let Some(b) = v.as_bool() { return b } }
    fallback
}

fn q(s: string) -> string { "'" + s.replace("'", "'\\''") + "'" }

fn want_present(params: Value) -> Result[bool, string] {
    let e = param_str(params, "ensure", "present")
    if e == "present" { return Ok(true) }
    if e == "absent" { return Ok(false) }
    Err("invalid 'ensure' value '" + e + "' (expected :present or :absent)")
}

// :unmanaged means "do not look at this aspect" — it is what lets one
// resource install a unit without also deciding whether it runs.
fn desired_state(params: Value) -> Result[string, string] {
    let s = param_str(params, "state", "unmanaged")
    if s == "running" || s == "stopped" || s == "unmanaged" { return Ok(s) }
    Err("invalid 'state' value '" + s + "' (expected :running, :stopped or :unmanaged)")
}

fn desired_enabled(params: Value) -> Result[string, string] {
    let e = param_str(params, "enabled", "unmanaged")
    if e == "enabled" || e == "disabled" || e == "unmanaged" { return Ok(e) }
    Err("invalid 'enabled' value '" + e + "' (expected :enabled, :disabled or :unmanaged)")
}

// A failed command's error: stderr, else stdout, always with the exit code.
fn cmd_err(what: string, out: CmdOutput) -> string {
    let text = if out.stderr.trim() != "" { out.stderr.trim() } else { out.stdout.trim() }
    let head = what + " failed (exit " + str(out.code) + ")"
    if text == "" { head } else { head + ": " + text }
}

fn run(what: string, cmd: string) -> Result[unit, string] {
    let out = shell::bash(cmd, Value::Null)?
    if !out.success { return Err(cmd_err(what, out)) }
    Ok(())
}

// A unit name, or one segment of a unit_file path: no '/', no leading '.'
// (which covers `.` and `..`), no leading '-' (systemctl would read an
// option), no whitespace, and no glob characters (systemctl matches unit
// patterns). '\' stays legal: systemd-escape writes `\x2d` into names.
fn require_segment(key: string, s: string) -> Result[unit, string] {
    if s == "" { return Err("'" + key + "' must not be empty or contain empty path segments") }
    if s.contains("/") { return Err("'" + key + "' must not contain '/': " + s) }
    if s.starts_with(".") { return Err("'" + key + "' must not start with '.': " + s) }
    if s.starts_with("-") { return Err("'" + key + "' must not start with '-': " + s) }
    if s.contains("\n") || s.contains("\r") { return Err("'" + key + "' must not contain line breaks") }
    for c in ["*", "?", "[", "]", " ", "\t"] {
        if s.contains(c) { return Err("'" + key + "' must not contain '" + c + "': " + s) }
    }
    Ok(())
}

// Whether a name ends in the suffix of a unit type that can have a unit
// file. systemctl reads any other name as a service: `nginx` is
// nginx.service. Scopes are left out: programs create them.
fn has_unit_type(name: string) -> bool {
    for t in ["service", "socket", "timer", "path", "mount", "automount", "swap", "target", "slice", "device"] {
        if name.ends_with("." + t) { return true }
    }
    false
}

fn has_systemctl() -> Result[bool, string] {
    Ok(shell::bash("command -v systemctl >/dev/null 2>&1", Value::Null)?.success)
}

// systemctl can read unit files without systemd, but starting, stopping and
// daemon-reload need it running as PID 1.
fn systemd_running() -> bool { fs::is_dir("/run/systemd/system") }

fn daemon_reload() -> Result[unit, string] { run("systemctl daemon-reload", "systemctl daemon-reload") }

// Whether systemd has seen a newer unit file or drop-in than the one it
// loaded. An error (a template, a name systemd rejects) counts as no.
fn needs_reload(unit: string) -> Result[bool, string] {
    let out = shell::bash("systemctl show -p NeedDaemonReload --value " + q(unit), Value::Null)?
    Ok(out.success && out.stdout.trim() == "yes")
}

// A file that cannot be read as text (gone, or not UTF-8) is simply not
// the wanted content.
fn has_content(p: string, body: string) -> bool {
    match fs::read(p) {
        Ok(s) => s == body,
        Err(e) => false,
    }
}

// Whether `p` is a link that ends at /dev/null, which is how systemd masks
// a unit or drop-in. Without a /dev (a chroot) only the link text can tell.
fn is_masked(p: string) -> Result[bool, string] {
    match fs::read_link(p) {
        Ok(target) => {
            if target == "/dev/null" { return Ok(true) }
            Ok(shell::bash("[ " + q(p) + " -ef /dev/null ]", Value::Null)?.success)
        },
        Err(e) => Ok(false),
    }
}

// Write a unit file, never through a link. A mask is somebody's decision, so
// it is an error. Any other link (an alias, `systemctl link`) is replaced by
// a rename, so its target stays as it is and the unit never goes missing.
fn write_unit(p: string, body: string) -> Result[unit, string] {
    if fs::read_link(p).is_err() { return fs::write(p, body) }
    if is_masked(p)? { return Err(p + " is masked (a link to /dev/null); unmask it, or remove the link, before writing it") }
    let tmp = path::join(path::parent(p), "." + path::filename(p) + ".cw-tmp")
    fs::write(tmp, body)?
    if let Err(e) = fs::move(tmp, p) {
        fs::delete(tmp).unwrap_or(())
        return Err(e)
    }
    Ok(())
}

fn mtime(p: string) -> int {
    match fs::metadata(p) {
        Ok(m) => {
            if let Some(v) = m.get("modified") { return v.as_int().unwrap_or(0) }
            0
        },
        Err(e) => 0,
    }
}

// `systemctl is-enabled` prints the unit file state; its exit code is 0 for
// static, alias, indirect, generated and transient units too, so only the
// text tells enabled from "nothing to enable". A unit it cannot find prints
// nothing on stdout.
fn enablement(unit: string) -> Result[string, string] {
    let out = shell::bash("systemctl is-enabled " + q(unit), Value::Null)?
    let state = out.stdout.trim().split("\n").get(0).unwrap_or("").trim()
    if state == "" { return Ok("not-found") }
    Ok(state)
}

fn is_on(state: string) -> bool { state == "enabled" || state == "enabled-runtime" }

// Whether the unit file state already satisfies `want`, or an error when no
// systemctl verb can get it there.
fn satisfies(unit: string, state: string, want: string) -> Result[bool, string] {
    if is_on(state) { return Ok(want == "enabled") }
    if state == "disabled" || state == "linked" || state == "linked-runtime" { return Ok(want == "disabled") }
    if want == "disabled" {
        // Nothing starts these at boot through enablement of their own.
        if state == "static" || state == "indirect" || state == "transient" || state == "masked" || state == "masked-runtime" || state == "not-found" { return Ok(true) }
        if state == "generated" { return Err(unit + " is generated by a systemd generator, so systemctl cannot disable it; mask it or change the generator's source") }
        if state == "alias" { return Err(unit + " is an alias; manage the unit it names") }
        return Err(unit + " has unit file state '" + state + "', which cannot be disabled")
    }
    if state == "static" { return Err(unit + " is static (no [Install] section), so it cannot be enabled; it runs when another unit pulls it in") }
    if state == "masked" || state == "masked-runtime" { return Err(unit + " is masked; unmask it before enabling") }
    if state == "not-found" { return Err(unit + " was not found; supply its unit file or install it first") }
    Err(unit + " has unit file state '" + state + "', which systemctl cannot enable")
}

// The same for check. Every step is checked before the first one is applied,
// so an earlier step can still install or unmask the unit; in apply a unit that
// is not there or masked is an error.
fn enabled_ok(unit: string, want: string) -> Result[bool, string] {
    let state = enablement(unit)?
    let ok = satisfies(unit, state, want)
    if want == "enabled" && (state == "not-found" || state == "masked" || state == "masked-runtime") {
        if let Err(why) = ok { log::warn(why) }
        return Ok(false)
    }
    ok
}

fn active(unit: string) -> Result[bool, string] {
    Ok(shell::bash("systemctl is-active --quiet " + q(unit), Value::Null)?.success)
}

// Not the opposite of `active`: a unit that is starting, waiting for its
// next automatic restart, or stopping is neither running nor stopped.
fn stopped(unit: string) -> Result[bool, string] {
    let out = shell::bash("systemctl show -p ActiveState --value " + q(unit), Value::Null)?
    let state = out.stdout.trim()
    for s in ["active", "activating", "reloading", "refreshing", "deactivating"] {
        if state == s { return Ok(false) }
    }
    Ok(true)
}

// The unit entered its active state before its unit file last changed,
// or systemd has not reloaded the file: either way it runs the old unit.
fn stale(unit: string, p: string) -> Result[bool, string] {
    if needs_reload(unit)? { return Ok(true) }
    let out = shell::bash("systemctl show -p ActiveEnterTimestamp --timestamp=unix --value " + q(unit), Value::Null)?
    let ts = out.stdout.trim()
    if !out.success || !ts.starts_with("@") { return Ok(false) }
    let started = 0
    for c in ts.replace("@", "").chars() {
        if c < '0' || c > '9' { break }
        started = started * 10 + (int(c) - int('0'))
    }
    Ok(mtime(p) > started)
}

fn systemctl(verb: string, unit: string) -> Result[unit, string] {
    run("systemctl " + verb + " " + unit, "systemctl " + verb + " " + q(unit))
}

// Disable a unit whose unit file state is `state`. Does nothing when no link
// enables it.
fn disable(unit: string, state: string) -> Result[unit, string] {
    if state == "enabled-runtime" { return systemctl("disable --runtime", unit) }
    if state == "enabled" { return systemctl("disable", unit) }
    Ok(())
}

// Enforce `enabled` (:enabled or :disabled) on a unit.
fn set_enabled(unit: string, want: string) -> Result[unit, string] {
    let state = enablement(unit)?
    if satisfies(unit, state, want)? { return Ok(()) }
    if want == "enabled" { systemctl("enable", unit) } else { disable(unit, state) }
}
