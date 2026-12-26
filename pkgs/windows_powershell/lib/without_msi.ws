// What the two pwsh7_latest_without_msi tests verify in common.
use value
use fs
use json
use shell

fn expect_version(binary: string, want: string) -> Result[unit, string] {
    let out = shell::run("\"" + binary + "\" -NoProfile -NonInteractive -Command $PSVersionTable.PSVersion.ToString()", Value::Map(#{ "timeout": Value::Int(120) }))?
    if !out.success { return Err(binary + " does not run: " + out.stderr.trim()) }
    if out.stdout.trim() != want { return Err(binary + " reports " + out.stdout.trim() + ", not " + want) }
    Ok(())
}

// The testlab compares statuses, not messages. So this applies the test's own
// playbook once more, with the binary the testlab left in the guest, and
// reads the messages: `latest` is unchanged and names 7.4.9 and :zip, and
// `fixed` fails naming 7.7.1 and :zip.
fn expect_messages(test: string, latest: string, fixed: string) -> Result[bool, string] {
    let books = fs::glob("C:/weave/t/*__" + test + "/playbook")?
    if books.len() != 1 { return Err("expected one playbook of " + test + " under C:/weave/t, found " + str(books.len())) }
    let out = shell::run("C:/weave/config-weave.exe apply \"" + books[0].replace("\\", "/") + "\" test --json --continue-on-error", Value::Map(#{ "timeout": Value::Int(1200) }))?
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
        if name == fixed {
            seen = seen + 1
            if status != "error" || !message.contains("PowerShell 7.7.1 has no MSI") || !message.contains(":zip") { return Err(fixed + " does not name the version and :zip, but is " + status + ": " + message) }
        }
    }
    if seen != 2 { return Err("the report does not hold " + latest + " and " + fixed + ": " + out.stdout) }
    for line in out.stderr.split("\n") {
        if line.contains("[" + latest + "]") && line.contains("7.4.9") && line.contains(":zip") { return Ok(true) }
    }
    Err(latest + " does not name the newer release 7.4.9 and :zip: " + out.stderr)
}
