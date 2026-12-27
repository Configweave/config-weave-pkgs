use value
use fs
use log
use path
use common
use files
use x509

// ---------------------------------------------------------------------------
// A certificate for a request, signed by a CA whose key is on this host or
// by the key of the request itself.
//
// check compares the certificate with the request and the issuer, and asks
// for a new one when it expires within renew_before.
// ---------------------------------------------------------------------------

struct Want {
    path: string,
    csr: string,
    // "" for a self-signed certificate
    ca: string,
    // the key that signs
    key: string,
    days: int,
    renew_secs: int,
}

fn want(params: Value) -> Result[Want, string] {
    let p = common::param_path(params, "path")?
    let csr = common::param_path(params, "csr")?
    let own = common::param_str(params, "private_key", "") != ""
    let by_ca = common::param_str(params, "ca_certificate", "") != "" || common::param_str(params, "ca_private_key", "") != ""
    if own == by_ca { return Err("give either 'private_key' for a self-signed certificate, or 'ca_certificate' and 'ca_private_key'") }
    let ca = if own { "" } else { common::param_path(params, "ca_certificate")? }
    let key = common::param_path(params, if own { "private_key" } else { "ca_private_key" })?
    for other in [csr, ca, key] {
        if other != "" && path::normalize(other) == path::normalize(p) { return Err("'path' is also an input of this step: " + p) }
    }
    let days = common::param_int(params, "valid_days", 365)
    if days < 1 || days > 36500 { return Err("invalid 'valid_days' " + str(days) + " (expected 1 to 36500)") }
    let secs = common::param_int(params, "renew_before", 2592000000000000) / 1000000000
    if secs < 0 { return Err("'renew_before' must not be negative") }
    if days * 86400 <= secs { return Err("'valid_days' (" + str(days) + ") must be longer than 'renew_before', or every run replaces the certificate") }
    files::require_regular(p)?
    files::require_kind(p, "x509", "a certificate")?
    Ok(Want { path: p, csr: csr, ca: ca, key: key, days: days, renew_secs: secs })
}

fn basic_constraints(ext: string) -> bool { ext.starts_with("2.5.29.19=") }

// Whether the basic constraints say anything but "no CA": the two ways to
// write that are known, and everything else counts as a CA.
fn is_ca(ext: string) -> bool { basic_constraints(ext) && !ext.ends_with("DER:3000") && !ext.ends_with("DER:3003010100") }

// The extensions of the certificate: those of the request, and that it is
// no CA when the request does not say.
fn wanted_extensions(w: Want) -> Result[List[string], string] {
    let r = x509::request(w.csr)?
    if w.ca != "" && r.extensions.any(|e| is_ca(e)) {
        return Err(w.csr + " asks for a CA certificate, which only a self-signed certificate can be")
    }
    let out: List[string] = []
    for e in r.extensions { out.push(e) }
    if !out.any(|e| basic_constraints(e)) { out.push("2.5.29.19=critical,DER:3000") }
    Ok(out)
}

fn same_set(a: List[string], b: List[string]) -> bool {
    a.len() == b.len() && a.all(|x| b.contains(x)) && b.all(|x| a.contains(x))
}

// Why the certificate in the file is not the one that is asked for, or "".
fn mismatch(p: string, w: Want) -> Result[string, string] {
    let r = x509::request(w.csr)?
    let exts = wanted_extensions(w)?
    if !fs::is_file(p) { return Ok("it does not exist") }
    if let Ok(c) = x509::certificate(p) {
        if c.key != r.key { return Ok("it is for another key than the request") }
        if c.subject != r.subject { return Ok("it has another subject than the request") }
        if !same_set(c.extensions, exts) { return Ok("it has other names or usages than the request") }
        let issuer = if w.ca == "" { r.subject } else { x509::certificate(w.ca)?.subject }
        if c.issuer != issuer { return Ok("it has another issuer") }
        let trust = common::q(if w.ca == "" { p } else { w.ca })
        // The signature only: expiry is checked below, and a CA's own in require_ca.
        if !x509::openssl("verify -no_check_time -partial_chain -check_ss_sig -trusted " + trust + " " + common::q(p), "")?.success {
            return Ok("openssl verify does not accept its signature or its issuer")
        }
        if !x509::lasts(p, w.renew_secs)? {
            return Ok("it has expired or expires within renew_before")
        }
        return Ok("")
    }
    Ok("the file holds no certificate")
}

// The inputs that do not exist yet.
fn missing(w: Want) -> List[string] { [w.csr, w.ca, w.key].filter(|f| f != "" && !fs::is_file(f)) }

// No client accepts a certificate whose CA has expired, however long the
// certificate itself is valid.
fn require_ca(w: Want) -> Result[unit, string] {
    readable_ca(w)?
    if ca_expired(w)? { return Err("the CA certificate " + w.ca + " has expired") }
    Ok(())
}

fn readable_ca(w: Want) -> Result[unit, string] {
    if w.ca == "" { return Ok(()) }
    x509::certificate(w.ca)?
    Ok(())
}

fn ca_expired(w: Want) -> Result[bool, string] { Ok(w.ca != "" && !x509::lasts(w.ca, 0)?) }

// The days of a new certificate: valid_days, or fewer when the CA ends
// before that. The hour is for the time until openssl signs.
fn days(w: Want) -> Result[int, string] {
    if w.ca == "" || x509::lasts(w.ca, w.days * 86400 + 3600)? { return Ok(w.days) }
    // the CA lasts for `fits` days and not for `over`
    let fits = 0
    let over = w.days
    while over - fits > 1 {
        let mid = (fits + over) / 2
        if x509::lasts(w.ca, mid * 86400 + 3600)? { fits = mid } else { over = mid }
    }
    if fits * 86400 <= w.renew_secs {
        return Err("the CA certificate " + w.ca + " ends too soon: a new certificate would expire within renew_before; renew the CA certificate first")
    }
    log::info("the new certificate is valid for " + str(fits) + " days, not " + str(w.days) + ", because the CA certificate " + w.ca + " ends then")
    Ok(fits)
}

fn check(params: Value) -> Result[CheckResult, string] {
    if !common::want_present(params)? {
        if fs::lexists(common::param_path(params, "path")?) { return Ok(CheckResult::NotConfigured) }
        return Ok(CheckResult::AlreadyConfigured)
    }
    let w = want(params)?
    let a = files::attrs(params, "0644")?
    // Earlier steps may install openssl and make the inputs; apply says so
    // if not.
    if !x509::installed() || !missing(w).is_empty() { return Ok(CheckResult::NotConfigured) }
    readable_ca(w)?
    let why = mismatch(w.path, w)?
    // An earlier step may renew the CA certificate; apply says so if not.
    if ca_expired(w)? {
        log::warn("the CA certificate " + w.ca + " has expired")
        return Ok(CheckResult::NotConfigured)
    }
    if why == "" && files::attrs_ok(w.path, a)? { return Ok(CheckResult::AlreadyConfigured) }
    if why != "" { log::info(w.path + ": " + why) }
    Ok(CheckResult::NotConfigured)
}

// The serial number is random, so that no file has to count.
fn sign(w: Want, exts: List[string]) -> Result[string, string] {
    let signer = if w.ca == "" { "-signkey " + common::q(w.key) } else { "-CA " + common::q(w.ca) + " -CAkey " + common::q(w.key) }
    let lines = ["[extensions]", "subjectKeyIdentifier=hash"]
    if w.ca != "" { lines.push("authorityKeyIdentifier=keyid,issuer") }
    for e in exts { lines.push(e) }
    let serial = x509::openssl("rand -hex 16", "")?
    if !serial.success { return Err(common::cmd_err("openssl rand", serial)) }
    let cmd = "openssl x509 -req -in " + common::q(w.csr) + " " + signer + " -passin pass: -days " + str(days(w)?) +
        " -set_serial 0x" + serial.stdout.trim() + " -extfile /proc/self/fd/0 -extensions extensions"
    files::create(w.path, "openssl x509", cmd, lines.join("\n") + "\n")
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    if !common::want_present(params)? {
        files::remove(common::param_path(params, "path")?)?
        return Ok(ApplyResult::Success)
    }
    let w = want(params)?
    let a = files::attrs(params, "0644")?
    x509::need()?
    let lost = missing(w)
    if !lost.is_empty() { return Err(lost.join(" and ") + " not found; make every input in an earlier step") }
    require_ca(w)?
    let why = mismatch(w.path, w)?
    if why == "" {
        files::set_attrs(w.path, a)?
        return Ok(ApplyResult::Success)
    }
    log::info("signing a new certificate for " + w.path + ": " + why)
    let tmp = sign(w, wanted_extensions(w)?)?
    // A key that is not the one of the request, or a CA certificate that may
    // not sign, shows only in the result.
    let bad = mismatch(tmp, w).unwrap_or("it cannot be read back")
    if bad != "" {
        files::discard(tmp)?
        return Err("the new certificate is not usable: " + bad + "; check " + w.key + (if w.ca == "" { "" } else { " and " + w.ca }))
    }
    files::install(tmp, w.path, a)?
    Ok(ApplyResult::Success)
}
