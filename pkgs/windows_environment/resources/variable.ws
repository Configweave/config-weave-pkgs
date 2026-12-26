use value
use fs
fn check(params: Value) -> Result[CheckResult, string] {
    if fs::exists("C:\\probe.txt") { return Ok(CheckResult::AlreadyConfigured) }
    Ok(CheckResult::NotConfigured)
}
fn apply(params: Value) -> Result[ApplyResult, string] {
    fs::write("C:\\probe.txt", "x")?
    Ok(ApplyResult::Success)
}
