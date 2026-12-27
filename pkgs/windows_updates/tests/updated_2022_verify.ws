use value
use fs
use shell

// The step waited for the other installer, nothing is pending for its query,
// whoever installed it, and the SYSTEM task is unregistered.
fn verify(facts: Value) -> Result[bool, string] {
    let log = "C:\\Program Files\\config-weave\\windows-updates\\install.log"
    if !fs::is_file(log) { return Err("the update task wrote no " + log) }
    let text = fs::read(log)?.replace("\r\n", " / ")
    if !text.contains("another installation is running") { return Err("the step did not wait for the other installer: " + text + " The other one: " + fs::read("C:\\cw-updates\\other.txt")?) }
    let out = shell::powershell(
        "$ErrorActionPreference = 'Stop'\n" +
        "$searcher = (New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher()\n" +
        "$searcher.ServerSelection = 2\n" +
        "$query = \"IsInstalled=0 and IsHidden=0 and Type='Software' and CategoryIDs contains 'e0789628-ce08-4437-be74-2495b842f43b'\"\n" +
        "foreach ($u in $searcher.Search($query).Updates) {{ 'still pending: ' + $u.Title }}\n" +
        "if (Get-ScheduledTask -TaskName config-weave-windows-updates -ErrorAction SilentlyContinue) {{ 'the update task is still registered' }}\n", Value::Null)?
    if !out.success { return Err("verify failed: " + out.stderr.trim()) }
    if out.stdout.trim() != "" { return Err(out.stdout.trim() + "; install.log: " + text) }
    Ok(true)
}
