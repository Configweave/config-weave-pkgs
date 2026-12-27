use value
use common

// Starts the Server service again: the stored share must come back.
fn verify(facts: Value) -> Result[bool, string] {
    let out = common::run_ps(
        "Set-Service LanmanServer -StartupType Automatic\n" +
        "Start-Service LanmanServer\n" +
        "@(Get-SmbShare | ForEach-Object {{ $_.Name }}) -contains 'weave-hidden'\n"
    )?
    if !out.success { return Err(common::failure("verify", out)) }
    if out.stdout.trim() != "True" { return Err("weave-hidden is gone") }
    Ok(true)
}
