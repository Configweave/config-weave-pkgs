// Helpers both windows_environment scripts share: params, where a scope's
// variables are stored, reading and writing one, and telling running
// programs about a change.
use value
use shell
use regex
use registry
use acl
use log

// The most characters Windows takes in one environment variable.
fn max_length() -> int { 32767 }

fn param_str(params: Value, key: string, fallback: string) -> string {
    if let Some(v) = params.get(key) { if let Some(s) = v.as_string() { return s } }
    fallback
}

fn want_present(params: Value) -> Result[bool, string] {
    let e = param_str(params, "ensure", "present")
    if e == "present" { return Ok(true) }
    if e == "absent" { return Ok(false) }
    Err("invalid 'ensure' value '" + e + "' (expected :present or :absent)")
}

fn get_str(m: Value, key: string) -> string {
    if let Some(v) = m.get(key) { if let Some(s) = v.as_string() { return s } }
    ""
}

// The registry key that holds the variables of the step's scope.
//
// Another user's variables are reachable only while their registry hive is
// loaded. An unloaded hive is an error, not "no variables": loading
// NTUSER.DAT here could collide with the user signing in, and Windows then
// gives them a temporary profile.
fn environment_key(params: Value) -> Result[string, string] {
    let scope = param_str(params, "scope", "machine")
    let user = param_str(params, "user", "").trim()
    if scope == "machine" {
        if user != "" { return Err("'user' is only used with scope = :user") }
        return Ok("HKLM\\SYSTEM\\CurrentControlSet\\Control\\Session Manager\\Environment")
    }
    if scope != "user" { return Err("invalid 'scope' value '" + scope + "' (expected :machine or :user)") }
    if user == "" { return Ok("HKCU\\Environment") }
    let sid = get_str(acl::lookup(user)?, "sid")
    if sid == "" { return Err("cannot resolve the account '" + user + "'") }
    if !registry::key_exists("HKU\\" + sid)? {
        return Err("the registry hive of '" + user + "' (" + sid + ") is not loaded, so their variables cannot be read or changed. It is loaded while the user is signed in or a service runs as them")
    }
    Ok("HKU\\" + sid + "\\Environment")
}

// The variable as `{kind, data}`, unexpanded, or None when it is absent.
fn read(key: string, name: string) -> Result[Option[Value], string] {
    registry::read_typed(key, name, Value::Null)
}

// Whether the text holds a %NAME% reference, which Windows expands only in
// a REG_EXPAND_SZ value.
fn has_reference(text: string) -> bool {
    regex::is_match("%[^%;]+%", text)
}

fn check_length(name: string, text: string) -> Result[unit, string] {
    if text.len() > max_length() {
        return Err(name + " would be " + str(text.len()) + " characters long, and Windows takes at most " + str(max_length()))
    }
    Ok(())
}

// Sends WM_SETTINGCHANGE for "Environment" to every top-level window of the
// session config-weave runs in, as the Windows settings dialog does. The
// variable is stored by then, so a failure is a warning: a failed step would
// find nothing left to do on the next run.
fn notify() {
    let script =
        "$ErrorActionPreference = 'Stop'\n" +
        "Add-Type -Namespace CwEnv -Name Native -MemberDefinition '[DllImport(\"user32.dll\", CharSet = CharSet.Unicode, SetLastError = true)] public static extern IntPtr SendMessageTimeoutW(IntPtr window, uint message, UIntPtr wparam, string lparam, uint flags, uint timeout, out UIntPtr result);'\n" +
        "$result = [UIntPtr]::Zero\n" +
        // HWND_BROADCAST, WM_SETTINGCHANGE, SMTO_ABORTIFHUNG, one second for
        // each window. The return value says only whether a window timed out.
        "[void][CwEnv.Native]::SendMessageTimeoutW([IntPtr]0xffff, 0x1A, [UIntPtr]::Zero, 'Environment', 2, 1000, [ref]$result)\n"
    match shell::powershell(script, Value::Map(#{ "timeout": Value::Int(120) })) {
        Ok(out) => {
            if !out.success { log::warn("could not tell running programs about the change: " + out.stderr.trim()) }
        }
        Err(e) => { log::warn("could not tell running programs about the change: " + e) }
    }
}
