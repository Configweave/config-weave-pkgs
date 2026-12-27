use value
use fs
use log
use common
use files
use x509

// ---------------------------------------------------------------------------
// A certificate signing request.
//
// check makes the request again from the parameters and the key, and
// compares everything but the signature with the file. So a new key and a
// changed name are both drift.
// ---------------------------------------------------------------------------

// A value in an openssl config file, where $ starts a variable, # a comment
// and quotes and backslashes are syntax.
fn conf_value(key: string, v: string) -> Result[string, string] {
    if v.chars().any(|c| int(c) < 32 || int(c) == 127) { return Err("'" + key + "' must not contain line breaks or control characters") }
    if v.trim() != v { return Err("'" + key + "' must not start or end with whitespace") }
    Ok(v.replace("\\", "\\\\").replace("$", "\\$").replace("#", "\\#").replace("\"", "\\\"").replace("'", "\\'").replace("`", "\\`"))
}

fn subject(params: Value) -> Result[List[string], string] {
    let out: List[string] = []
    for f in [["country", "C"], ["state", "ST"], ["locality", "L"], ["organization", "O"], ["organizational_unit", "OU"], ["common_name", "CN"]] {
        let v = common::param_str(params, f[0], "")
        if v != "" { out.push(f[1] + " = " + conf_value(f[0], v)?) }
    }
    if out.is_empty() { return Err("missing 'common_name' parameter (or another part of the subject)") }
    let c = common::param_str(params, "country", "")
    if c != "" && (c.len() != 2 || !c.chars().all(|x| x >= 'A' && x <= 'Z')) { return Err("invalid 'country' '" + c + "' (expected two capital letters)") }
    Ok(out)
}

fn names(params: Value) -> Result[List[string], string] {
    let out: List[string] = []
    for d in common::param_list(params, "dns_names")? {
        if d == "" || !d.chars().all(|c| (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '-' || c == '.' || c == '_' || c == '*') {
            return Err("invalid item '" + d + "' in 'dns_names'")
        }
        out.push("DNS." + str(out.len()) + " = " + d)
    }
    for ip in common::param_list(params, "ip_addresses")? {
        if ip == "" || !ip.chars().all(|c| (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F') || (c >= '0' && c <= '9') || c == '.' || c == ':') {
            return Err("invalid item '" + ip + "' in 'ip_addresses'")
        }
        out.push("IP." + str(out.len()) + " = " + ip)
    }
    Ok(out)
}

fn is_oid(v: string) -> bool { v.contains(".") && v.chars().all(|c| (c >= '0' && c <= '9') || c == '.') }

// The key usage lines of the extension section.
fn usages(params: Value, ca: bool) -> Result[List[string], string] {
    let out: List[string] = []
    let usage = common::param_list(params, "key_usage")?
    let known = ["digitalSignature", "nonRepudiation", "keyEncipherment", "dataEncipherment", "keyAgreement", "keyCertSign", "cRLSign", "encipherOnly", "decipherOnly"]
    for u in usage { if !known.contains(u) { return Err("invalid item '" + u + "' in 'key_usage' (expected " + known.join(", ") + ")") } }
    if ca && usage.is_empty() { usage = ["keyCertSign", "cRLSign"] }
    if ca && !usage.contains("keyCertSign") { return Err("'key_usage' of a CA needs keyCertSign") }
    if !usage.is_empty() { out.push("keyUsage = critical," + usage.join(",")) }

    let extended = common::param_list(params, "extended_key_usage")?
    let known_ext = ["serverAuth", "clientAuth", "codeSigning", "emailProtection", "timeStamping", "OCSPSigning"]
    for u in extended {
        if !known_ext.contains(u) && !is_oid(u) { return Err("invalid item '" + u + "' in 'extended_key_usage' (expected " + known_ext.join(", ") + " or a dotted OID)") }
    }
    if !extended.is_empty() { out.push("extendedKeyUsage = " + extended.join(",")) }
    Ok(out)
}

// The whole openssl config, given on stdin. The host's own openssl.cnf is
// not read.
fn config(params: Value) -> Result[string, string] {
    let ca = common::param_bool(params, "ca", false)
    let ext = usages(params, ca)?
    if ca { ext.push("basicConstraints = critical,CA:TRUE") }
    let alt = names(params)?
    if !alt.is_empty() { ext.push("subjectAltName = @names") }
    let lines = ["[req]", "prompt = no", "utf8 = yes", "string_mask = utf8only", "distinguished_name = subject"]
    if !ext.is_empty() { lines.push("req_extensions = extensions") }
    lines.push("[subject]")
    for l in subject(params)? { lines.push(l) }
    lines.push("[extensions]")
    for l in ext { lines.push(l) }
    lines.push("[names]")
    for l in alt { lines.push(l) }
    Ok(lines.join("\n") + "\n")
}

struct Want {
    path: string,
    key: string,
    config: string,
}

fn want(params: Value) -> Result[Want, string] {
    let w = Want {
        path: common::param_path(params, "path")?,
        key: common::param_path(params, "private_key")?,
        config: config(params)?,
    }
    files::require_regular(w.path)?
    files::require_kind(w.path, "req", "a certificate request")?
    Ok(w)
}

fn req_args(w: Want) -> string { "req -new -passin pass: -key " + common::q(w.key) + " -config /proc/self/fd/0" }

fn request_ok(w: Want) -> Result[bool, string] {
    let out = x509::openssl(req_args(w), w.config)?
    if !out.success { return Err(common::cmd_err("openssl req", out)) }
    let new = x509::request_info(out.stdout)?
    if !fs::is_file(w.path) { return Ok(false) }
    if let Ok(pem) = x509::read_request(w.path) { return Ok(x509::request_info(pem)? == new) }
    Ok(false)
}

fn check(params: Value) -> Result[CheckResult, string] {
    if !common::want_present(params)? {
        if fs::lexists(common::param_path(params, "path")?) { return Ok(CheckResult::NotConfigured) }
        return Ok(CheckResult::AlreadyConfigured)
    }
    let w = want(params)?
    let a = files::attrs(params, "0644")?
    // Earlier steps may install openssl and make the key; apply says so if
    // not.
    if !x509::installed() || !fs::is_file(w.key) { return Ok(CheckResult::NotConfigured) }
    if request_ok(w)? && files::attrs_ok(w.path, a)? { return Ok(CheckResult::AlreadyConfigured) }
    Ok(CheckResult::NotConfigured)
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    if !common::want_present(params)? {
        files::remove(common::param_path(params, "path")?)?
        return Ok(ApplyResult::Success)
    }
    let w = want(params)?
    let a = files::attrs(params, "0644")?
    x509::need()?
    if !fs::is_file(w.key) { return Err("the private key " + w.key + " does not exist; make it with an earlier private_key step") }
    if request_ok(w)? {
        files::set_attrs(w.path, a)?
        return Ok(ApplyResult::Success)
    }
    log::info("writing a new certificate request to " + w.path)
    let tmp = files::create(w.path, "openssl req", "openssl " + req_args(w), w.config)?
    files::install(tmp, w.path, a)?
    Ok(ApplyResult::Success)
}
