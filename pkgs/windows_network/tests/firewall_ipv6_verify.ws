use value
use common

// Each rule as `name|port|remote addresses`, in Windows' own spelling.
fn verify(facts: Value) -> Result[bool, string] {
    let out = common::ps("verify",
        "Get-NetFirewallRule -Name 'weave-v6-*' | Sort-Object Name | ForEach-Object {{ " +
        "$_.Name + '|' + ($_ | Get-NetFirewallPortFilter).LocalPort + '|' + " +
        "((@(($_ | Get-NetFirewallAddressFilter).RemoteAddress) | Sort-Object) -join ',') }}")?
    let want = [
        "weave-v6-host|6203|2001:db8:1::7/48,2001:db8:ffff::1/33",
        "weave-v6-long|6202|2001:db8::/64",
        "weave-v6-seeded|6201|2001:db8::/64,2001:db8:1::/48",
        "weave-v6-single|6204|2001:db8:2::5,2001:db8:3::6,2001:db8:4::1-2001:db8:4::9",
    ]
    let got = out.replace("\r", "")
    if got != want.join("\n") { return Err("firewall rules after converge:\n" + got) }
    Ok(true)
}
