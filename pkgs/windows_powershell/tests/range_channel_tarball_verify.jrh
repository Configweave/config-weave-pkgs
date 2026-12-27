use value
use shell
use without_msi

fn expect_version(root: string, want: string) -> Result[unit, string] {
    let out = shell::run(root + "/pwsh -NoProfile -NonInteractive -Command $PSVersionTable.PSVersion.ToString()", Value::Null)?
    if !out.success { return Err(root + "/pwsh does not run: " + out.stderr.trim()) }
    if out.stdout.trim() != want { return Err(root + "/pwsh reports " + out.stdout.trim() + ", not " + want) }
    Ok(())
}

fn verify(facts: Value) -> Result[bool, string] {
    expect_version("/opt/pwsh-replaced", "7.6.0-rc.1")?
    expect_version("/opt/pwsh-kept", "7.6.0-preview.4")?
    // The seeded stable build is unchanged after the error.
    expect_version("/opt/pwsh-none", "7.6.0")?
    expect_version("/opt/pwsh-stable", "7.6.0-rc.1")?
    without_msi::expect_range_messages("pwsh_range_channel_tarball",
        ["preview_range", "preview_in_range_kept", "stable_names_prerelease", "exact_stable_on_preview", "exact_preview_on_stable"],
        #{ "preview_none": ["7.6.1 - 7.6.7", ":preview"] }, #{})
}
