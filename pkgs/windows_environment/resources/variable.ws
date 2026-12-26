use value
use log
use registry
use common

fn variable_name(params: Value) -> Result[string, string] {
    let name = common::param_str(params, "name", "")
    if name.trim() == "" { return Err("missing 'name' parameter") }
    if name.contains("=") || name.contains("\n") || name.contains("\r") {
        return Err("'name' must not contain '=' or a line break, got '" + name + "'")
    }
    // One step would replace or delete the entries of everything else.
    if name.to_lower() == "path" { return Err("PATH is a list that many programs share: manage its entries with windows_environment.path_entry") }
    Ok(name)
}

fn wanted_value(params: Value, name: string) -> Result[string, string] {
    let text = common::param_str(params, "value", "")
    if text == "" { return Err("'value' is required when ensure = :present; to remove the variable, use ensure = :absent") }
    common::check_length(name, text)?
    Ok(text)
}

// The registry kind to store the value with. :auto needs REG_EXPAND_SZ only
// for a value with a reference.
fn wanted_kind(params: Value, text: string) -> Result[string, string] {
    let kind = common::param_str(params, "kind", "auto")
    if kind == "sz" || kind == "expand_sz" { return Ok(kind) }
    if kind != "auto" { return Err("invalid 'kind' value '" + kind + "' (expected :auto, :sz or :expand_sz)") }
    if common::has_reference(text) { return Ok("expand_sz") }
    Ok("sz")
}

// Without a reference the two kinds read the same, so :auto takes either.
fn kind_matches(params: Value, text: string, have: string) -> Result[bool, string] {
    if have == wanted_kind(params, text)? { return Ok(true) }
    Ok(common::param_str(params, "kind", "auto") == "auto" && have == "expand_sz")
}

fn check(params: Value) -> Result[CheckResult, string] {
    let name = variable_name(params)?
    let present = common::want_present(params)?
    let text = if present { wanted_value(params, name)? } else { "" }
    if present { wanted_kind(params, text)? }
    let have = common::read(common::environment_key(params)?, name)?
    if !present {
        if have.is_some() { return Ok(CheckResult::NotConfigured) }
        return Ok(CheckResult::AlreadyConfigured)
    }
    let Some(h) = have else { return Ok(CheckResult::NotConfigured) }
    if !kind_matches(params, text, common::get_str(h, "kind"))? { return Ok(CheckResult::NotConfigured) }
    if common::get_str(h, "data") != text { return Ok(CheckResult::NotConfigured) }
    Ok(CheckResult::AlreadyConfigured)
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let name = variable_name(params)?
    let present = common::want_present(params)?
    let key = common::environment_key(params)?
    if present {
        let text = wanted_value(params, name)?
        // The value is not logged: it can be a secret.
        log::info("setting the environment variable " + name)
        registry::write(key, name, Value::String(text), wanted_kind(params, text)?)?
    } else {
        if common::read(key, name)?.is_none() { return Ok(ApplyResult::Success) }
        log::info("deleting the environment variable " + name)
        registry::delete_value(key, name)?
    }
    common::notify()
    Ok(ApplyResult::Success)
}
