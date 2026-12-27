use value
use fs
use shell
use regex
use common

fn unit() -> string { "nftables.service" }

fn no_unit() -> string { unit() + " not found; is nftables installed?" }

// Before `nft list ruleset` output in the saved file: loading the file
// replaces the running rules instead of adding to them.
fn header() -> string { "#!/usr/sbin/nft -f\n# Written by config-weave (linux_network.nftables_saved)\nflush ruleset\n" }

fn require_systemd() -> Result[unit, string] {
    if shell::bash("command -v systemctl >/dev/null 2>&1", Value::Null)?.success { return Ok(()) }
    Err("systemctl not found; nftables_saved needs systemd")
}

// `systemctl is-enabled` as text; "" when the unit does not exist.
fn enablement() -> Result[string, string] {
    let out = shell::bash("LC_ALL=C systemctl is-enabled " + unit(), Value::Null)?
    let state = out.stdout.trim()
    if state == "not-found" { return Ok("") }
    if state == "" && !out.stderr.contains("No such file") && !out.stderr.contains("not found") && !out.stderr.contains("not be found") {
        return Err(common::cmd_err("systemctl is-enabled " + unit(), out))
    }
    Ok(state)
}

fn is_on(state: string) -> bool { state == "enabled" || state == "enabled-runtime" }

// The file the service loads at boot. It differs between distributions, so
// it is read from the unit: `nft -f <file>`, or `include "<file>"` in the
// unit nftables itself ships.
fn saved_path() -> Result[string, string] {
    let out = common::run("systemctl show " + unit(), "systemctl show -p ExecStart --value " + unit())?
    for pattern in ["argv\\[\\]=\\S+ -f (/[^ ;]+)", "include \"(/[^\"]+)\""] {
        if let Some(groups) = regex::captures(pattern, out.stdout) {
            if let Some(p) = groups.get(1) { return Ok(p) }
        }
    }
    Err("cannot tell which file " + unit() + " loads; its ExecStart is: " + out.stdout.trim())
}

// The running ruleset without counter values and other state, which would
// differ on every run.
fn wanted() -> Result[string, string] {
    let out = common::run("nft list ruleset", "nft -s list ruleset")?
    Ok(header() + out.stdout)
}

fn is_saved(p: string, text: string) -> bool {
    match fs::read(p) {
        Ok(have) => have == text,
        Err(e) => false,
    }
}

// Renamed into place, so an interrupted save never leaves half a firewall.
// nft checks the new file first: rules that other programs made can be in a
// form nft prints but does not read. A link is followed, and an existing
// file keeps its owner and mode.
fn save(p: string, text: string) -> Result[unit, string] {
    let script = "set -e\n" +
        "dest=$(readlink -f " + common::q(p) + ")\n" +
        "tmp=$(mktemp \"$dest.XXXXXX\")\n" +
        "trap 'rm -f \"$tmp\"' EXIT\n" +
        "cat >\"$tmp\"\n" +
        "nft -c -f \"$tmp\"\n" +
        "if [ -e \"$dest\" ]; then chown --reference=\"$dest\" \"$tmp\"; chmod --reference=\"$dest\" \"$tmp\"; fi\n" +
        "mv -f \"$tmp\" \"$dest\"\n"
    let out = shell::bash(script, Value::Map(#{ "stdin": Value::String(text) }))?
    if !out.success { return Err(common::cmd_err("saving the ruleset to " + p, out)) }
    Ok(())
}

fn check(params: Value) -> Result[CheckResult, string] {
    let present = common::want_present(params)?
    require_systemd()?
    let state = enablement()?
    if !present {
        if is_on(state) { return Ok(CheckResult::NotConfigured) }
        return Ok(CheckResult::AlreadyConfigured)
    }
    if let Err(why) = common::require_nft() { return Ok(common::later(why)) }
    if state == "" { return Ok(common::later(no_unit())) }
    if state == "enabled" && is_saved(saved_path()?, wanted()?) { return Ok(CheckResult::AlreadyConfigured) }
    Ok(CheckResult::NotConfigured)
}

// The service is only enabled or disabled, never started or stopped: its
// stop command flushes the running ruleset.
fn apply(params: Value) -> Result[ApplyResult, string] {
    let present = common::want_present(params)?
    require_systemd()?
    if !present {
        // enabled-runtime links live in /run and need their own disable
        let flag = if enablement()? == "enabled-runtime" { "--runtime " } else { "" }
        common::run("systemctl disable " + unit(), "systemctl disable " + flag + unit())?
        return Ok(ApplyResult::Success)
    }
    common::require_nft()?
    let state = enablement()?
    if state == "" { return Err(no_unit()) }
    if state.starts_with("masked") { return Err(unit() + " is masked; unmask it before saving the ruleset") }
    let p = saved_path()?
    let text = wanted()?
    if !is_saved(p, text) { save(p, text)? }
    if state != "enabled" { let out = common::run("systemctl enable " + unit(), "systemctl enable " + unit())? }
    Ok(ApplyResult::Success)
}
