use value
use without_msi

fn verify(facts: Value) -> Result[bool, string] {
    without_msi::expect_version("C:\\Program Files\\PowerShell\\7\\pwsh.exe", "7.4.7")?
    without_msi::expect_messages("pwsh7_latest_without_msi_winget", "winget_latest", #{ "winget_fixed": "7.7.1", "winget_fixed_unlisted": "7.4.9" })
}
