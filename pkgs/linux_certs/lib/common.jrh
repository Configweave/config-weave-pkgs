use value

// Helpers for linux_certs' resources. Imported with `use common`; nothing
// here is package-external.

fn param_str(params: Value, key: string, fallback: string) -> string {
    if let Some(v) = params.get(key) { if let Some(s) = v.as_string() { return s } }
    fallback
}

fn q(s: string) -> string { "'" + s.replace("'", "'\\''") + "'" }

fn want_present(params: Value) -> Result[bool, string] {
    let e = param_str(params, "ensure", "present")
    if e == "present" { return Ok(true) }
    if e == "absent" { return Ok(false) }
    Err("invalid 'ensure' value '" + e + "' (expected :present or :absent)")
}

// A failed command's error: stderr, else stdout, always with the exit code.
fn cmd_err(what: string, out: CmdOutput) -> string {
    let text = if out.stderr.trim() != "" { out.stderr.trim() } else { out.stdout.trim() }
    let head = what + " failed (exit " + str(out.code) + ")"
    if text == "" { head } else { head + ": " + text }
}

// A basename joined onto a system directory: no '/', no '..', nothing
// hidden or option-like.
fn file_name(key: string, v: string) -> Result[unit, string] {
    if v == "" { return Err("missing '" + key + "' parameter") }
    if v.starts_with(".") || v.starts_with("-") || !v.chars().all(|c| (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_' || c == '-' || c == '.') {
        return Err("invalid '" + key + "' '" + v + "': use letters, digits and '_', '-', '.', not starting with '.' or '-'")
    }
    Ok(())
}

fn param_int(params: Value, key: string, fallback: int) -> int {
    if let Some(v) = params.get(key) { if let Some(i) = v.as_int() { return i } }
    fallback
}

fn param_bool(params: Value, key: string, fallback: bool) -> bool {
    if let Some(v) = params.get(key) { if let Some(b) = v.as_bool() { return b } }
    fallback
}

fn param_list(params: Value, key: string) -> Result[List[string], string] {
    let out: List[string] = []
    if let Some(v) = params.get(key) {
        if let Some(l) = v.as_list() {
            for item in l {
                if let Some(s) = item.as_string() { out.push(s) } else { return Err("every item of '" + key + "' must be a string") }
            }
        }
    }
    Ok(out)
}

// A path param: absolute, and free of `..` segments so it cannot walk out
// of the tree it names.
fn param_path(params: Value, key: string) -> Result[string, string] {
    let p = param_str(params, key, "")
    if p == "" { return Err("missing '" + key + "' parameter") }
    if !p.starts_with("/") { return Err("'" + key + "' must be an absolute path: " + p) }
    if p.ends_with("/") { return Err("'" + key + "' must name a file: " + p) }
    if p.split("/").any(|s| s == "..") { return Err("'" + key + "' must not contain '..' segments: " + p) }
    if p.contains("\n") || p.contains("\r") { return Err("'" + key + "' must not contain line breaks") }
    Ok(p)
}
