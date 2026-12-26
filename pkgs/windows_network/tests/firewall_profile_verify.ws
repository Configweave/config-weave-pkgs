use value
use common

// Each profile as `name|enabled|inbound|outbound|log file|size|allowed|blocked`.
fn verify(facts: Value) -> Result[bool, string] {
    let out = common::ps("verify",
        "Get-NetFirewallProfile | Sort-Object Name | ForEach-Object {{ " +
        "@($_.Name, $_.Enabled, $_.DefaultInboundAction, $_.DefaultOutboundAction, $_.LogFileName, $_.LogMaxSizeKilobytes, $_.LogAllowed, $_.LogBlocked) -join '|' }}")?
    let want = [
        "Domain|True|Block|Allow|%SystemRoot%\\System32\\LogFiles\\Firewall\\weave-domain.log|16384|True|True",
        "Private|False|NotConfigured|NotConfigured|C:\\Windows\\weave.log|4096|False|False",
        "Public|False|NotConfigured|NotConfigured|C:\\Windows\\weave.log|4096|False|False",
    ]
    let got = out.replace("\r", "")
    if got != want.join("\n") { return Err("firewall profiles after converge:\n" + got) }
    Ok(true)
}
