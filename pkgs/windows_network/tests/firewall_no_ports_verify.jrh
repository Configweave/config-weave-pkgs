use value
use common

// Each rule as `name|protocol|local port|remote port`. The ports of the
// ICMPv4 rule that no step changes are left out, because Windows can report
// one that means nothing.
fn verify(facts: Value) -> Result[bool, string] {
    let out = common::ps("verify",
        "Get-NetFirewallRule -Name 'weave-noport-*' | Sort-Object Name | ForEach-Object {{ " +
        "$pf = $_ | Get-NetFirewallPortFilter; " +
        "$ports = if ($_.Name -eq 'weave-noport-icmp-same') {{ '-' }} else {{ (@($pf.LocalPort) -join ',') + '|' + (@($pf.RemotePort) -join ',') }}; " +
        "$_.Name + '|' + $pf.Protocol + '|' + $ports }}")?
    let want = [
        "weave-noport-any-local|TCP|6501|Any",
        "weave-noport-any-remote|TCP|Any|6502",
        "weave-noport-icmp-local|TCP|6503|Any",
        "weave-noport-icmp-remote|TCP|Any|6504",
        "weave-noport-icmp-same|ICMPv4|-",
        "weave-noport-moved|ICMPv4|Any|Any",
    ]
    let got = out.replace("\r", "")
    if got != want.join("\n") { return Err("firewall rules after converge:\n" + got) }
    Ok(true)
}
