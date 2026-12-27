// What the pwsh7_latest_without_msi, pwsh7_range_without_msi,
// pwsh7_range_channel and pwsh_range_channel tests verify in common.
use value
use fs
use json
use shell
use sys

fn expect_version(binary: string, want: string) -> Result[unit, string] {
    let out = shell::run("\"" + binary + "\" -NoProfile -NonInteractive -Command $PSVersionTable.PSVersion.ToString()", Value::Map(#{ "timeout": Value::Int(120) }))?
    if !out.success { return Err(binary + " does not run: " + out.stderr.trim()) }
    if out.stdout.trim() != want { return Err(binary + " reports " + out.stdout.trim() + ", not " + want) }
    Ok(())
}

// The testlab compares statuses, not messages. So this applies the test's own
// playbook once more, with the binary the testlab left in the guest, for the
// messages.
fn reapply(test: string) -> Result[CmdOutput, string] {
    let windows = sys::family() == "windows"
    let root = if windows { "C:/weave" } else { "/weave" }
    let bin = root + "/config-weave" + if windows { ".exe" } else { "" }
    let books = fs::glob(root + "/t/*__" + test + "/playbook")?
    if books.len() != 1 { return Err("expected one playbook of " + test + " under " + root + "/t, found " + str(books.len())) }
    shell::run(bin + " apply \"" + books[0].replace("\\", "/") + "\" test --json --continue-on-error", Value::Map(#{ "timeout": Value::Int(1200) }))
}

// On a further run `latest` is unchanged and names 7.4.9 and :zip, and each
// step of `fixed` fails naming its version and :zip.
fn expect_messages(test: string, latest: string, fixed: Map[string, string]) -> Result[bool, string] {
    let out = reapply(test)?
    let report = json::parse(out.stdout.trim())?
    let seen = 0
    for s in report.get("steps").unwrap_or(Value::Null).as_list().unwrap_or([]) {
        let name = s.get("name").unwrap_or(Value::Null).as_string().unwrap_or("")
        let status = s.get("status").unwrap_or(Value::Null).as_string().unwrap_or("")
        let message = s.get("message").unwrap_or(Value::Null).as_string().unwrap_or("")
        if name == latest {
            seen = seen + 1
            if status != "already_configured" { return Err(latest + " is " + status + " on a further run: " + message) }
        }
        if let Some(version) = fixed.get(name) {
            seen = seen + 1
            if status != "error" || !message.contains("PowerShell " + version + " has no MSI") || !message.contains(":zip") { return Err(name + " does not name the version and :zip, but is " + status + ": " + message) }
        }
    }
    if seen != 1 + fixed.len() { return Err("the report does not hold " + latest + " and every fixed-version step: " + out.stdout) }
    for line in out.stderr.split("\n") {
        if line.contains("[" + latest + "]") && line.contains("7.4.9") && line.contains(":zip") { return Ok(true) }
    }
    Err(latest + " does not name the newer release 7.4.9 and :zip: " + out.stderr)
}

// On a further run each step of `kept` is unchanged, each step of `errors`
// fails with a message that holds every listed part, and each step of `logs`
// writes one log line that holds every listed part.
fn expect_range_messages(test: string, kept: List[string], errors: Map[string, List[string]], logs: Map[string, List[string]]) -> Result[bool, string] {
    let out = reapply(test)?
    let report = json::parse(out.stdout.trim())?
    let seen = 0
    for s in report.get("steps").unwrap_or(Value::Null).as_list().unwrap_or([]) {
        let name = s.get("name").unwrap_or(Value::Null).as_string().unwrap_or("")
        let status = s.get("status").unwrap_or(Value::Null).as_string().unwrap_or("")
        let message = s.get("message").unwrap_or(Value::Null).as_string().unwrap_or("")
        if kept.contains(name) {
            seen = seen + 1
            if status != "already_configured" { return Err(name + " is " + status + " on a further run: " + message) }
        }
        if let Some(parts) = errors.get(name) {
            seen = seen + 1
            if status != "error" || !parts.all(|p| message.contains(p)) { return Err(name + " does not fail with " + parts.join(", ") + ", but is " + status + ": " + message) }
        }
    }
    if seen != kept.len() + errors.len() { return Err("the report does not hold every expected step: " + out.stdout) }
    for name in logs.keys() {
        let parts = logs.get(name).unwrap_or([])
        if !out.stderr.split("\n").any(|l| l.contains("[" + name + "]") && parts.all(|p| l.contains(p))) {
            return Err(name + " does not log " + parts.join(", ") + ": " + out.stderr)
        }
    }
    Ok(true)
}
