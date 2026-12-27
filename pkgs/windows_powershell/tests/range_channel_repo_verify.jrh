use value
use shell
use without_msi

fn expect_version(binary: string, want: string) -> Result[unit, string] {
    let out = shell::run(binary + " -NoProfile -NonInteractive -Command $PSVersionTable.PSVersion.ToString()", Value::Null)?
    if !out.success { return Err(binary + " does not run: " + out.stderr.trim()) }
    if out.stdout.trim() != want { return Err(binary + " reports " + out.stdout.trim() + ", not " + want) }
    Ok(())
}

fn verify(facts: Value) -> Result[bool, string] {
    expect_version("pwsh", "7.4.6")?
    expect_version("pwsh-preview", "7.6.0-rc.1")?
    without_msi::expect_range_messages("pwsh_range_channel_repo", ["stable_range", "preview_range"], #{
        "preview_none": ["7.6.1 - 7.6.7", ":preview"],
        "exact_stable_on_preview": ["7.6.7", "channel :preview", "channel = :stable"],
        "exact_preview_on_stable": ["7.6.0-rc.1", "channel :stable", "channel = :preview"],
        "exact_preview_on_lts": ["7.6.0-rc.1", "channel :lts", "channel = :preview"]
    }, #{})
}
