use value
use fs
use log
use common
use files
use x509

// ---------------------------------------------------------------------------
// A private key, made on the host by openssl.
//
// Everything that uses a key breaks when the key changes, so one that is
// there is never replaced unless allow_replace says so.
// ---------------------------------------------------------------------------

struct Want {
    path: string,
    // as x509::key_kind names it
    kind: string,
    // the arguments of openssl genpkey
    args: string,
    allow: bool,
}

fn want(params: Value) -> Result[Want, string] {
    if files::attrs(params, "0600")?.mode % 8 != 0 { return Err("'mode' opens the private key to every user; the last digit must be 0") }
    let t = common::param_str(params, "type", "rsa")
    let kind = "ed25519"
    let args = "-algorithm ED25519"
    if t == "rsa" {
        let n = common::param_int(params, "key_length", 3072)
        if n < 2048 || n > 16384 { return Err("invalid 'key_length' " + str(n) + " (expected 2048 to 16384)") }
        kind = "rsa " + str(n)
        args = "-algorithm RSA -pkeyopt rsa_keygen_bits:" + str(n)
    } else if t == "ecdsa" {
        let c = common::param_str(params, "curve", "p256")
        if c != "p256" && c != "p384" && c != "p521" { return Err("invalid 'curve' value '" + c + "' (expected :p256, :p384 or :p521)") }
        kind = "ecdsa " + c
        args = "-algorithm EC -pkeyopt ec_paramgen_curve:P-" + c.slice(1, 4) + " -pkeyopt ec_param_enc:named_curve"
    } else if t != "ed25519" {
        return Err("invalid 'type' value '" + t + "' (expected :rsa, :ecdsa or :ed25519)")
    }
    Ok(Want { path: common::param_path(params, "path")?, kind: kind, args: args, allow: common::param_bool(params, "allow_replace", false) })
}

// Whether the key at path is the one that is asked for. One that is not is
// an error unless it may be replaced.
fn key_ok(w: Want) -> Result[bool, string] {
    files::require_regular(w.path)?
    if !fs::is_file(w.path) { return Ok(false) }
    let why = match x509::key_kind(w.path) {
        Ok(have) => if have == w.kind { "" } else { w.path + " holds a key of the kind " + have + ", not " + w.kind },
        Err(e) => e,
    }
    if why == "" { return Ok(true) }
    if !w.allow { return Err(why + "; set allow_replace = true to replace it with a new key") }
    log::info(why)
    Ok(false)
}

fn check(params: Value) -> Result[CheckResult, string] {
    if !common::want_present(params)? {
        if fs::lexists(common::param_path(params, "path")?) { return Ok(CheckResult::NotConfigured) }
        return Ok(CheckResult::AlreadyConfigured)
    }
    let w = want(params)?
    let a = files::attrs(params, "0600")?
    // An earlier step may install openssl; apply says so if not.
    if !x509::installed() { return Ok(CheckResult::NotConfigured) }
    if key_ok(w)? && files::attrs_ok(w.path, a)? { return Ok(CheckResult::AlreadyConfigured) }
    Ok(CheckResult::NotConfigured)
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    if !common::want_present(params)? {
        files::remove(common::param_path(params, "path")?)?
        return Ok(ApplyResult::Success)
    }
    let w = want(params)?
    let a = files::attrs(params, "0600")?
    x509::need()?
    if key_ok(w)? {
        files::set_attrs(w.path, a)?
        return Ok(ApplyResult::Success)
    }
    log::info("making a new key (" + w.kind + ") at " + w.path)
    let tmp = files::create(w.path, "openssl genpkey", "openssl genpkey " + w.args, "")?
    files::install(tmp, w.path, a)?
    Ok(ApplyResult::Success)
}
