use value
use fs
use shell

// /srv/pki/before holds a copy of every file from before the first apply.

fn sh(cmd: string) -> Result[string, string] {
    let out = shell::bash("cd /srv/pki/ca && " + cmd, Value::Null)?
    if !out.success { return Err(cmd + ": " + out.stderr.trim()) }
    Ok(out.stdout.trim())
}

fn end(f: string) -> string { "$(date -d \"$(openssl x509 -noout -enddate -in " + f + " | cut -d= -f2)\" +%s)" }

fn verify(facts: Value) -> Result[bool, string] {
    for f in ["outlives.crt", "kept.crt"] { sh("cmp " + f + " ../before/" + f)? }
    if fs::lexists("/srv/pki/ca/never.crt") { return Err("never.crt exists") }
    // at most the end of the CA, and less than two days before it
    for f in [["shortened.crt", "ca100.crt"], ["brief.crt", "ca20.crt"]] {
        sh("openssl verify -CAfile " + f[1] + " " + f[0])?
        sh("left=$((" + end(f[1]) + " - " + end(f[0]) + ")); echo \"the CA ends $left s later\" >&2; [ $left -ge 0 ] && [ $left -lt 172800 ]")?
    }
    if !fs::glob("/srv/pki/ca/.*.cw-tmp")?.is_empty() { return Err("a temp file was left behind") }
    Ok(true)
}
