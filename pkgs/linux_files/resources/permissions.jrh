use value
use fs
use log
use common

fn check(params: Value) -> Result[CheckResult, string] {
    let p = common::param_str(params, "path", "")
    common::require_path("path", p)?
    let a = common::attrs(params)?
    // Every step is checked before the first one is applied, so an earlier step
    // can still make the path.
    if !fs::exists(p) {
        log::warn("path does not exist: " + p)
        return Ok(CheckResult::NotConfigured)
    }
    if common::attrs_ok(p, a)? {
        Ok(CheckResult::AlreadyConfigured)
    } else {
        Ok(CheckResult::NotConfigured)
    }
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let p = common::param_str(params, "path", "")
    common::require_path("path", p)?
    let a = common::attrs(params)?
    if !fs::exists(p) { return Err("path does not exist: " + p) }
    common::apply_attrs(p, a)?
    Ok(ApplyResult::Success)
}
