// Scenario driver: nftables rules made by this package over real reboots,
// on Ubuntu and Fedora (tests/nft-lab).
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

fn exercise(lab: Lab, name: string) -> Result[bool, string] {
    let m = lab.machine(name)?
    sh(m, "command -v nft >/dev/null || dnf install -y -q nftables")?
    add_rules(m)?
    let before = sh(m, "nft -s list ruleset")?
    m.reboot()?
    m.wait_ready(300)?
    let after = sh(m, "nft -s list ruleset")?
    if after != before { return Err(name + ": the ruleset changed over the reboot, from:\n" + before + "\nto:\n" + after) }
    Ok(true)
}

fn run(lab: Lab) -> Result[bool, string] {
    exercise(lab, "ubuntu01")?
    exercise(lab, "fedora01")
}
