use value
use common

fn ps_default_action(params: Value, key: string) -> Result[string, string] {
    let a = common::param_str(params, key, "unmanaged")
    if a == "unmanaged" { return Ok("") }
    if a == "allow" { return Ok("Allow") }
    if a == "block" { return Ok("Block") }
    if a == "not_configured" { return Ok("NotConfigured") }
    Err("invalid '" + key + "' value '" + a + "' (expected :unmanaged, :allow, :block or :not_configured)")
}

// Every managed setting as [property, wanted value]: the properties
// Get-NetFirewallProfile reports are also the parameters
// Set-NetFirewallProfile takes, in the same spelling.
fn wanted(params: Value) -> Result[List[List[string]], string] {
    let out: List[List[string]] = []
    for pair in [["enabled", "Enabled"], ["log_allowed", "LogAllowed"], ["log_blocked", "LogBlocked"]] {
        if common::has(params, pair[0]) {
            out.push([pair[1], if common::param_bool(params, pair[0], false) { "True" } else { "False" }])
        }
    }
    for pair in [["default_inbound_action", "DefaultInboundAction"], ["default_outbound_action", "DefaultOutboundAction"]] {
        let action = ps_default_action(params, pair[0])?
        if action != "" { out.push([pair[1], action]) }
    }
    let file = common::param_str(params, "log_file", "")
    common::single_line("log_file", file)?
    if file != "" { out.push(["LogFileName", file]) }
    if common::has(params, "log_max_size_kb") {
        let size = common::param_int(params, "log_max_size_kb", 0)
        if size < 1 || size > 32767 { return Err("'log_max_size_kb' must be 1 to 32767, got " + str(size)) }
        out.push(["LogMaxSizeKilobytes", str(size)])
    }
    if out.is_empty() { return Err("no setting to manage: set at least one param besides 'profile'") }
    Ok(out)
}

// The selected profiles as the array -Name takes.
fn profile_names(params: Value) -> Result[string, string] {
    let p = common::ps_profile(params, "")?
    Ok(common::ps_list((if p == "Any" { "Domain,Private,Public" } else { p }).split(",")))
}

fn check(params: Value) -> Result[CheckResult, string] {
    let names = profile_names(params)?
    // The stock LogFileName is spelled with %systemroot%, so both sides are
    // expanded before they are compared.
    let tests: List[string] = []
    for w in wanted(params)? {
        tests.push("(Text $p." + w[0] + ") -ne (Text " + common::ps_q(w[1]) + ")")
    }
    let st = common::ps("reading the firewall profiles",
        "function Text($v) {{ [Environment]::ExpandEnvironmentVariables([string]$v) }}; $state = 'MATCH'; " +
        "foreach ($p in @(Get-NetFirewallProfile -Name " + names + ")) {{ if (" + tests.join(" -or ") + ") {{ $state = 'DIFF' }} }}; $state")?
    if st == "MATCH" { Ok(CheckResult::AlreadyConfigured) } else { Ok(CheckResult::NotConfigured) }
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let args = ""
    for w in wanted(params)? { args = args + " -" + w[0] + " " + common::ps_q(w[1]) }
    common::ps("configuring the firewall profiles", "Set-NetFirewallProfile -Name " + profile_names(params)? + args)?
    Ok(ApplyResult::Success)
}
