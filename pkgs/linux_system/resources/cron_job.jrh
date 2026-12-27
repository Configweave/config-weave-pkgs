use value
use fs
use path
use common
use shell
use log

// Prefer a cron.d reader over a BusyBox applet. Other packages can
// create the directory even when no reader is installed.
fn cron_backend() -> Result[string, string] {
    for lib in ["/usr/lib", "/lib"] {
        let generator = lib + "/systemd/system-generators/systemd-crontab-generator"
        if fs::is_file(generator) {
            let executable = shell::bash("test -x " + generator, Value::Null)?
            if executable.success { return Ok("cron.d") }
        }
    }
    let backend = "missing"
    for daemon in ["cron", "crond"] {
        let found = shell::bash("PATH=$PATH:/usr/sbin:/sbin; command -v " + daemon, Value::Null)?
        if !found.success { continue }
        let file = common::q(found.stdout.trim())
        let applet = shell::bash("test " + file + " -ef /bin/busybox || test " + file + " -ef /usr/bin/busybox", Value::Null)?
        if !applet.success { return Ok("cron.d") }
        backend = "busybox"
    }
    Ok(backend)
}

// cron reads only files whose names are
// letters, digits, underscores and hyphens (run-parts rules), so anything
// else is rejected rather than written and silently ignored; that also
// keeps the name from walking out of /etc/cron.d.
fn job_path(name: string) -> string { "/etc/cron.d/" + name }

fn validate_name(name: string) -> Result[unit, string] {
    if name == "" { return Err("missing 'name' parameter") }
    if !name.chars().all(|c| (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_' || c == '-') {
        return Err("invalid job name '" + name + "': cron.d only reads names made of letters, digits, '_' and '-'")
    }
    Ok(())
}

// schedule, user and command share one line of the crontab, so none may
// break it; a schedule and a user are single tokens apart from the
// schedule's own field separators.
fn validate_entry(params: Value) -> Result[unit, string] {
    let schedule = common::param_str(params, "schedule", "").trim()
    let command = common::param_str(params, "command", "")
    let user = common::param_str(params, "user", "root")
    if schedule == "" { return Err("missing 'schedule' parameter") }
    if command.trim() == "" { return Err("missing 'command' parameter") }
    common::one_line("schedule", schedule)?
    common::one_line("command", command)?
    common::one_line("user", user)?
    if user == "" || common::has_space(user) { return Err("invalid 'user' value '" + user + "'") }
    let fields = schedule.replace("\t", " ").split(" ").filter(|f| f != "")
    if schedule.starts_with("@") { if fields.len() != 1 { return Err("invalid schedule '" + schedule + "'") } }
    else if fields.len() != 5 { return Err("invalid schedule '" + schedule + "' (expected five fields or an @keyword)") }
    Ok(())
}

fn desired(params: Value, name: string, per_user: bool) -> string {
    let schedule = common::param_str(params, "schedule", "").trim()
    let user = if per_user { "" } else { common::param_str(params, "user", "root") + " " }
    let command = common::param_str(params, "command", "")
    "# config-weave: " + name + "\n" + schedule + " " + user + command
}

// A marker owns exactly the following job. Keep its position and collapse
// duplicates. Never consume a neighbouring comment or environment setting.
fn edit_table(text: string, name: string, entry: string) -> Result[string, string] {
    let lines = text.split("\n")
    let out = []
    let skip = false
    let found = false
    for i in 0..lines.len() {
        if skip {
            skip = false
            continue
        }
        if lines[i] != "# config-weave: " + name {
            out.push(lines[i])
            continue
        }
        let job = lines.get(i + 1).unwrap_or("").trim()
        if job == "" || job.starts_with("#") || job.replace("\t", " ").split(" ")[0].contains("=") {
            return Err("expected a job after crontab marker for " + name)
        }
        if !found && entry != "" { out.push(entry) }
        found = true
        skip = true
    }
    let updated = out.join("\n")
    if found || entry == "" { return Ok(updated) }
    let sep = if text == "" || text.ends_with("\n") { "" } else { "\n" }
    Ok(text + sep + entry + "\n")
}

// Use crontab for both reads and writes so BusyBox selects its own spool
// and notifies crond. Re-read at apply time under the resource lock.
fn user_table(params: Value, name: string, write: bool) -> Result[bool, string] {
    let user = common::param_str(params, "user", "root")
    common::one_line("user", user)?
    if user == "" || common::has_space(user) || user.contains("/") { return Err("invalid crontab user") }
    let entry = ""
    if common::want_present(params)? {
        validate_entry(params)?
        // An earlier step may make the user during apply.
        if !write && !shell::bash("id -u " + common::q(user) + " >/dev/null 2>&1", Value::Null)?.success {
            log::warn("user '" + user + "' does not exist")
            return Ok(true)
        }
        entry = desired(params, name, true)
    }
    let cmd = "crontab -u " + common::q(user)
    let listed = shell::bash(cmd + " -l", Value::Null)?
    let text = listed.stdout
    if !listed.success {
        if !listed.stderr.contains("No such file or directory") { return Err(common::cmd_err("list crontab", listed)) }
        text = ""
    }
    let updated = edit_table(text, name, entry)?
    if updated == text { return Ok(false) }
    if write {
        let result = shell::bash(cmd + " -", Value::Map(#{ "stdin": Value::String(updated) }))?
        if !result.success { return Err(common::cmd_err("install crontab", result)) }
    }
    Ok(true)
}

fn check(params: Value) -> Result[CheckResult, string] {
    let name = common::param_str(params, "name", "")
    validate_name(name)?
    let backend = cron_backend()?
    if backend == "busybox" {
        if user_table(params, name, false)? { return Ok(CheckResult::NotConfigured) }
        return Ok(CheckResult::AlreadyConfigured)
    }
    let p = job_path(name)
    if !common::want_present(params)? {
        if fs::exists(p) { return Ok(CheckResult::NotConfigured) }
        return Ok(CheckResult::AlreadyConfigured)
    }
    validate_entry(params)?
    // An earlier step may install cron during apply.
    if backend == "missing" { return Ok(CheckResult::NotConfigured) }
    if fs::is_file(p) && fs::read(p).unwrap_or("") == desired(params, name, false) + "\n" { Ok(CheckResult::AlreadyConfigured) } else { Ok(CheckResult::NotConfigured) }
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let name = common::param_str(params, "name", "")
    validate_name(name)?
    let backend = cron_backend()?
    if backend == "busybox" {
        user_table(params, name, true)?
        return Ok(ApplyResult::Success)
    }
    let p = job_path(name)
    if !common::want_present(params)? {
        if fs::exists(p) { fs::delete(p)? }
        return Ok(ApplyResult::Success)
    }
    validate_entry(params)?
    if backend == "missing" { return Err("cron_job requires cron, crond or systemd-cron to be installed") }
    fs::mkdir(path::parent(p))?
    common::write_atomic(p, desired(params, name, false) + "\n")?
    Ok(ApplyResult::Success)
}
