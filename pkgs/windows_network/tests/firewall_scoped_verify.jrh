use value
use common

// Each rule as `name|display name|group|program|service|local port|remote
// port|local address|remote address|interface`, in Windows' own spelling.
fn verify(facts: Value) -> Result[bool, string] {
    let out = common::ps("verify",
        "Get-NetFirewallRule -Name 'weave-scope-*' | Sort-Object Name | ForEach-Object {{ " +
        "$pf = $_ | Get-NetFirewallPortFilter; $af = $_ | Get-NetFirewallAddressFilter; " +
        "@($_.Name, $_.DisplayName, $_.Group, ($_ | Get-NetFirewallApplicationFilter).Program, ($_ | Get-NetFirewallServiceFilter).Service, " +
        "(@($pf.LocalPort) -join ','), ((@($pf.RemotePort) | Sort-Object) -join ','), ((@($af.LocalAddress) | Sort-Object) -join ','), " +
        "(@($af.RemoteAddress) -join ','), (@(($_ | Get-NetFirewallInterfaceFilter).InterfaceAlias) -join ',')) -join '|' }}")?
    let scoped = "|Weave scoped rule|Weave|%SystemRoot%\\System32\\spoolsv.exe|Spooler|"
    let addresses = "|1024-2048,5000|192.0.2.10,2001:db8::/64|10.0.0.0/255.0.0.0|Ethernet"
    let want = [
        "weave-scope-change" + scoped + "6302" + addresses,
        "weave-scope-group|weave-scope-group|Weave|Any|Any|6303|Any|Any|Any|Any",
        "weave-scope-kept|kept|kept|Any|Any|6304|Any|Any|Any|Any",
        "weave-scope-new" + scoped + "6301" + addresses,
        "weave-scope-same|same||C:\\Windows\\System32\\spoolsv.exe|Spooler|6305|Any|Any|Any|Ethernet",
    ]
    let got = out.replace("\r", "")
    if got != want.join("\n") { return Err("firewall rules after converge:\n" + got) }
    Ok(true)
}
