use value
use common

// Each rule as `name|action|protocol|local port|remote port|program|service|
// local address|remote address|interface|profile`. An ICMP rule's port is
// left out, because Windows reports one that means nothing.
fn verify(facts: Value) -> Result[bool, string] {
    let out = common::ps("verify",
        "Get-NetFirewallRule -Name 'weave-limit-*' | Sort-Object Name | ForEach-Object {{ " +
        "$pf = $_ | Get-NetFirewallPortFilter; $af = $_ | Get-NetFirewallAddressFilter; " +
        "$lp = if ($pf.Protocol -like 'ICMP*') {{ '-' }} else {{ @($pf.LocalPort) -join ',' }}; " +
        "@($_.Name, $_.Action, $pf.Protocol, $lp, (@($pf.RemotePort) -join ','), " +
        "($_ | Get-NetFirewallApplicationFilter).Program, ($_ | Get-NetFirewallServiceFilter).Service, " +
        "(@($af.LocalAddress) -join ','), (@($af.RemoteAddress) -join ','), " +
        "(@(($_ | Get-NetFirewallInterfaceFilter).InterfaceAlias) -join ','), $_.Profile) -join '|' }}")?
    let want = [
        "weave-limit-earlier|Allow|TCP|6413|Any|Any|Any|Any|Any|Any|Any",
        "weave-limit-icmp|Allow|ICMPv4|-|Any|Any|Any|Any|Any|Any|Any",
        "weave-limit-interface|Allow|TCP|6403|Any|Any|Any|Any|Any|Ethernet|Any",
        "weave-limit-kept|Allow|TCP|6410|Any|C:\\Windows\\notepad.exe|Spooler|Any|Any|Any|Domain, Private",
        "weave-limit-local-address|Allow|TCP|6405|Any|Any|Any|192.0.2.10|Any|Any|Any",
        "weave-limit-local-port|Allow|TCP|6408|Any|Any|Any|Any|Any|Any|Any",
        "weave-limit-new|Allow|TCP|Any|Any|Any|Any|Any|Any|Any|Any",
        "weave-limit-none|Allow|TCP|Any|Any|Any|Any|Any|Any|Any|Any",
        "weave-limit-profile|Allow|TCP|6407|Any|Any|Any|Any|Any|Any|Domain, Private",
        "weave-limit-program|Allow|TCP|6401|Any|C:\\Windows\\notepad.exe|Any|Any|Any|Any|Any",
        "weave-limit-protocol|Allow|TCP|6411|Any|Any|Any|Any|Any|Any|Any",
        "weave-limit-remote-address|Allow|TCP|6406|Any|Any|Any|Any|10.0.0.0/255.0.0.0|Any|Any",
        "weave-limit-remote-port|Allow|TCP|6404|1024-2048|Any|Any|Any|Any|Any|Any",
        "weave-limit-service|Allow|TCP|6402|Any|Any|Spooler|Any|Any|Any|Any",
        "weave-limit-several|Allow|TCP|6409|Any|C:\\Windows\\notepad.exe|Spooler|Any|Any|Any|Any",
    ]
    let got = out.replace("\r", "")
    if got != want.join("\n") { return Err("firewall rules after converge:\n" + got) }
    Ok(true)
}
