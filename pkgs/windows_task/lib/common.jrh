// Helpers every windows_task script shares: param access, the names of tasks
// and folders, and running PowerShell with the values kept out of its text.
use value
use json
use regex
use shell

fn param_str(params: Value, key: string, fallback: string) -> string {
    if let Some(v) = params.get(key) { if let Some(s) = v.as_string() { return s } }
    fallback
}

fn has(params: Value, key: string) -> bool {
    if let Some(v) = params.get(key) { return !v.is_null() }
    false
}

fn get_str(m: Value, key: string) -> string { param_str(m, key, "") }

fn get_bool(m: Value, key: string) -> bool {
    if let Some(v) = m.get(key) { if let Some(b) = v.as_bool() { return b } }
    false
}

fn get_strings(m: Value, key: string) -> List[string] {
    let out: List[string] = []
    if let Some(v) = m.get(key) {
        if let Some(items) = v.as_list() {
            for item in items { if let Some(s) = item.as_string() { out.push(s) } }
        }
    }
    out
}

fn want_present(params: Value) -> Result[bool, string] {
    let e = param_str(params, "ensure", "present")
    if e == "present" { return Ok(true) }
    if e == "absent" { return Ok(false) }
    Err("invalid 'ensure' value '" + e + "' (expected :present or :absent)")
}

fn single_line(label: string, value: string) -> Result[unit, string] {
    if value.contains("\n") || value.contains("\r") { return Err("'" + label + "' must not contain a line break") }
    Ok(())
}

// One name in the task tree. Task Scheduler keeps tasks and folders as files
// and directories, so the rules are those of a file name.
fn segment(label: string, s: string) -> Result[unit, string] {
    if s == "" || s == "." || s == ".." { return Err("'" + label + "' holds an empty name, '.' or '..'") }
    if regex::is_match("[\\\\/:*?\"<>|\\x00-\\x1f]", s) {
        return Err("'" + label + "' must not contain any of \\ / : * ? \" < > | or a control character in a name, got '" + s + "'")
    }
    if s.trim() != s || s.ends_with(".") { return Err("'" + label + "' must not hold a name that starts or ends with a space or ends with '.', got '" + s + "'") }
    Ok(())
}

// A folder of the task tree, as Task Scheduler spells it: "\" for the root,
// otherwise "\A\B" without a trailing backslash.
fn folder_path(params: Value, key: string) -> Result[string, string] {
    let p = param_str(params, key, "\\")
    if !p.starts_with("\\") { return Err("'" + key + "' must start with '\\', got '" + p + "'") }
    if p == "\\" { return Ok(p) }
    let path = if p.ends_with("\\") { p.slice(0, p.len() - 1) } else { p }
    for s in path.slice(1, path.len()).split("\\") { segment(key, s)? }
    Ok(path)
}

// Many tools report failures on stdout, so the error carries stderr, falls
// back to stdout, and always names the exit code.
fn failure(what: string, out: CmdOutput) -> string {
    let detail = out.stderr.trim()
    if detail == "" { detail = out.stdout.trim() }
    if detail == "" { return what + " failed (exit " + str(out.code) + ")" }
    what + " failed (exit " + str(out.code) + "): " + detail
}

// Runs `script`, which reads the wanted state as $spec and the password only
// as $env:CW_PASSWORD, so neither is in the script text, on a command line or
// in an error message. An error is reported as its message alone, since
// PowerShell 5.1 would otherwise print the source line with it.
fn ps(what: string, script: string, spec: Value, password: string) -> Result[string, string] {
    let vars: Map[string, Value] = #{ "CW_SPEC": Value::String(json::to_string(spec)), "CW_PASSWORD": Value::String(password) }
    let text = "$ErrorActionPreference = 'Stop'\n$ProgressPreference = 'SilentlyContinue'\n" +
        "try {{ [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false }} catch {{ }}\n" +
        "try {{\n$spec = ConvertFrom-Json $env:CW_SPEC\n" + script +
        "exit 0\n}} catch {{ [Console]::Error.WriteLine($_.Exception.Message); exit 1 }}\n"
    let out = shell::powershell(text, Value::Map(#{ "env": Value::Map(vars), "timeout": Value::Int(600) }))?
    if !out.success { return Err(failure(what, out)) }
    Ok(out.stdout.trim())
}
