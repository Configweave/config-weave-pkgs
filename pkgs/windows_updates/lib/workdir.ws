// Where a package keeps the files it runs or writes logs to: installers it
// downloaded, scripts, response files. The packages that need it carry the
// same copy of this file: windows_installers, windows_updates,
// visual_studio and vsix.
//
// An elevated run uses config-weave under Program Files, where only
// administrators can create a file or directory, so everything in it was
// put there by an administrator. A run that is not elevated uses the
// account's own %LOCALAPPDATA%, since it can only act for that account.
use value
use acl
use env
use fs
use path
use registry

// Program Files comes from the registry, not from the environment, which an
// account can change for itself.
fn root() -> Result[string, string] {
    if !env::is_elevated() {
        let local = env::get("LOCALAPPDATA").unwrap_or("")
        if local == "" { return Err("LOCALAPPDATA is not set, so there is no directory for downloads and logs") }
        return Ok(path::join(local, "config-weave"))
    }
    if let Some(v) = registry::read("HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion", "ProgramFilesDir")? {
        if let Some(s) = v.as_string() { if s != "" { return Ok(path::join(s, "config-weave")) } }
    }
    Err("the registry names no Program Files directory (ProgramFilesDir)")
}

// The directory `sub`, created when it is missing. Every user can read it.
fn dir(sub: string) -> Result[string, string] {
    let d = path::join(root()?, sub)
    fs::mkdir(d)?
    Ok(d)
}

// Like dir, for files that can hold a secret: after an elevated run only
// SYSTEM and Administrators can read them.
fn private_dir(sub: string) -> Result[string, string] {
    let d = dir(sub)?
    if !env::is_elevated() { return Ok(d) }
    let entries: List[Value] = []
    for sid in ["S-1-5-18", "S-1-5-32-544"] {
        entries.push(Value::Map(#{
            "principal": Value::String(sid),
            "kind": Value::String("allow"),
            "rights": Value::List([Value::String("full_control")]),
            "inherit": Value::List([Value::String("container"), Value::String("object")])
        }))
    }
    let spec = Value::Map(#{ "protected": Value::Bool(true), "entries": Value::List(entries) })
    if !acl::diff(d, spec, Value::Null)?.is_empty() { acl::set(d, spec, Value::Null)? }
    Ok(d)
}
