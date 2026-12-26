use value
use fs
use shell

// Asks openssl, with the default trust store of the host, whether each
// certificate is trusted: a self-signed CA certificate verifies only when it
// is in the store itself. The setup of each test leaves the certificates in
// /root/cw-certs and the directory for local certificates in
// /root/cw-certs/anchors.

fn sh(cmd: string) -> Result[CmdOutput, string] {
    shell::bash("export PATH=\"$PATH:/usr/sbin:/usr/bin:/sbin:/bin\"; " + cmd, Value::Null)
}

fn trusted(name: string) -> Result[bool, string] {
    Ok(sh("openssl verify /root/cw-certs/" + name + ".pem")?.success)
}

fn verify(facts: Value) -> Result[bool, string] {
    let dir = fs::read("/root/cw-certs/anchors")?.trim() + "/"
    for name in ["corp", "new"] {
        if !trusted(name)? { return Err(name + ".pem is not trusted") }
    }
    for name in ["old", "gone"] {
        if trusted(name)? { return Err(name + ".pem is still trusted") }
    }
    if fs::lexists(dir + "cw-gone.crt") { return Err("cw-gone.crt was not removed") }
    for f in ["cw-corp.crt", "cw-rotate.crt"] {
        let mode = sh("stat -c %a " + dir + f)?.stdout.trim()
        if mode != "644" { return Err(f + " has mode " + mode) }
    }
    // programs of other users read the store too
    let all = sh("find -L /etc/ssl/certs -maxdepth 1 -name 'ca-*.crt' ! -perm -o=r")?.stdout.trim()
    if all != "" { return Err("not readable for all users: " + all) }

    // Debian: the hashed directory, which some programs read in place of
    // the bundle, follows a rotation and holds no dead links
    if fs::exists("/etc/debian_version") {
        let hashed = sh("openssl verify -no-CAfile -no-CAstore -CApath /etc/ssl/certs /root/cw-certs/new.pem")?
        if !hashed.success { return Err("the new certificate is not in the hashed directory: " + hashed.stderr.trim()) }
        let dead = sh("find /etc/ssl/certs -type l ! -exec test -e {{}} \\; -print")?.stdout.trim()
        if dead != "" { return Err("dead links: " + dead) }
        if !trusted("stale")? { return Err("a file that was already in place was not taken into the store") }
        if fs::exists("/usr/local/share/cw-evil.crt") { return Err("a traversal name wrote outside the directory") }
        for f in ["cw-cut.crt", "cw-two.crt"] {
            if fs::lexists(dir + f) { return Err(f + " was written") }
        }
    }
    // Fedora: a refused certificate leaves the store as it was
    if fs::exists("/root/cw-certs/keep.pem") {
        if !trusted("keep")? { return Err("the certificate from before the refused step is not trusted any more") }
        if !sh("cmp /root/cw-certs/keep.pem " + dir + "cw-keep.crt")?.success { return Err("cw-keep.crt was not put back") }
        if fs::lexists(dir + "cw-leaf.crt") { return Err("the refused cw-leaf.crt was left behind") }
    }
    Ok(true)
}
