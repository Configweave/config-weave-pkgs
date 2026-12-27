use value
use common
use stamp

// The stamp in the registry (lib/stamp.ws) records the last refresh this resource performed.
// It is per manager: a host may run more than one, and a refresh of winget's
// sources says nothing about anyone else's index.
fn stamp_name() -> string { "winget-cache-updated" }

fn check(params: Value) -> Result[CheckResult, string] {
    if stamp::fresh(stamp_name(), common::max_age_secs(params))? { Ok(CheckResult::AlreadyConfigured) } else { Ok(CheckResult::NotConfigured) }
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    // Refreshes the source manifests only; installed packages are untouched.
    let out = common::action(common::winget_ps() + "& $winget source update --disable-interactivity\nexit $LASTEXITCODE\n", #{})?
    if !out.success { return Err(common::failure("winget source update", out)) }
    stamp::touch(stamp_name())?
    Ok(ApplyResult::Success)
}
