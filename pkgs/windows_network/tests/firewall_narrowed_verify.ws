use value
use common

// Each rule as `name|program|service|local port|remote port|local address|interface`.
fn verify(facts: Value) -> Result[bool, string] {
    let out = common::ps("verify",
        "Get-NetFirewallRule -Name 'weave-narrow-*' | Sort-Object Name | ForEach-Object {{ " +
        "$pf = $_ | Get-NetFirewallPortFilter; $_.Name + '|' + ($_ | Get-NetFirewallApplicationFilter).Program + '|' + " +
        "($_ | Get-NetFirewallServiceFilter).Service + '|' + (@($pf.LocalPort) -join ',') + '|' + (@($pf.RemotePort) -join ',') + '|' + " +
        "(@(($_ | Get-NetFirewallAddressFilter).LocalAddress) -join ',') + '|' + " +
        "(@(($_ | Get-NetFirewallInterfaceFilter).InterfaceAlias) -join ',') }}")?
    let want = [
        "weave-narrow-interface|Any|Any|6105|Any|Any|Any",
        "weave-narrow-local-address|Any|Any|6104|Any|Any|Any",
        "weave-narrow-program|Any|Any|6101|Any|Any|Any",
        "weave-narrow-remote-port|Any|Any|6103|Any|Any|Any",
        "weave-narrow-service|Any|Any|6102|Any|Any|Any",
    ]
    let got = out.replace("\r", "")
    if got != want.join("\n") { return Err("firewall rules after converge:\n" + got) }
    Ok(true)
}
