use value
use fs
use log
use path
use shell
use encoding
use common

// ---------------------------------------------------------------------------
// A CA certificate in the system trust store.
//
// Every distribution has a directory for local certificates and a tool that
// generates the files programs read from it. The file in the directory alone
// proves nothing, because the tool may not have run since, so check also
// looks for the certificate in the generated bundle.
// ---------------------------------------------------------------------------

struct Store {
    // where local certificates go
    anchors: string,
    // the generated PEM bundle
    bundle: string,
    // the tool that generates it, and its arguments
    tool: string,
    args: string,
}

// --fresh: without it, Debian's tool does not hash a certificate that was
// replaced under the same name and leaves the links of a removed one, and
// SUSE's can take the old bundle for current. Alpine's tool ignores it.
fn debian() -> Store {
    Store { anchors: "/usr/local/share/ca-certificates", bundle: "/etc/ssl/certs/ca-certificates.crt", tool: "update-ca-certificates", args: " --fresh" }
}

fn stores() -> List[Store] {
    [
        // RHEL, Fedora
        Store { anchors: "/etc/pki/ca-trust/source/anchors", bundle: "/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem", tool: "update-ca-trust", args: "" },
        // Arch
        Store { anchors: "/etc/ca-certificates/trust-source/anchors", bundle: "/etc/ca-certificates/extracted/tls-ca-bundle.pem", tool: "update-ca-trust", args: "" },
        // SUSE
        Store { anchors: "/etc/pki/trust/anchors", bundle: "/var/lib/ca-certificates/ca-bundle.pem", tool: "update-ca-certificates", args: " --fresh" },
        // Debian, Ubuntu, Alpine
        debian(),
    ]
}

// The full path of a tool: the PATH of the agent may lack the sbin
// directories.
fn tool_path(name: string) -> Option[string] {
    for d in ["/usr/sbin/", "/usr/bin/", "/sbin/", "/bin/"] {
        if fs::is_file(d + name) { return Some(d + name) }
    }
    None
}

// The trust store of this host, or None while ca-certificates is missing.
fn find_store() -> Option[Store] {
    for s in stores() {
        if fs::is_dir(s.anchors) { return Some(s) }
    }
    if tool_path("update-ca-certificates").is_some() { return Some(debian()) }
    None
}

fn cert_path(store: Store, name: string) -> string { path::join(store.anchors, name + ".crt") }

fn cert_name(params: Value) -> Result[string, string] {
    let name = common::param_str(params, "name", "")
    common::file_name("name", name)?
    if name.ends_with(".crt") { return Err("'name' must not end with .crt: the extension is added") }
    Ok(name)
}

// Whether the bytes are one DER SEQUENCE of exactly their own length, which
// a certificate that lost a line is not.
fn is_der_sequence(b: List[int]) -> bool {
    let n = b.len()
    if n < 2 || b[0] != 48 { return false }
    if b[1] < 128 { return n == 2 + b[1] }
    let count = b[1] - 128
    if count < 1 || count > 3 || n < 2 + count { return false }
    let len = 0
    let i = 0
    while i < count {
        len = len * 256 + b[2 + i]
        i = i + 1
    }
    n == 2 + count + len
}

// The base64 text of the one certificate in 'content', without line breaks.
// Debian's tool copies whatever a file holds into the bundle, where a broken
// certificate can stop every program that reads it, so it is refused here.
fn cert_body(params: Value) -> Result[string, string] {
    let content = common::param_str(params, "content", "")
    if content.trim() == "" { return Err("missing 'content' parameter") }
    let begin = "-----BEGIN CERTIFICATE-----"
    let end = "-----END CERTIFICATE-----"
    let parts = content.split(begin)
    if parts.len() < 2 { return Err("'content' holds no PEM certificate (no BEGIN CERTIFICATE line)") }
    if parts.len() > 2 || content.split("-----BEGIN ").len() > 2 {
        return Err("'content' must hold exactly one certificate and nothing else in PEM; use one step for each certificate")
    }
    let rest = parts[1].split(end)
    if rest.len() != 2 { return Err("'content' is not a valid certificate: it needs one END CERTIFICATE line, after the BEGIN line") }
    let body = rest[0].replace("\n", "").replace("\r", "").replace(" ", "").replace("\t", "")
    if let Ok(der) = encoding::base64_decode(body) {
        if is_der_sequence(der) { return Ok(body) }
    }
    Err("'content' is not a valid certificate: the text between BEGIN and END is damaged or cut off")
}

// The file as written: only the certificate, in lines of 64 characters.
fn pem(body: string) -> string {
    let lines = ["-----BEGIN CERTIFICATE-----"]
    let i = 0
    while i < body.len() {
        let j = if i + 64 < body.len() { i + 64 } else { body.len() }
        lines.push(body.slice(i, j))
        i = j
    }
    lines.push("-----END CERTIFICATE-----")
    lines.join("\n") + "\n"
}

// Compared without line breaks, and by the shell because the certificates
// of other files may carry comments that are not UTF-8.
fn in_bundle(store: Store, body: string) -> Result[bool, string] {
    if !fs::is_file(store.bundle) { return Ok(false) }
    let cmd = "tr -d '\\r\\n' < " + common::q(store.bundle) + " | LC_ALL=C grep -qF -e " + common::q("-----BEGIN CERTIFICATE-----" + body + "-----END")
    let out = shell::bash(cmd, Value::Null)?
    if out.code > 1 { return Err(common::cmd_err("reading " + store.bundle, out)) }
    Ok(out.success)
}

// A regular file, not a link, with this text and mode 0644: programs of
// every user read it through the links in /etc/ssl/certs.
fn file_current(p: string, text: string) -> bool {
    if let Ok(meta) = fs::metadata(p) {
        let mode = if let Some(v) = meta.get("mode") { v.as_int().unwrap_or(0) } else { 0 }
        if mode != 420 { return false }
    }
    if let Ok(have) = fs::read(p) { have == text } else { false }
}

// Whether something in the directory for local certificates was added or
// deleted after the bundle was generated. A deleted file leaves no other
// trace: it is why a certificate can be trusted with no file of its own.
// busybox compares whole seconds, so a change in the second of the update
// itself is not seen there.
fn behind(store: Store) -> Result[bool, string] {
    Ok(shell::bash("[ " + common::q(store.anchors) + " -nt " + common::q(store.bundle) + " ]", Value::Null)?.success)
}

// Whether the removal of a certificate whose file is gone still has to reach
// the bundle. With the certificate known, a bundle without it needs nothing.
// A bundle that is up to date and still has it took it from elsewhere, such
// as the distribution's own list, and that copy stays.
fn removal_pending(store: Store, body: string) -> Result[bool, string] {
    if !fs::is_file(store.bundle) || !behind(store)? { return Ok(false) }
    if body == "" { return Ok(true) }
    in_bundle(store, body)
}

// The certificate that :absent was told about, or "": content is optional
// there, and a damaged one was never an error.
fn removed_body(params: Value) -> string { cert_body(params).unwrap_or("") }

fn update(store: Store) -> Result[unit, string] {
    if let Some(tool) = tool_path(store.tool) {
        let out = shell::bash("umask 022; PATH=\"$PATH:/usr/sbin:/usr/bin:/sbin:/bin\" " + tool + store.args, Value::Null)?
        if !out.success { return Err(common::cmd_err(store.tool, out)) }
        return Ok(())
    }
    Err(store.tool + " is not installed; install the ca-certificates package first")
}

fn write(p: string, data: List[int]) -> Result[unit, string] {
    let tmp = path::join(path::parent(p), "." + path::filename(p) + ".cw-tmp")
    fs::write_bytes(tmp, data)?
    fs::chmod(tmp, Value::String("0644"))?
    fs::move(tmp, p)
}

// Update the store, and for a certificate that must be there, look whether
// it arrived: p11-kit leaves out what is not a CA certificate and still
// succeeds.
fn refresh(store: Store, body: string) -> Result[unit, string] {
    update(store)?
    if body == "" {
        // A tool that found nothing to change can leave the old bundle in
        // place, which is now up to date all the same.
        if fs::is_file(store.bundle) && behind(store)? {
            let out = shell::bash("touch -- " + common::q(store.bundle), Value::Null)?
            if !out.success { return Err(common::cmd_err("touch " + store.bundle, out)) }
        }
        return Ok(())
    }
    if !in_bundle(store, body)? {
        return Err(store.tool + " did not put the certificate into " + store.bundle + "; is it a CA certificate (basic constraints CA:TRUE)?")
    }
    Ok(())
}

fn check(params: Value) -> Result[CheckResult, string] {
    let present = common::want_present(params)?
    let name = cert_name(params)?
    let body = if present { cert_body(params)? } else { "" }
    if let Some(store) = find_store() {
        let p = cert_path(store, name)
        if !present {
            if fs::lexists(p) || removal_pending(store, removed_body(params))? { return Ok(CheckResult::NotConfigured) }
            return Ok(CheckResult::AlreadyConfigured)
        }
        if !file_current(p, pem(body)) || !in_bundle(store, body)? { return Ok(CheckResult::NotConfigured) }
        return Ok(CheckResult::AlreadyConfigured)
    }
    // An earlier step may install ca-certificates; apply says so if not.
    if present { Ok(CheckResult::NotConfigured) } else { Ok(CheckResult::AlreadyConfigured) }
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let present = common::want_present(params)?
    let name = cert_name(params)?
    let body = if present { cert_body(params)? } else { "" }
    if let Some(store) = find_store() {
        let p = cert_path(store, name)
        if !present && !fs::lexists(p) && !removal_pending(store, removed_body(params))? { return Ok(ApplyResult::Success) }
        let had = fs::is_file(p)
        let old: List[int] = if had { fs::read_bytes(p)? } else { [] }
        if present {
            log::info("trusting " + p)
            fs::mkdir(store.anchors)?
            write(p, encoding::utf8(pem(body)))?
        } else {
            log::info("removing " + p)
            if fs::lexists(p) { fs::delete(p)? }
        }
        if let Err(e) = refresh(store, body) {
            // Back to the old file, so that the next check does not take a
            // store that was not updated for done.
            if had { write(p, old)? } else if fs::lexists(p) { fs::delete(p)? }
            update(store).unwrap_or(())
            return Err(e)
        }
        return Ok(ApplyResult::Success)
    }
    if present { return Err("no trust store found on this host; install the ca-certificates package first") }
    Ok(ApplyResult::Success)
}
