use value
use shell

fn expect_version(binary: string, want: string) -> Result[unit, string] {
    let out = shell::run(binary + " -NoProfile -NonInteractive -Command $PSVersionTable.PSVersion.ToString()", Value::Null)?
    if !out.success { return Err(binary + " does not run: " + out.stderr.trim()) }
    if out.stdout.trim() != want { return Err(binary + " reports " + out.stdout.trim() + ", not " + want) }
    Ok(())
}

fn verify(facts: Value) -> Result[bool, string] {
    expect_version("pwsh", "7.4.6")?
    expect_version("pwsh-preview", "7.6.0-rc.1")?
    Ok(true)
}
