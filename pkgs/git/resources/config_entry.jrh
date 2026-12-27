use value
use log
use common

// The escape hatch for the ~900 config variables with no typed resource,
// and the only way to remove a key a section resource can set.
//
// Reads go through --get-all rather than --get: --get returns only the last
// value of a multi-valued key (exit 0), which would hide the extra values,
// and "converged" for a --replace-all write means exactly one value, which
// is what the length check asserts.
fn check(params: Value) -> Result[CheckResult, string] {
    let key = common::param_str(params, "key", "")
    common::check_key(key)?
    let value = common::param_str(params, "value", "")
    let present = common::want_present(params)?
    if present && value == "" { return Err("missing 'value' parameter") }
    if !common::ready(params)? { return Ok(CheckResult::NotConfigured) }
    let current = common::cfg_get_all(params, key)?
    if !present {
        // With a value, remove just that occurrence; without, remove them all.
        if value == "" {
            if current.is_empty() { return Ok(CheckResult::AlreadyConfigured) }
            return Ok(CheckResult::NotConfigured)
        }
        if current.contains(value) { return Ok(CheckResult::NotConfigured) }
        return Ok(CheckResult::AlreadyConfigured)
    }
    if current.len() == 1 && common::fold_words(current.get(0).unwrap_or("")) == common::fold_words(value) {
        return Ok(CheckResult::AlreadyConfigured)
    }
    Ok(CheckResult::NotConfigured)
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let key = common::param_str(params, "key", "")
    common::check_key(key)?
    let value = common::param_str(params, "value", "")
    if !common::want_present(params)? {
        log::info("removing " + key)
        if value == "" { common::cfg_unset(params, key)? } else { common::cfg_unset_value(params, key, value)? }
        return Ok(ApplyResult::Success)
    }
    if value == "" { return Err("missing 'value' parameter") }
    // The key only: this is where http.extraHeader tokens and credentialed
    // URLs go, and a log line would leak them.
    log::info("setting " + key)
    common::cfg_set(params, key, value)?
    Ok(ApplyResult::Success)
}
