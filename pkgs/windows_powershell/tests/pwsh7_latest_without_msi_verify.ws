use value
use without_msi

fn verify(facts: Value) -> Result[bool, string] {
    without_msi::expect_version("C:\\Program Files\\PowerShell\\7\\pwsh.exe", "7.4.7")?
    without_msi::expect_version("C:\\cw-pwsh-stable\\pwsh.exe", "7.7.1")?
    without_msi::expect_messages("pwsh7_latest_without_msi", "msi_latest", #{ "msi_fixed": "7.7.1" })
}
