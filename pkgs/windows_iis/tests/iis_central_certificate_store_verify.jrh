use value
use shell

// Only the access to the key changed: the store stays enabled and the
// recorded hash is the one from before.
fn verify(facts: Value) -> Result[bool, string] {
    let out = shell::powershell(
        "$ErrorActionPreference='Stop'; " +
        "function T($ok, $what) {{ if ($ok) {{ 'ok ' + $what }} else {{ 'FAIL ' + $what }} }}; " +
        "$k = Get-Item HKLM:\\SOFTWARE\\ConfigWeave\\windows_iis; " +
        "T ($k.GetValue('CcsSalt') -eq 'weave-old-salt' -and $k.GetValue('CcsSecretHash') -eq '2931f1f971e4631ebf70284da214f234f51c2914066a5a27386bd41aaa864499') 'the recorded hash is unchanged'; " +
        "$acl = (Get-Acl HKLM:\\SOFTWARE\\ConfigWeave\\windows_iis).Sddl; " +
        "T ($acl -match 'D:P' -and @([regex]::Matches($acl, '\\([^)]*\\)') | Where-Object {{ $_.Value -notmatch ';(SY|BA)\\)$' }}).Count -eq 0) ('only SYSTEM and Administrators can read the recorded hash: ' + $acl); " +
        "T ((Get-ItemProperty HKLM:\\SOFTWARE\\Microsoft\\IIS\\CentralCertProvider).Enabled -eq 1) 'the central certificate store is enabled'",
        Value::Null)?
    if !out.success { return Err("checks failed: " + out.stderr.trim()) }
    let failed: List[string] = []
    for line in out.stdout.trim().split("\n") {
        let l = line.trim()
        if l.starts_with("FAIL") { failed.push(l.slice(5, l.len())) }
    }
    if failed.is_empty() { return Ok(true) }
    Err(failed.join("; "))
}
