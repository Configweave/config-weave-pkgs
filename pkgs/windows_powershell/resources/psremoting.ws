use value
use sys
use service
use common

// Enable-PSRemoting registers endpoints for whichever PowerShell runs it, so
// the edition is what picks between microsoft.powershell (5.1) and the
// PowerShell.7 endpoints — there is no switch that does it.
fn endpoint_filter(params: Value) -> string {
    let explicit = common::param_str(params, "configuration_name", "")
    if explicit != "" { return explicit }
    if common::resolved_edition(common::param_str(params, "edition", "auto")) == "windows_powershell" { return "microsoft.powershell" }
    "PowerShell.7*"
}

// PowerShell that sets $found to the enabled endpoints matching $filter, as
// { path, doc }, from the plugin definitions WinRM keeps in the registry.
// Without the service the session configuration cmdlets fail, but these
// definitions are what it reads when it starts. Definitions of other plugins
// are skipped before they are parsed: Windows ships one that is not
// well-formed. As in its own cmdlet, PowerShell 7 sees only its own
// endpoints, whose plugin lies in system32\PowerShell\<version>. A definition
// can hold a RunAs password, so it never goes into an error message.
fn stored_endpoints(params: Value) -> string {
    let winps = common::resolved_edition(common::param_str(params, "edition", "auto")) == "windows_powershell"
    let plugin = if winps { "pwrshplugin\\.dll" } else { "\\\\PowerShell\\\\[^\\\\]+\\\\pwrshplugin\\.dll" }
    "$filter = " + common::ps_q(endpoint_filter(params)) + "\n$found = @()\n" +
    "$plugins = 'HKLM:\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\WSMAN\\Plugin'\n" +
    "$keys = if (Test-Path -LiteralPath $plugins) {{ @(Get-ChildItem -LiteralPath $plugins) }} else {{ @() }}\n" +
    "foreach ($k in $keys) {{\n" +
    "  $text = [string]$k.GetValue('ConfigXML')\n" +
    "  if ($text -notmatch " + common::ps_q(plugin) + ") {{ continue }}\n" +
    "  $doc = New-Object System.Xml.XmlDocument\n" +
    "  try {{ $doc.LoadXml($text) }} catch {{ throw ('the stored definition of the endpoint ' + $k.PSChildName + ' is not well-formed XML') }}\n" +
    "  $e = $doc.DocumentElement\n" +
    "  if ($e.GetAttribute('Name') -like $filter -and $e.GetAttribute('Enabled') -ne 'false') {{ $found += [pscustomobject]@{{ path = $k.PSPath; doc = $doc }} }}\n" +
    "}}\n"
}

fn winrm_running() -> Result[bool, string] { Ok(service::status("WinRM")? == "running") }

// True when at least one matching endpoint exists and is enabled, whether or
// not WinRM runs. With the edition not installed there is nothing to ask. Any
// other failure is an error, never "disabled".
fn endpoint_enabled(params: Value) -> Result[bool, string] {
    let script = if winrm_running()? {
        "$filter = " + common::ps_q(endpoint_filter(params)) + "\n$found = @(Get-PSSessionConfiguration -ErrorAction Stop | Where-Object {{ $_.Name -like $filter -and ([string]$_.Enabled).ToLower() -eq 'true' }})\n"
    } else {
        stored_endpoints(params)
    }
    script = script + "if ($found.Count -gt 0) {{ Write-Output 'yes' }} else {{ Write-Output 'no' }}"
    if let Some(answer) = common::query(common::param_str(params, "edition", "auto"), script)? { return Ok(answer == "yes") }
    Ok(false)
}

fn check(params: Value) -> Result[CheckResult, string] {
    if sys::family() != "windows" {
        return Err("WS-Management PowerShell remoting is only supported on Windows")
    }
    let present = common::want_present(params)?
    // Nothing is reachable while the service is stopped, whatever is enabled.
    if present && !winrm_running()? { return Ok(CheckResult::NotConfigured) }
    let enabled = endpoint_enabled(params)?
    if present {
        if enabled { return Ok(CheckResult::AlreadyConfigured) }
        return Ok(CheckResult::NotConfigured)
    }
    if enabled { return Ok(CheckResult::NotConfigured) }
    Ok(CheckResult::AlreadyConfigured)
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    if sys::family() != "windows" {
        return Err("WS-Management PowerShell remoting is only supported on Windows")
    }
    let edition = common::param_str(params, "edition", "auto")
    if !common::ps_installed(edition) { return Err(common::not_installed(edition)) }
    let script = ""
    if common::want_present(params)? {
        let args = " -Force"
        if common::param_bool(params, "skip_network_profile_check", false) { args = args + " -SkipNetworkProfileCheck" }
        script = "Enable-PSRemoting" + args
    } else if !winrm_running()? {
        // The Enabled attribute is what Disable-PSSessionConfiguration sets.
        // A stopped, perhaps disabled, service stays as it is.
        script = stored_endpoints(params) +
            "foreach ($f in $found) {{ $f.doc.DocumentElement.SetAttribute('Enabled', 'false'); Set-ItemProperty -LiteralPath $f.path -Name ConfigXML -Value $f.doc.OuterXml }}"
    } else {
        script = "$filter = " + common::ps_q(endpoint_filter(params)) + "\nGet-PSSessionConfiguration -ErrorAction Stop | Where-Object {{ $_.Name -like $filter }} | ForEach-Object {{ Disable-PSSessionConfiguration -Name $_.Name -Force -NoServiceRestart }}"
    }
    let out = common::run_ps_streaming(edition, script, 600)?
    if !out.success { return Err(common::failure("configuring PowerShell remoting", out)) }
    Ok(ApplyResult::Success)
}
