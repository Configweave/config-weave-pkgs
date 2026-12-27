use value
use fs
use shell

// Asks openssl what the keys, requests and certificates in /srv/pki/new are.

fn sh(cmd: string) -> Result[string, string] {
    let out = shell::bash("cd /srv/pki/new && " + cmd, Value::Null)?
    if !out.success { return Err(cmd + ": " + out.stderr.trim()) }
    Ok(out.stdout.trim())
}

fn expect(cmd: string, want: string) -> Result[unit, string] {
    let got = sh(cmd)?
    if got != want { return Err(cmd + ": expected '" + want + "', got '" + got + "'") }
    Ok(())
}

fn expect_in(cmd: string, wants: List[string]) -> Result[unit, string] {
    let got = sh(cmd)?
    for w in wants { if !got.contains(w) { return Err(cmd + ": no '" + w + "' in: " + got) } }
    Ok(())
}

fn verify(facts: Value) -> Result[bool, string] {
    expect("stat -c '%a %u %g' server.key", "640 1234 4321")?
    expect("stat -c '%a %u %g' ca.key self.key | sort -u", "600 0 0")?
    expect("stat -c '%a %u %g' server.crt", "640 0 4321")?
    expect("stat -c '%a %u %g' server.csr ca.csr self.csr ca.crt self.crt | sort -u", "644 0 0")?
    expect("ls -A | wc -l", "9")?

    expect_in("openssl pkey -in server.key -noout -text", ["2048 bit"])?
    expect_in("openssl pkey -in ca.key -noout -text", ["384"])?
    expect_in("openssl pkey -in self.key -noout -text", ["ED25519"])?

    // the certificate is for this key, and the CA signed it
    for n in ["server", "ca", "self"] {
        let key = sh("openssl pkey -pubout -in " + n + ".key")?
        expect("openssl req -noout -pubkey -in " + n + ".csr", key)?
        expect("openssl x509 -noout -pubkey -in " + n + ".crt", key)?
    }
    expect("openssl verify -CAfile ca.crt server.crt", "server.crt: OK")?
    expect("openssl verify -purpose sslserver -verify_hostname a.cw-test.invalid -CAfile ca.crt server.crt", "server.crt: OK")?
    expect("openssl verify -purpose sslclient -verify_ip 2001:db8::7 -CAfile ca.crt server.crt", "server.crt: OK")?
    expect("openssl verify -verify_ip 192.0.2.7 -CAfile ca.crt server.crt", "server.crt: OK")?
    expect("openssl verify -CAfile self.crt self.crt", "self.crt: OK")?

    let subject = "openssl x509 -noout -subject -nameopt sep_multiline,utf8 -in server.crt"
    expect_in(subject, ["C=AU", "ST=QLD", "L=Brisbane", "OU=Web", "CN=www.cw-test.invalid", "O=Zoë \"R&D\" $HOME #1 \\ 'x'"])?
    expect_in("openssl x509 -noout -text -in server.crt", ["Digital Signature, Key Encipherment", "CA:FALSE"])?
    expect_in("openssl x509 -noout -text -in ca.crt", ["CA:TRUE", "Certificate Sign, CRL Sign"])?
    expect_in("openssl x509 -noout -text -in self.crt", ["CA:FALSE"])?

    // the lifetimes: 90 days, 10 years and the default of a year
    for l in [["server", "89", "91"], ["ca", "3649", "3651"], ["self", "364", "366"]] {
        sh("openssl x509 -noout -checkend $((" + l[1] + " * 86400)) -in " + l[0] + ".crt")?
        sh("! openssl x509 -noout -checkend $((" + l[2] + " * 86400)) -in " + l[0] + ".crt")?
    }

    // each file that got an owner was closed and had no final name yet
    if fs::exists("/srv/chown.log") {
        expect("sort -u /srv/chown.log", "600 0 /srv/pki/new/.server.crt.cw-tmp\n600 0 /srv/pki/new/.server.key.cw-tmp")?
    }
    Ok(true)
}
