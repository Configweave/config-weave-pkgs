use value
use shell

// What the steps' own check() cannot see: which certificate the endpoint
// serves, and that the expired one was left in the store.

fn verify(facts: Value) -> Result[bool, string] {
    let out = shell::powershell(
        "$ErrorActionPreference='Stop'; Import-Module WebAdministration; $now = Get-Date; " +
        "function T($ok, $what) {{ if ($ok) {{ 'ok ' + $what }} else {{ 'FAIL ' + $what }} }}; " +
        "function C($n) {{ Get-ChildItem Cert:\\LocalMachine\\My | Where-Object {{ $_.Subject -eq ('CN=' + $n) }} | Sort-Object NotAfter }}; " +
        "$e = @(C 'weave-expired.local'); " +
        "T ($e.Count -eq 2 -and $e[0].NotAfter -lt $now) 'the expired certificate was left in the store'; " +
        "T ($e[-1].NotAfter -gt $now.AddDays(200) -and $e[-1].HasPrivateKey) 'the new certificate was imported with its key'; " +
        "$b = @(Get-ChildItem IIS:\\SslBindings | Where-Object {{ [string]$_.Port -eq '8443' }}); " +
        "T ($b.Count -eq 1 -and [string]$b[0].Thumbprint -eq $e[-1].Thumbprint) 'port 8443 serves the new certificate'; " +
        "foreach ($n in 'weave-due.local', 'weave-url.local') {{ $d = @(C $n); " +
        "T ($d.Count -eq 2 -and $d[-1].NotAfter -gt $now.AddDays(200) -and $d[-1].HasPrivateKey) ($n + ' was renewed') }}; " +
        "T (@(C 'weave-same.local').Count -eq 1) 'weave-same.local was left alone'",
        Value::Null)?
    if !out.success { return Err("certificate checks failed: " + out.stderr.trim()) }
    let failed: List[string] = []
    for line in out.stdout.trim().split("\n") {
        let l = line.trim()
        if l.starts_with("FAIL") { failed.push(l.slice(5, l.len())) }
    }
    if failed.is_empty() { return Ok(true) }
    Err(failed.join("; "))
}
