// Scenario driver for linux_network.nftables_saved: rules made by this
// package over real reboots, on Ubuntu and Fedora (tests/nft-lab).
//
// Symbol params are passed as plain strings: testlab renders a top-level
// string as a symbol when the param is declared `type = "symbol"`.

use testlab
use value

fn s(v: string) -> Value { Value::String(v) }

fn sh(m: Machine, cmd: string) -> Result[string, string] {
    let r = m.exec("sh", ["-c", cmd])?
    if r.exit_code != 0 { return Err(m.name() + ": " + cmd + " failed: " + r.stderr.trim() + r.stdout.trim()) }
    Ok(r.stdout)
}

// check, apply, apply: the three-run protocol a `test` step gets.
fn converge(m: Machine, what: string, key: string, props: Value) -> Result[bool, string] {
    let c = m.check_resource(key, props)?
    if c.status != "not_configured" { return Err(m.name() + ", " + what + ": expected not_configured on check, got " + c.status + " (" + c.message + ")") }
    let a = m.apply_resource(key, props)?
    if a.status != "configured" { return Err(m.name() + ", " + what + ": expected configured on first apply, got " + a.status + " (" + a.message + ")") }
    let b = m.apply_resource(key, props)?
    if b.status != "already_configured" { return Err(m.name() + ", " + what + ": expected already_configured on second apply, got " + b.status + " (" + b.message + ")") }
    Ok(true)
}

fn add_rules(m: Machine) -> Result[bool, string] {
    converge(m, "table", "linux_network.nftables_table", Value::Map(#{ "name": s("cwtest") }))?
    converge(m, "chain", "linux_network.nftables_chain", Value::Map(#{
        "table": s("cwtest"), "name": s("input"), "type": s("filter"), "hook": s("input"), "policy": s("accept")
    }))?
    converge(m, "rule", "linux_network.nftables_rule", Value::Map(#{
        "table": s("cwtest"), "chain": s("input"), "rule": s("tcp dport 8081 counter accept")
    }))
}

fn exercise(lab: Lab, name: string, file: string) -> Result[bool, string] {
    let m = lab.machine(name)?
    let key = "linux_network.nftables_saved"
    let present = Value::Map(#{ "ensure": s("present") })
    let absent = Value::Map(#{ "ensure": s("absent") })
    sh(m, "command -v nft >/dev/null || dnf install -y -q nftables")?
    let mode = sh(m, "stat -c '%a %U:%G' " + file)?
    add_rules(m)?
    // sets, a jump and a second table, to load more than one plain rule
    sh(m, "nft 'add chain inet cwtest jumps; add rule inet cwtest input jump jumps; add set inet cwtest ports {{ type inet_service; }}; add element inet cwtest ports {{ 9003, 9001, 9002 }}; add rule inet cwtest jumps tcp dport @ports drop; add table ip cwnat'")?

    // --- a masked service cannot load anything ------------------------------
    sh(m, "systemctl mask nftables.service")?
    let r = m.apply_resource(key, present)?
    if r.status != "error" || !r.message.contains("masked") { return Err(name + ": expected an error about the masked service, got " + r.status + " (" + r.message + ")") }
    sh(m, "systemctl unmask nftables.service")?

    // --- saved, and there after a reboot ------------------------------------
    converge(m, "save", key, present)?
    let before = sh(m, "nft -s list ruleset")?
    if !before.contains("tcp dport 8081 counter accept") { return Err(name + ": saving changed the running rules: " + before) }
    let now = sh(m, "stat -c '%a %U:%G' " + file)?
    if now != mode { return Err(name + ": " + file + " was " + mode + " and is " + now) }
    let left = sh(m, "ls " + file + ".* 2>/dev/null || true")?
    if left != "" { return Err(name + ": temporary files were left: " + left) }
    m.reboot()?
    m.wait_ready(300)?
    let after = sh(m, "nft -s list ruleset")?
    if after != before { return Err(name + ": the ruleset changed over the reboot, from:\n" + before + "\nto:\n" + after) }
    let c = m.check_resource(key, present)?
    if c.status != "already_configured" { return Err(name + ": expected already_configured after the reboot, got " + c.status + " (" + c.message + ")") }

    // --- a rule that is not saved yet is found ------------------------------
    converge(m, "new rule", "linux_network.nftables_rule", Value::Map(#{
        "table": s("cwtest"), "chain": s("input"), "rule": s("tcp dport 8082 accept")
    }))?
    converge(m, "save the new rule", key, present)?
    sh(m, "grep -q 'tcp dport 8082 accept' " + file)?

    // --- absent: the running rules stay, and boot loads none -----------------
    converge(m, "absent", key, absent)?
    sh(m, "nft list table inet cwtest")?
    sh(m, "test -s " + file)?
    m.reboot()?
    m.wait_ready(300)?
    let tables = sh(m, "nft list tables")?
    if tables.contains("cwtest") { return Err(name + ": the rules were loaded with ensure = :absent: " + tables) }
    Ok(true)
}

fn run(lab: Lab) -> Result[bool, string] {
    exercise(lab, "ubuntu01", "/etc/nftables.conf")?
    exercise(lab, "fedora01", "/etc/sysconfig/nftables.conf")
}
