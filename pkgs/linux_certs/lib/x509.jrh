use value
use fs
use shell
use encoding
use common

// Reads keys, requests and certificates: openssl gives them in PEM, and the
// DER in it is compared here, because the text that openssl prints differs
// from release to release.

fn installed() -> bool {
    if let Ok(out) = shell::bash("command -v openssl", Value::Null) { out.success } else { false }
}

fn need() -> Result[unit, string] {
    if installed() { return Ok(()) }
    Err("openssl is not installed; install the openssl package first")
}

// One element: its content is b[body..end].
struct Tlv {
    tag: int,
    body: int,
    end: int,
}

fn element(b: List[int], at: int) -> Result[Tlv, string] {
    if at + 2 > b.len() { return Err("cut off DER") }
    let len = b[at + 1]
    let body = at + 2
    if len >= 128 {
        let count = len - 128
        if count < 1 || count > 3 || body + count > b.len() { return Err("bad length in DER") }
        len = 0
        let i = 0
        while i < count {
            len = len * 256 + b[body + i]
            i = i + 1
        }
        body = body + count
    }
    if body + len > b.len() { return Err("cut off DER") }
    Ok(Tlv { tag: b[at], body: body, end: body + len })
}

fn children(b: List[int], t: Tlv) -> Result[List[Tlv], string] {
    let out: List[Tlv] = []
    let at = t.body
    while at < t.end {
        let e = element(b, at)?
        out.push(e)
        at = e.end
    }
    Ok(out)
}

fn child(b: List[int], t: Tlv, n: int) -> Result[Tlv, string] {
    let all = children(b, t)?
    if n >= all.len() { return Err("a part is missing in DER") }
    Ok(all[n])
}

fn hex(b: List[int], t: Tlv) -> string {
    let digits = "0123456789abcdef"
    let out: List[string] = []
    let i = t.body
    while i < t.end {
        let h = b[i] / 16
        let l = b[i] - h * 16
        out.push(digits.slice(h, h + 1) + digits.slice(l, l + 1))
        i = i + 1
    }
    out.join("")
}

// An object identifier in dotted form.
fn oid(b: List[int], t: Tlv) -> string {
    let out: List[string] = []
    let v = 0
    let i = t.body
    while i < t.end {
        if b[i] >= 128 {
            v = v * 128 + b[i] - 128
        } else {
            v = v * 128 + b[i]
            if out.is_empty() {
                let first = if v < 80 { v / 40 } else { 2 }
                out.push(str(first))
                v = v - first * 40
            }
            out.push(str(v))
            v = 0
        }
        i = i + 1
    }
    out.join(".")
}

// The bytes of the first PEM block in the text.
fn pem_der(text: string) -> Result[List[int], string] {
    let parts = text.split("-----")
    if parts.len() < 4 { return Err("no PEM block") }
    encoding::base64_decode(parts[2].replace("\n", "").replace("\r", ""))
}

// An extension, as the line of an openssl extension file that makes it
// again. OpenSSL adds the two key identifiers on its own, so they are not
// part of what is asked for.
fn extensions(b: List[int], list: Tlv) -> Result[List[string], string] {
    let out: List[string] = []
    for e in children(b, list)? {
        let parts = children(b, e)?
        if parts.len() < 2 { return Err("bad extension in DER") }
        let id = oid(b, parts[0])
        if id == "2.5.29.14" || id == "2.5.29.35" { continue }
        let critical = parts.len() == 3 && b[parts[1].body] != 0
        out.push(id + "=" + (if critical { "critical," } else { "" }) + "DER:" + hex(b, parts[parts.len() - 1]))
    }
    Ok(out)
}

// What a request or a certificate says. A request has no issuer.
struct Doc {
    subject: string,
    issuer: string,
    key: string,
    extensions: List[string],
}

fn openssl(args: string, input: string) -> Result[CmdOutput, string] {
    shell::bash("openssl " + args, Value::Map(#{ "stdin": Value::String(input) }))
}

// Whether a file is a certificate (kind x509) or a request (kind req), in PEM
// or in DER. OpenSSL also takes a certificate out of DER that holds a key
// too, so DER has to be the same bytes when openssl writes it again.
fn reads(kind: string, p: string) -> Result[bool, string] {
    if openssl(kind + " -inform PEM -noout -in " + common::q(p), "")?.success { return Ok(true) }
    let out = openssl(kind + " -inform DER -in " + common::q(p), "")?
    if !out.success { return Ok(false) }
    Ok(pem_der(out.stdout)? == fs::read_bytes(p)?)
}

// Whether the certificate in the file is still valid after `secs`.
fn lasts(p: string, secs: int) -> Result[bool, string] {
    Ok(openssl("x509 -noout -checkend " + str(secs) + " -in " + common::q(p), "")?.success)
}

// The bytes of a request's content without its signature, which differs
// each time.
fn request_info(pem: string) -> Result[string, string] {
    let b = pem_der(pem)?
    Ok(hex(b, child(b, element(b, 0)?, 0)?))
}

// The request in a file as PEM, with its signature checked. openssl 1.1
// reports a bad signature only as text.
fn read_request(p: string) -> Result[string, string] {
    let out = openssl("req -verify -in " + common::q(p), "")?
    if !out.success || out.stderr.contains("verify failure") { return Err(p + " holds no valid certificate request") }
    Ok(out.stdout)
}

fn request(p: string) -> Result[Doc, string] {
    let b = pem_der(read_request(p)?)?
    let info = children(b, child(b, element(b, 0)?, 0)?)?
    if info.len() < 3 { return Err(p + " holds no valid certificate request") }
    let exts: List[string] = []
    if info.len() > 3 {
        for attr in children(b, info[3])? {
            let id = oid(b, child(b, attr, 0)?)
            // extensionRequest, and Microsoft's name for the same
            if id == "1.2.840.113549.1.9.14" || id == "1.3.6.1.4.1.311.2.1.14" {
                exts = extensions(b, child(b, child(b, attr, 1)?, 0)?)?
            }
        }
    }
    Ok(Doc { subject: hex(b, info[1]), issuer: "", key: hex(b, info[2]), extensions: exts })
}

// The first certificate in a file.
fn certificate(p: string) -> Result[Doc, string] {
    let out = openssl("x509 -in " + common::q(p), "")?
    if !out.success { return Err(p + " holds no certificate") }
    let b = pem_der(out.stdout)?
    let tbs = children(b, child(b, element(b, 0)?, 0)?)?
    // [0] version, serial, algorithm, issuer, validity, subject, key, ...
    let n = if tbs.len() > 0 && tbs[0].tag == 160 { 1 } else { 0 }
    if tbs.len() < n + 6 { return Err(p + " holds no certificate") }
    let exts: List[string] = []
    for t in tbs { if t.tag == 163 { exts = extensions(b, child(b, t, 0)?)? } }
    Ok(Doc { subject: hex(b, tbs[n + 4]), issuer: hex(b, tbs[n + 2]), key: hex(b, tbs[n + 5]), extensions: exts })
}

// "rsa 3072", "ecdsa p256", "ed25519" or the identifier of another kind.
// -passin keeps openssl from asking for the passphrase of an encrypted key.
fn key_kind(p: string) -> Result[string, string] {
    let out = openssl("pkey -passin pass: -pubout -in " + common::q(p), "")?
    if !out.success { return Err(p + " holds no private key that openssl can read without a passphrase") }
    let b = pem_der(out.stdout)?
    let spki = element(b, 0)?
    let alg = children(b, child(b, spki, 0)?)?
    let id = oid(b, alg[0])
    if id == "1.3.101.112" { return Ok("ed25519") }
    if id == "1.2.840.10045.2.1" {
        let curve = if alg.len() > 1 && alg[1].tag == 6 { oid(b, alg[1]) } else { "with explicit parameters" }
        if curve == "1.2.840.10045.3.1.7" { return Ok("ecdsa p256") }
        if curve == "1.3.132.0.34" { return Ok("ecdsa p384") }
        if curve == "1.3.132.0.35" { return Ok("ecdsa p521") }
        return Ok("ecdsa " + curve)
    }
    if id != "1.2.840.113549.1.1.1" { return Ok("type " + id) }
    // The bit string holds one byte of padding count, then the modulus and
    // the exponent.
    let modulus = child(b, element(b, child(b, spki, 1)?.body + 1)?, 0)?
    let i = modulus.body
    while i < modulus.end && b[i] == 0 { i = i + 1 }
    let bits = (modulus.end - i) * 8
    if i < modulus.end {
        let top = b[i]
        while top < 128 {
            top = top * 2
            bits = bits - 1
        }
    }
    Ok("rsa " + str(bits))
}
