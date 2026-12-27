use value
use log
use registry
use regex
use common
use path_list

fn entry(params: Value, present: bool) -> Result[string, string] {
    let p = common::param_str(params, "path", "").trim()
    if p == "" { return Err("missing 'path' parameter") }
    if p.contains(";") || p.contains("\"") || p.contains("\n") || p.contains("\r") {
        return Err("'path' is one directory, without ';', double quotes or line breaks, got '" + p + "'")
    }
    if path_list::canonical(p) == "" {
        return Err("'path' cannot consist only of slashes or backslashes")
    }
    // A relative entry would find programs in whatever directory is current.
    // Removing one is fine.
    if present && !regex::is_match("^([A-Za-z]:[\\\\/]|\\\\\\\\|%[^%]+%)", p) {
        return Err("'path' must be an absolute path (C:\\..., \\\\server\\... or one that starts with a %NAME% reference), got '" + p + "'")
    }
    Ok(p)
}

// PATH as [kind, data]. A missing value reads as an empty REG_EXPAND_SZ,
// the kind Windows itself gives PATH.
fn current(key: string) -> Result[List[string], string] {
    let Some(v) = common::read(key, "Path")? else { return Ok(["expand_sz", ""]) }
    let kind = common::get_str(v, "kind")
    if kind != "sz" && kind != "expand_sz" {
        return Err("PATH in " + key + " is a registry value of kind " + kind + ", not a string")
    }
    Ok([kind, common::get_str(v, "data")])
}

// [kind, data] as the step wants them. The kind stays, except that an entry
// with a reference works only in a REG_EXPAND_SZ value.
fn desired(have: List[string], p: string, present: bool) -> List[string] {
    let kind = have.get(0).unwrap_or("")
    let raw = have.get(1).unwrap_or("")
    if !present {
        if path_list::contains(raw, p) { return [kind, path_list::remove(raw, p)] }
        return [kind, raw]
    }
    if common::has_reference(p) { kind = "expand_sz" }
    if path_list::contains(raw, p) { return [kind, raw] }
    [kind, path_list::append(raw, p)]
}

fn same(a: List[string], b: List[string]) -> bool {
    a.get(0).unwrap_or("") == b.get(0).unwrap_or("") && a.get(1).unwrap_or("") == b.get(1).unwrap_or("")
}

fn check(params: Value) -> Result[CheckResult, string] {
    let present = common::want_present(params)?
    let p = entry(params, present)?
    let have = current(common::environment_key(params)?)?
    if same(have, desired(have, p, present)) { return Ok(CheckResult::AlreadyConfigured) }
    Ok(CheckResult::NotConfigured)
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let present = common::want_present(params)?
    let p = entry(params, present)?
    let key = common::environment_key(params)?
    // Read again: another step can have changed PATH since the check.
    let have = current(key)?
    let want = desired(have, p, present)
    if same(have, want) { return Ok(ApplyResult::Success) }
    let data = want.get(1).unwrap_or("")
    if present { common::check_length("PATH", data)? }
    log::info((if present { "adding " + p + " to PATH in " } else { "removing " + p + " from PATH in " }) + key)
    registry::write(key, "Path", Value::String(data), want.get(0).unwrap_or(""))?
    common::notify()
    Ok(ApplyResult::Success)
}
