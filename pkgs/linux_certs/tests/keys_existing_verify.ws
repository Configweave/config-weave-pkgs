use value
use fs
use shell

// /srv/pki/before holds a copy of every file from before the first apply.

fn sh(cmd: string) -> Result[string, string] {
    let out = shell::bash("cd /srv/pki/old && " + cmd, Value::Null)?
    if !out.success { return Err(cmd + ": " + out.stderr.trim()) }
    Ok(out.stdout.trim())
}

fn expect(cmd: string, want: string) -> Result[unit, string] {
    let got = sh(cmd)?
    if got != want { return Err(cmd + ": expected '" + want + "', got '" + got + "'") }
    Ok(())
}

fn verify(facts: Value) -> Result[bool, string] {
    for f in ["keep.key", "refuse.key", "encrypted.key", "leaf.key", "ca.key", "ca.crt", "leaf.csr", "sub.csr", "fresh.crt", "short.crt", "kept.crt"] {
        sh("cmp " + f + " ../before/" + f)?
    }
    for f in ["replace.key", "rekey.csr", "rename.csr", "rename.crt", "due.crt", "other.crt"] {
        sh("! cmp -s " + f + " ../before/" + f)?
    }
    expect("stat -c '%a %u' keep.key", "600 65534")?
    expect("stat -c '%a %u %g' replace.key", "600 65534 65534")?
    if !sh("openssl pkey -in replace.key -noout -text")?.contains("ED25519") { return Err("replace.key is not an Ed25519 key") }
    if fs::read_link("/srv/pki/old/link.key").is_err() { return Err("link.key is no symlink any more") }

    expect("openssl req -noout -pubkey -in rekey.csr", sh("openssl pkey -pubout -in keep.key")?)?
    for f in ["due", "rename", "other"] {
        expect("openssl verify -CAfile ca.crt " + f + ".crt", f + ".crt: OK")?
        sh("openssl x509 -noout -checkend $((360 * 86400)) -in " + f + ".crt")?
    }
    expect("openssl verify -verify_hostname new.cw-test.invalid -CAfile ca.crt rename.crt", "rename.crt: OK")?

    for f in ["open.key", "owner.key", "bad.csr", "wrong.crt", "sub.crt", "life.crt", "none.crt", "gone.key", "gone.csr", "gone.crt"] {
        if fs::lexists("/srv/pki/old/" + f) { return Err(f + " exists") }
    }
    if !fs::glob("/srv/pki/old/.*.cw-tmp")?.is_empty() { return Err("a temp file was left behind") }
    Ok(true)
}
