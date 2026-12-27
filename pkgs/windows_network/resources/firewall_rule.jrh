use value
use common

// The params are lowercase symbols, matching this library's convention. The
// NetSecurity cmdlets speak PascalCase and `[string]$r.Direction` reports it
// that way, so each symbol is translated once here and that spelling is used
// for both the drift comparison and the cmdlet arguments.
fn ps_direction(params: Value) -> Result[string, string] {
    let d = common::param_str(params, "direction", "inbound")
    if d == "inbound" { return Ok("Inbound") }
    if d == "outbound" { return Ok("Outbound") }
    Err("invalid 'direction' value '" + d + "' (expected :inbound or :outbound)")
}

fn ps_action(params: Value) -> Result[string, string] {
    let a = common::param_str(params, "action", "allow")
    if a == "allow" { return Ok("Allow") }
    if a == "block" { return Ok("Block") }
    Err("invalid 'action' value '" + a + "' (expected :allow or :block)")
}

fn ps_protocol(params: Value) -> Result[string, string] {
    let p = common::param_str(params, "protocol", "tcp")
    if p == "tcp" { return Ok("TCP") }
    if p == "udp" { return Ok("UDP") }
    if p == "icmpv4" { return Ok("ICMPv4") }
    if p == "icmpv6" { return Ok("ICMPv6") }
    if p == "any" { return Ok("Any") }
    Err("invalid 'protocol' value '" + p + "' (expected :tcp, :udp, :icmpv4, :icmpv6 or :any)")
}

// The entries of a comma list, so "80, 443" is two entries rather than one
// invalid one.
fn items(s: string) -> List[string] {
    let out: List[string] = []
    for p in s.split(",") {
        let t = p.trim()
        if t != "" { out.push(t) }
    }
    out
}

// Get-NetFirewallRule -Name expands *?[], so 'web*' would select, and
// :absent delete, every rule starting with 'web'.
fn rule_name(params: Value) -> Result[string, string] {
    let name = common::param_str(params, "name", "")
    common::no_wildcards("name", name)?
    for key in ["local_port", "remote_port", "local_address", "remote_address", "program", "service", "display_name", "group"] {
        common::single_line(key, common::param_str(params, key, ""))?
    }
    // -InterfaceAlias expands wildcards too.
    for alias in items(common::param_str(params, "interface", "")) { common::no_wildcards("interface", alias)? }
    Ok(name)
}

// 'ABSENT' or a JSON object { enabled, direction, action, profile, protocol,
// local_port, remote_port, local_address, remote_address, program,
// want_program, service, interface, display_name, group, display_group }.
// The filters are separate CIM objects, read in the same PowerShell call so
// check stays one round trip; their multi-valued fields come back
// comma-joined. Both program paths have their environment variables expanded
// on the target, so %ProgramFiles% equals the path it stands for.
// DisplayName and DisplayGroup are the readable forms of a built-in rule's
// resource strings (@FirewallAPI.dll,-28752).
fn probe(name: string, program: string) -> Result[string, string] {
    common::ps("reading firewall rule '" + name + "'",
        "$r = $null; try {{ $r = Get-NetFirewallRule -Name " + common::ps_q(name) + " }} " +
        "catch {{ if ($_.CategoryInfo.Category -ne 'ObjectNotFound') {{ throw }} }}; " +
        "if ($null -eq $r) {{ 'ABSENT' }} else {{ " +
        "$pf = $r | Get-NetFirewallPortFilter; $af = $r | Get-NetFirewallAddressFilter; " +
        "$app = $r | Get-NetFirewallApplicationFilter; $sf = $r | Get-NetFirewallServiceFilter; $if = $r | Get-NetFirewallInterfaceFilter; " +
        "[pscustomobject]@{{ enabled = ([string]$r.Enabled -eq 'True'); " +
        "direction = [string]$r.Direction; action = [string]$r.Action; profile = [string]$r.Profile; " +
        "protocol = [string]$pf.Protocol; local_port = (@($pf.LocalPort) -join ','); " +
        "remote_port = (@($pf.RemotePort) -join ','); local_address = (@($af.LocalAddress) -join ','); " +
        "remote_address = (@($af.RemoteAddress) -join ','); " +
        "program = [Environment]::ExpandEnvironmentVariables([string]$app.Program); " +
        "want_program = [Environment]::ExpandEnvironmentVariables(" + common::ps_q(program) + "); " +
        "display_name = [string]$r.DisplayName; group = [string]$r.Group; display_group = [string]$r.DisplayGroup; " +
        "service = [string]$sf.Service; interface = (@($if.InterfaceAlias) -join ',') }} | ConvertTo-Json -Compress }}")
}

// Ports only exist for TCP and UDP: the cmdlets reject a port list for any
// other protocol, so apply only writes one, and check only compares it, here.
fn has_ports(protocol: string) -> bool { protocol == "TCP" || protocol == "UDP" }

fn is_any(v: string) -> bool { v.trim().to_lower() == "any" }

// Whether the step names the filter. `any` names it, and says no limit.
fn named(params: Value, key: string) -> bool { items(common::param_str(params, key, "")).len() > 0 }

// The value apply writes. Any case of `any` becomes the cmdlets' own
// spelling. An empty filter is Any too: it only gets this far on a new rule,
// or on one that has no such limit (refuse_unnamed_limits).
fn or_any(params: Value, key: string) -> string {
    if !named(params, key) { return "Any" }
    let v = common::param_str(params, key, "")
    if is_any(v) { "Any" } else { v }
}

fn ps_any_items(params: Value, key: string) -> string { common::ps_list(items(or_any(params, key))) }

fn mask_octet(bits: int) -> int {
    let octet = [0, 128, 192, 224, 240, 248, 252, 254, 255]
    octet[bits]
}

fn prefix_of_mask(mask: List[int]) -> Option[int] {
    let n = 0
    let ended = false
    for o in mask {
        let found = false
        for bits in 0..9 {
            if mask_octet(bits) == o {
                if ended && bits != 0 { return None }
                n = n + bits
                if bits != 8 { ended = true }
                found = true
                break
            }
        }
        if !found { return None }
    }
    Some(n)
}

// One side of an IPv6 '::' as its 16-bit groups; an IPv4 tail gives two.
fn v6_groups(text: string) -> Option[List[int]] {
    let out: List[int] = []
    if text == "" { return Some(out) }
    for g in text.split(":") {
        if let Some(v4) = common::octets(g) {
            out.push(v4[0] * 256 + v4[1])
            out.push(v4[2] * 256 + v4[3])
            continue
        }
        if g == "" || g.len() > 4 { return None }
        let n = 0
        for c in g.chars() {
            if let Some(d) = "0123456789abcdef".find(str(c)) { n = n * 16 + d } else { return None }
        }
        out.push(n)
    }
    Some(out)
}

// A lowercase IPv6 address with only its first `bits` bits kept, as eight
// decimal groups: one text for every spelling, used for comparison alone.
fn v6_network(addr: string, bits: int) -> Option[string] {
    if !common::is_ipv6(addr) { return None }
    let sides = addr.split("::")
    let groups = v6_groups(sides[0])?
    if sides.len() == 2 {
        let tail = v6_groups(sides[1])?
        while groups.len() + tail.len() < 8 { groups.push(0) }
        for g in tail { groups.push(g) }
    }
    if groups.len() != 8 { return None }
    let out: List[string] = []
    let left = bits
    for g in groups {
        // A group's low bits below the prefix are its remainder modulo
        // 2^(16 - kept bits).
        let drop = 1
        for i in 0..16 { if i >= left { drop = drop * 2 } }
        out.push(str(g - (g % drop)))
        left = left - 16
    }
    Some(out.join(":"))
}

fn canonical_v6(addr: string) -> Option[string] {
    let parts = addr.split("/")
    if parts.len() == 2 {
        let n = parts[1].parse_int()?
        if n < 0 || n > 128 { return None }
        let net = v6_network(parts[0], n)?
        return Some(if n == 128 { net } else { net + "/" + str(n) })
    }
    let ends = addr.split("-")
    if ends.len() == 2 { return Some(v6_network(ends[0], 128)? + "-" + v6_network(ends[1], 128)?) }
    v6_network(addr, 128)
}

// A port together with a protocol that has no ports. apply could only write
// Any for it, which opens the rule wider than the step reads.
fn refuse_impossible_ports(params: Value) -> Result[unit, string] {
    let protocol = ps_protocol(params)?
    if has_ports(protocol) { return Ok(()) }
    for key in ["local_port", "remote_port"] {
        let v = common::param_str(params, key, "")
        for port in items(v) {
            if !is_any(port) {
                return Err("'" + key + "' is '" + v + "', but 'protocol' is :" + protocol.to_lower() +
                    ", which has no ports. Nothing was changed. Write any as the port, or use :tcp or :udp")
            }
        }
    }
    Ok(())
}

// One text for every spelling of an address entry, so the param and what
// Windows stores compare equal: IPv4 a.b.c.d/n (or a dotted mask) becomes
// network/m.m.m.m with the host bits cleared, and a single-host /32 the bare
// address; IPv6 likewise, through canonical_v6. IPv4 ranges and keywords
// (LocalSubnet) pass through.
fn canonical_address(addr: string) -> string {
    if addr.contains(":") { return canonical_v6(addr).unwrap_or(addr) }
    let parts = addr.split("/")
    if parts.len() != 2 { return addr }
    if let Some(ip) = common::octets(parts[0]) {
        let n = if let Some(m) = common::octets(parts[1]) { prefix_of_mask(m) } else { parts[1].parse_int() }
        if let Some(n) = n {
            if n < 0 || n > 32 { return addr }
            if n == 32 { return parts[0] }
            let net: List[string] = []
            let mask: List[string] = []
            let left = n
            for i in 0..4 {
                let bits = if left >= 8 { 8 } else { left }
                let m = mask_octet(bits)
                // Bitwise AND of an octet with a contiguous mask octet.
                let keep = ip[i] - (ip[i] % (256 - m))
                net.push(str(if m == 0 { 0 } else { keep }))
                mask.push(str(m))
                left = left - bits
            }
            return net.join(".") + "/" + mask.join(".")
        }
    }
    addr
}

// A comma list as an order-insensitive, case-insensitive, whitespace-free set,
// so the param's spelling and Windows' read-back compare equal. The PowerShell
// enum flags (`Domain, Private`) and address lists both pass through here.
fn norm_list(s: string, addresses: bool) -> string {
    let items: List[string] = []
    for p in s.split(",") {
        let t = p.trim().to_lower()
        if t != "" { items.push(if addresses { canonical_address(t) } else { t }) }
    }
    items.sort()
    items.join(",")
}

// Windows can report all three profile names instead of Any.
fn norm_profile(s: string) -> string {
    let profile = norm_list(s, false)
    if profile == "domain,private,public" { return "any" }
    profile
}

// An error naming every limit of the existing rule `m` that the step does not
// name. Removing one would open the rule, and leaving it would report a rule
// narrower than the step reads, so the author has to choose.
fn refuse_unnamed_limits(name: string, m: Value, params: Value) -> Result[unit, string] {
    let limits: List[string] = []
    let profile = norm_profile(common::get_str(m, "profile"))
    // The sorted, joined profiles are the symbol that stands for them.
    if !common::has(params, "profile") && profile != "any" { limits.push("profile is :" + profile.replace(",", "_")) }
    for key in ["program", "service", "interface", "local_address", "remote_address"] {
        let v = common::get_str(m, key)
        if !named(params, key) && !is_any(v) { limits.push(key + " is '" + v + "'") }
    }
    // Windows can report a port for an ICMP rule, where it limits nothing.
    if has_ports(common::get_str(m, "protocol").to_upper()) {
        let protocol = ps_protocol(params)?
        for key in ["local_port", "remote_port"] {
            let v = common::get_str(m, key)
            if !named(params, key) && !is_any(v) {
                let note = if has_ports(protocol) { "" } else { " (the step's protocol has no ports, so only any is possible)" }
                limits.push(key + " is '" + v + "'" + note)
            }
        }
    }
    if limits.len() == 0 { return Ok(()) }
    Err("firewall rule '" + name + "' has a limit that the step does not name: " + limits.join(", ") +
        ". Nothing was changed. Write the value into the step to keep the limit, or any to remove it")
}

fn same_list(m: Value, params: Value, key: string, addresses: bool) -> bool {
    norm_list(common::get_str(m, key), addresses) == norm_list(or_any(params, key), addresses)
}

fn check(params: Value) -> Result[CheckResult, string] {
    let name = rule_name(params)?
    let present = common::want_present(params)?
    if present { refuse_impossible_ports(params)? }
    let st = probe(name, or_any(params, "program"))?
    if !present {
        if st == "ABSENT" { return Ok(CheckResult::AlreadyConfigured) }
        return Ok(CheckResult::NotConfigured)
    }
    if st == "ABSENT" { return Ok(CheckResult::NotConfigured) }
    let m = common::parse(st)?
    refuse_unnamed_limits(name, m, params)?
    // Every field apply writes is compared, spelled the way apply writes it.
    if common::get_bool(m, "enabled") != common::param_bool(params, "enabled", true) { return Ok(CheckResult::NotConfigured) }
    if common::get_str(m, "direction") != ps_direction(params)? { return Ok(CheckResult::NotConfigured) }
    if common::get_str(m, "action") != ps_action(params)? { return Ok(CheckResult::NotConfigured) }
    if norm_profile(common::get_str(m, "profile")) != norm_profile(common::ps_profile(params, "any")?) { return Ok(CheckResult::NotConfigured) }
    let protocol = ps_protocol(params)?
    if common::get_str(m, "protocol").to_lower() != protocol.to_lower() { return Ok(CheckResult::NotConfigured) }
    if has_ports(protocol) {
        for key in ["local_port", "remote_port"] { if !same_list(m, params, key, false) { return Ok(CheckResult::NotConfigured) } }
    }
    for key in ["local_address", "remote_address"] { if !same_list(m, params, key, true) { return Ok(CheckResult::NotConfigured) } }
    if !same_list(m, params, "interface", false) { return Ok(CheckResult::NotConfigured) }
    if common::get_str(m, "program").to_lower() != common::get_str(m, "want_program").to_lower() { return Ok(CheckResult::NotConfigured) }
    if common::get_str(m, "service").to_lower() != or_any(params, "service").to_lower() { return Ok(CheckResult::NotConfigured) }
    let display = common::param_str(params, "display_name", "")
    if display != "" && common::get_str(m, "display_name") != display { return Ok(CheckResult::NotConfigured) }
    let group = common::param_str(params, "group", "")
    if group != "" && common::get_str(m, "group") != group && common::get_str(m, "display_group") != group {
        return Ok(CheckResult::NotConfigured)
    }
    Ok(CheckResult::AlreadyConfigured)
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let name = rule_name(params)?
    let qn = common::ps_q(name)
    let fetch = "$r = $null; try {{ $r = Get-NetFirewallRule -Name " + qn + " }} " +
        "catch {{ if ($_.CategoryInfo.Category -ne 'ObjectNotFound') {{ throw }} }}; "
    if !common::want_present(params)? {
        common::ps("removing firewall rule '" + name + "'", fetch + "if ($r) {{ Remove-NetFirewallRule -Name " + qn + " }}")?
        return Ok(ApplyResult::Success)
    }
    refuse_impossible_ports(params)?
    // The rule can have appeared or changed since check.
    let st = probe(name, or_any(params, "program"))?
    if st != "ABSENT" { refuse_unnamed_limits(name, common::parse(st)?, params)? }
    let protocol = ps_protocol(params)?
    // A protocol without ports still gets both as Any, so a rule moving from
    // TCP or UDP to ICMP or Any drops the port lists it had.
    let local_port = if has_ports(protocol) { ps_any_items(params, "local_port") } else { "'Any'" }
    let remote_port = if has_ports(protocol) { ps_any_items(params, "remote_port") } else { "'Any'" }
    let shared = " -Direction " + common::ps_q(ps_direction(params)?) +
        " -Action " + common::ps_q(ps_action(params)?) +
        " -Protocol " + common::ps_q(protocol) +
        " -LocalPort " + local_port +
        " -RemotePort " + remote_port +
        " -Profile " + common::ps_q(common::ps_profile(params, "any")?) +
        " -Enabled " + (if common::param_bool(params, "enabled", true) { "True" } else { "False" }) +
        " -LocalAddress " + ps_any_items(params, "local_address") +
        " -RemoteAddress " + ps_any_items(params, "remote_address") +
        " -Program " + common::ps_q(or_any(params, "program")) +
        " -Service " + common::ps_q(or_any(params, "service")) +
        " -InterfaceAlias " + ps_any_items(params, "interface")
    let display = common::param_str(params, "display_name", "")
    let group = common::param_str(params, "group", "")
    // Set-NetFirewallRule takes -Group only to select rules: an existing
    // rule's group is changed on the rule object.
    common::ps("configuring firewall rule '" + name + "'",
        fetch +
        "if ($null -eq $r) {{ New-NetFirewallRule -Name " + qn +
        " -DisplayName " + (if display == "" { qn } else { common::ps_q(display) }) +
        (if group == "" { "" } else { " -Group " + common::ps_q(group) }) + shared + " | Out-Null }} " +
        "else {{ Set-NetFirewallRule -Name " + qn + shared +
        (if display == "" { "" } else { " -NewDisplayName " + common::ps_q(display) }) +
        (if group == "" { "" } else {
            "; $r = Get-NetFirewallRule -Name " + qn + "; if ($r.Group -cne " + common::ps_q(group) + " -and $r.DisplayGroup -cne " + common::ps_q(group) + ") " +
            "{{ $r.Group = " + common::ps_q(group) + "; Set-NetFirewallRule -InputObject $r }}"
        }) + " }}")?
    Ok(ApplyResult::Success)
}
