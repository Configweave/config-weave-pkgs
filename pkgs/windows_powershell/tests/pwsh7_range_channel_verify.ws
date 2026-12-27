use value
use without_msi

fn verify(facts: Value) -> Result[bool, string] {
    without_msi::expect_version("C:\\Program Files\\PowerShell\\7\\pwsh.exe", "7.4.6")?
    without_msi::expect_version("C:\\Program Files\\PowerShell\\7-preview\\pwsh.exe", "7.6.0-rc.1")?
    without_msi::expect_version("C:\\cw-pwsh-preview\\pwsh.exe", "7.6.0-rc.1")?
    without_msi::expect_range_messages("pwsh7_range_channel", ["preview_in_range_kept", "preview_range", "preview_zip"], #{
        "preview_none": ["7.6.1 - 7.6.7", ":preview"],
        "preview_without_msi": ["7.6.7 || 7.7.0-preview.5", ":preview", "MSI", ":zip to install 7.7.0-preview.5"],
        "stable_none": [">=7.6.0-preview.5 <=7.6.0-rc.1", ":stable"],
        "stable_picks_stable": ["PowerShell-7.4.7-win-x64.msi"]
    }, #{})
}
