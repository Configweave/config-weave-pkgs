use value
use without_msi

fn verify(facts: Value) -> Result[bool, string] {
    without_msi::expect_version("C:\\Program Files\\PowerShell\\7\\pwsh.exe", "7.4.7")?
    without_msi::expect_range_messages("pwsh7_range_without_msi_winget", ["in_range_kept", "winget_range"],
        #{ "winget_range_none": ["7.4.8 - 7.4.9", "MSI", ":zip"], "winget_range_prerelease": [">=7.6.0-preview.5 <=7.6.0-rc.1", ":stable"], "winget_exact_prerelease": ["7.6.0-rc.1", "channel :stable", "channel = :preview"] }, #{})
}
