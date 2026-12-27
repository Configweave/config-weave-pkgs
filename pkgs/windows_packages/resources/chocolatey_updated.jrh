use value
use common
use stamp

// The stamp in the registry (lib/stamp.ws) records the last upgrade this resource performed.
fn stamp_name() -> string { "chocolatey-updated" }

fn check(params: Value) -> Result[CheckResult, string] {
    if stamp::fresh(stamp_name(), common::max_age_secs(params))? { Ok(CheckResult::AlreadyConfigured) } else { Ok(CheckResult::NotConfigured) }
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    // Chocolatey queries its sources live and keeps no refreshable index, so
    // — as with flatpak — the useful periodic action is upgrading what is
    // installed, not refreshing metadata that does not exist.
    let out = common::action(common::choco_ps() + "& $choco upgrade all -y --no-progress\nexit $LASTEXITCODE\n", #{})?
    let reboot = out.code == 3010 || out.code == 1641
    if !out.success && !reboot { return Err(common::failure("choco upgrade all", out)) }
    stamp::touch(stamp_name())?
    if reboot { return Ok(ApplyResult::RebootRequired) }
    Ok(ApplyResult::Success)
}
