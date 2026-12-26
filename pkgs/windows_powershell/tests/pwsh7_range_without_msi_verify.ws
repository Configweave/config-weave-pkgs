use value
use without_msi

fn verify(facts: Value) -> Result[bool, string] {
    without_msi::expect_version("C:\\Program Files\\PowerShell\\7\\pwsh.exe", "7.4.7")?
    without_msi::expect_version("C:\\cw-pwsh-range\\pwsh.exe", "7.7.1")?
    without_msi::expect_range_messages("pwsh7_range_without_msi", ["in_range_kept", "msi_range", "zip_range"],
        #{ "msi_range_none": ["7.4.8 - 7.4.9", "MSI", ":zip"], "msi_message": ["PowerShell-7.6.7-win-x64.msi"] },
        #{ "msi_message": ["7.7.1", "7.6.7", ":zip"] })
}
