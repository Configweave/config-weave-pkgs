use value
use json
use log
use registry
use common
use spec
use scheduler

// Where the last pushed password_revision is recorded, one value for each
// task. Windows does not give a stored password back, so the revision is
// what check compares.
fn revision_key() -> string { "HKLM\\SOFTWARE\\ConfigWeave\\windows_task" }

fn task_name(params: Value) -> Result[string, string] {
    let name = common::param_str(params, "name", "")
    if name == "" { return Err("missing 'name' parameter") }
    common::segment("name", name)?
    Ok(name)
}

fn full_path(params: Value) -> Result[string, string] {
    let folder = common::folder_path(params, "folder")?
    Ok((if folder == "\\" { "" } else { folder }) + "\\" + task_name(params)?)
}

fn recorded_revision(path: string) -> Result[string, string] {
    if let Some(v) = registry::read(revision_key(), path)? { return Ok(v.as_string().unwrap_or("")) }
    Ok("")
}

fn run_level(params: Value) -> Result[int, string] {
    let s = common::param_str(params, "run_level", "unmanaged")
    if s == "unmanaged" { return Ok(-1) }
    if s == "limited" { return Ok(0) }
    if s == "highest" { return Ok(1) }
    Err("invalid 'run_level' value '" + s + "' (expected :limited, :highest or :unmanaged)")
}

// The wanted state as $spec. The password is not in it.
fn wanted(params: Value) -> Result[Value, string] {
    let path = full_path(params)?
    let user = common::param_str(params, "user", "").trim()
    let password = common::param_str(params, "password", "")
    let logon = common::param_str(params, "logon_type", "auto")
    let revision = common::param_str(params, "password_revision", "")
    common::single_line("user", user)?
    if !["auto", "password", "s4u", "interactive"].contains(logon) {
        return Err("invalid 'logon_type' value '" + logon + "' (expected :auto, :password, :s4u or :interactive)")
    }
    if user == "" && (password != "" || revision != "" || logon != "auto") {
        return Err("'password', 'password_revision' and 'logon_type' need 'user', the account they belong to")
    }
    if password != "" && logon == "interactive" { return Err("logon_type = :interactive takes no 'password'") }
    if revision != "" && (logon == "s4u" || logon == "interactive") {
        return Err("logon_type = :" + logon + " takes no 'password_revision', since Windows stores no password for it")
    }
    if password == "" && logon == "password" && !user.ends_with("$") { return Err("logon_type = :password needs 'password'") }
    Ok(Value::Map(#{
        "name": Value::String(task_name(params)?),
        "folder": Value::String(common::folder_path(params, "folder")?),
        "description": Value::String(common::param_str(params, "description", "").replace("\r\n", "\n")),
        "user": Value::String(user),
        "logon_type": Value::String(logon),
        "run_level": Value::Int(run_level(params)?),
        "revision_stale": Value::Bool(revision != "" && recorded_revision(path)? != revision),
        "triggers": spec::triggers(params)?,
        "actions": spec::actions(params)?,
        "settings": spec::settings(params)?,
        "idle_settings": spec::idle_settings(params)
    }))
}

fn identity(params: Value) -> Result[Value, string] {
    Ok(Value::Map(#{
        "name": Value::String(task_name(params)?),
        "folder": Value::String(common::folder_path(params, "folder")?)
    }))
}

fn plan_script() -> string {
    scheduler::tree() + scheduler::accounts() + scheduler::lsa_type() + scheduler::definition() + scheduler::plan()
}

// Binds $task, or $null when there is none.
fn find_script() -> string {
    scheduler::tree() +
    "$task = $null\n" +
    "$folder = Get-CwFolder $spec.folder\n" +
    "if ($null -ne $folder) {{ try {{ $task = $folder.GetTask($spec.name) }} catch {{ if (-not (Test-CwNotFound $_)) {{ throw }} }} }}\n"
}

fn check(params: Value) -> Result[CheckResult, string] {
    let path = full_path(params)?
    if !common::want_present(params)? {
        let found = common::ps("reading the task " + path, find_script() + "if ($null -ne $task) {{ 'found' }}\n", identity(params)?, "")?
        if found == "found" || recorded_revision(path)? != "" { return Ok(CheckResult::NotConfigured) }
        return Ok(CheckResult::AlreadyConfigured)
    }
    let want = wanted(params)?
    let out = json::parse(common::ps("reading the task " + path, plan_script() +
        "ConvertTo-Json -Compress @{{ exists = ($null -ne $task); drift = @($drift); unknown = @($unknown) }}\n",
        want, common::param_str(params, "password", ""))?)?
    let unknown = common::get_strings(out, "unknown")
    if !unknown.is_empty() {
        // An earlier step of this run may create the account.
        log::warn("task " + path + ": cannot resolve the account " + unknown.join(", "))
        return Ok(CheckResult::NotConfigured)
    }
    if !common::get_bool(out, "exists") { return Ok(CheckResult::NotConfigured) }
    let drift = common::get_strings(out, "drift")
    if drift.is_empty() { return Ok(CheckResult::AlreadyConfigured) }
    log::info("task " + path + " differs in: " + drift.join(", "))
    Ok(CheckResult::NotConfigured)
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let path = full_path(params)?
    if !common::want_present(params)? {
        // Deleting a task does not end the program it started, so stop first.
        common::ps("removing the task " + path, find_script() +
            "if ($null -ne $task) {{ $task.Stop(0); $folder.DeleteTask($spec.name, 0) }}\n", identity(params)?, "")?
        if recorded_revision(path)? != "" { registry::delete_value(revision_key(), path)? }
        return Ok(ApplyResult::Success)
    }
    common::ps("registering the task " + path, plan_script() + scheduler::register(), wanted(params)?, common::param_str(params, "password", ""))?
    let revision = common::param_str(params, "password_revision", "")
    if revision != "" { registry::write(revision_key(), path, Value::String(revision), "sz")? }
    Ok(ApplyResult::Success)
}
