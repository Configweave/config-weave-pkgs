use value
use fs
use shell

// /srv/pki/before holds a copy of every file from before the first apply.

fn sh(cmd: string) -> Result[string, string] {
    let out = shell::bash("cd /srv/pki/files && " + cmd, Value::Null)?
    if !out.success { return Err(cmd + ": " + out.stderr.trim()) }
    Ok(out.stdout.trim())
}

fn verify(facts: Value) -> Result[bool, string] {
    for f in ["der.key", "encrypted.der", "bundle.p12", "bundle.pem", "bundle.der", "request-bundle.pem", "notes.txt", "cert.pem", "request.pem"] {
        sh("cmp " + f + " ../before/" + f)?
    }
    let key = sh("openssl pkey -pubout -in leaf.key")?
    for f in ["cert.der", "empty.crt"] {
        if sh("openssl x509 -inform PEM -noout -pubkey -in " + f)? != key { return Err(f + " is not the new certificate") }
    }
    for f in ["request.der", "empty.csr"] {
        if sh("openssl req -inform PEM -noout -pubkey -in " + f)? != key { return Err(f + " is not the new request") }
    }
    if !fs::glob("/srv/pki/files/.*.cw-tmp")?.is_empty() { return Err("a temp file was left behind") }
    Ok(true)
}
