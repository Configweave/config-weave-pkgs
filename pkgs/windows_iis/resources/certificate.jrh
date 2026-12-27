use value
use log
use fs
use http
use hash
use common

// ---------------------------------------------------------------------------
// A PFX imported into a LocalMachine certificate store.
//
// Identity is the thumbprint when one is given — the only identity that
// cannot match the wrong certificate — and the subject otherwise. By
// thumbprint, presence is enough. By subject, an expired certificate does not
// count: windows_iis.binding does not look at expired ones either, so the PFX
// is imported. With renew_before, a certificate that expires within that span
// is replaced early, but only when the PFX holds one that expires later:
// until the new file is delivered the old certificate keeps working.
//
// The PFX is not compared on every run: it may be gone after the import, or
// be older than a certificate that was renewed another way. An import never
// removes the old certificate, since a binding can still point at it.
//
// Removal by subject alone refuses when more than one certificate matches:
// a subject is not unique, and the others may be CA-issued certificates
// another site is serving.
// ---------------------------------------------------------------------------

fn store_path(params: Value) -> Result[string, string] {
    let s = common::param_str(params, "store", "my")
    if s == "my" { return Ok("Cert:\\LocalMachine\\My") }
    if s == "web_hosting" { return Ok("Cert:\\LocalMachine\\WebHosting") }
    Err("invalid 'store' value '" + s + "' (expected :my or :web_hosting)")
}

fn norm_thumb(t: string) -> string { t.replace(" ", "").replace(":", "").to_upper() }

// The Where-Object test that picks this resource's certificate out of the
// store.
fn matcher(params: Value) -> Result[string, string] {
    let thumb = common::param_str(params, "thumbprint", "")
    if thumb != "" {
        return Ok("$_.Thumbprint -eq " + common::ps_q(norm_thumb(thumb)))
    }
    let subject = common::param_str(params, "subject", "")
    if subject == "" {
        return Err("give either 'thumbprint' or 'subject' so the certificate can be identified")
    }
    Ok("$_.Subject -eq " + common::ps_q(subject))
}

fn count(params: Value) -> Result[int, string] {
    let out = common::ps_out("@(Get-ChildItem -LiteralPath " + common::ps_q(store_path(params)?) +
        " | Where-Object {{ " + matcher(params)? + " }}).Count")?
    if let Some(n) = out.parse_int() { return Ok(n) }
    Err("could not read the certificate store: " + out)
}

// :absent identified by subject only removes a certificate it can name
// unambiguously.
fn removable(params: Value) -> Result[int, string] {
    let n = count(params)?
    if n > 1 && common::param_str(params, "thumbprint", "") == "" {
        return Err(common::itoa(n) + " certificates have subject '" + common::param_str(params, "subject", "") +
            "'; give 'thumbprint' to say which one to remove")
    }
    Ok(n)
}

fn renew_secs(params: Value) -> int { common::param_int(params, "renew_before", 0) / 1000000000 }

fn validate(params: Value) -> Result[unit, string] {
    if renew_secs(params) > 0 && common::param_str(params, "thumbprint", "") != "" {
        return Err("'renew_before' needs 'subject' alone: a 'thumbprint' names one certificate, which cannot be renewed")
    }
    Ok(())
}

// What the store holds for this resource: "none", "expired", "fresh", or
// "due <ticks>" for a certificate still valid but inside renew_before, with
// its expiry in UTC ticks. The certificate that expires last decides. One
// named by thumbprint is "fresh" whatever its dates.
fn held(params: Value) -> Result[string, string] {
    let by_thumb = common::param_str(params, "thumbprint", "") != ""
    common::ps_out("$now = Get-Date; $c = @(Get-ChildItem -LiteralPath " + common::ps_q(store_path(params)?) +
        " | Where-Object {{ " + matcher(params)? + " }} | Sort-Object NotAfter -Descending); " +
        "if ($c.Count -eq 0) {{ 'none' }} " +
        (if by_thumb { "else {{ 'fresh' }}" } else {
            "elseif ($c[0].NotAfter -le $now) {{ 'expired' }} " +
            "elseif ($c[0].NotAfter -gt $now.AddSeconds(" + common::itoa(renew_secs(params)) + ")) {{ 'fresh' }} " +
            "else {{ 'due ' + $c[0].NotAfter.ToUniversalTime().Ticks }}"
        }))
}

fn no_source(state: string) -> string {
    let what = if state == "expired" { "every matching certificate in the store has expired" } else { "no matching certificate in the store" }
    what + " and no 'pfx_path' was given to import one"
}

fn is_remote(source: string) -> bool { source.starts_with("http://") || source.starts_with("https://") }

// The local path of the PFX, its sha256 checked. A URL is fetched host-side
// so the guest needs no network stack of its own, the same way
// windows_installers.msi_package handles a remote MSI. The download is a
// temporary copy of a private key: the caller passes the path to discard().
fn fetch(params: Value) -> Result[string, string] {
    let source = common::param_str(params, "pfx_path", "")
    let want_sha = common::param_str(params, "sha256", "").to_lower()
    if !is_remote(source) {
        if want_sha != "" {
            let got = hash::sha256_file(source)?.to_lower()
            if got != want_sha { return Err("sha256 of " + source + " is " + got + ", expected " + want_sha) }
        }
        return Ok(source)
    }
    let local = fs::temp_file()?
    log::info("downloading " + source)
    let o = #{ "retries": Value::Int(3) }
    if want_sha != "" { o.insert("sha256", Value::String(want_sha)) }
    if let Err(e) = http::download(source, local, Value::Map(o)) {
        fs::delete(local).unwrap_or(())
        return Err(e)
    }
    Ok(local)
}

fn discard(params: Value, local: string) {
    if is_remote(common::param_str(params, "pfx_path", "")) { fs::delete(local).unwrap_or(()) }
}

// The password travels in the environment, never in the script text.
fn password_arg(params: Value) -> string {
    if common::param_str(params, "password", "") == "" { return "" }
    " -Password (ConvertTo-SecureString $env:CW_SECRET -AsPlainText -Force)"
}

// Whether the PFX holds a matching certificate that expires after `ticks`.
// Get-PfxData reads the file without importing anything.
fn newer(params: Value, local: string, ticks: string) -> Result[bool, string] {
    let out = common::ps_out_env("@((Get-PfxData -FilePath " + common::ps_q(local) + password_arg(params) +
        ").EndEntityCertificates | Where-Object {{ " + matcher(params)? +
        " -and $_.NotAfter.ToUniversalTime().Ticks -gt " + ticks + " }}).Count",
        common::secret_env(common::param_str(params, "password", "")))?
    Ok(out != "0")
}

fn warn_due(params: Value, why: string) {
    log::warn("the certificate with subject '" + common::param_str(params, "subject", "") +
        "' expires within renew_before, and " + why)
}

fn check(params: Value) -> Result[CheckResult, string] {
    if !common::want_present(params)? {
        if removable(params)? > 0 { return Ok(CheckResult::NotConfigured) }
        return Ok(CheckResult::AlreadyConfigured)
    }
    validate(params)?
    let state = held(params)?
    if state == "fresh" { return Ok(CheckResult::AlreadyConfigured) }
    let due = state.starts_with("due ")
    if common::param_str(params, "pfx_path", "") == "" {
        if !due { return Err(no_source(state)) }
        warn_due(params, "no 'pfx_path' was given to replace it")
        return Ok(CheckResult::AlreadyConfigured)
    }
    if !due { return Ok(CheckResult::NotConfigured) }
    let local = fetch(params)?
    let found = newer(params, local, state.slice(4, state.len()))
    discard(params, local)
    if found? { return Ok(CheckResult::NotConfigured) }
    warn_due(params, "the PFX holds no newer one")
    Ok(CheckResult::AlreadyConfigured)
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let store = store_path(params)?
    if !common::want_present(params)? {
        if removable(params)? == 0 { return Ok(ApplyResult::Success) }
        // -DeleteKey, not -Force: in the Cert: drive Remove-Item honours only
        // DeleteKey/Path/WhatIf/Confirm and IGNORES everything else, so -Force
        // did nothing and the private key was left behind in MachineKeys.
        // It has to be passed with an explicit -Path: -DeleteKey is a dynamic
        // parameter of the certificate provider, and piping gives PowerShell no
        // path to resolve it against.
        log::info("removing certificate from " + store)
        common::ps_run("Get-ChildItem -LiteralPath " + common::ps_q(store) + " | Where-Object {{ " + matcher(params)? +
            " }} | ForEach-Object {{ Remove-Item -LiteralPath $_.PSPath -DeleteKey }}")?
        return Ok(ApplyResult::Success)
    }
    validate(params)?
    let state = held(params)?
    if state == "fresh" { return Ok(ApplyResult::Success) }
    let source = common::param_str(params, "pfx_path", "")
    let due = state.starts_with("due ")
    if source == "" {
        if due { return Ok(ApplyResult::Success) }
        return Err(no_source(state))
    }
    let local = fetch(params)?
    let result = import(params, store, local, if due { state.slice(4, state.len()) } else { "" })
    discard(params, local)
    result?
    // Import-PfxCertificate succeeds on any valid PFX, whatever it holds, so
    // the store is asked again: the step is only done if the certificate it
    // names arrived.
    let after = held(params)?
    if after == "none" {
        return Err("imported " + source + " but the store still holds no certificate matching " + matcher(params)?)
    }
    if after == "expired" {
        return Err("imported " + source + " but every certificate in the store matching " + matcher(params)? + " has expired")
    }
    Ok(ApplyResult::Success)
}

// `ticks` is the expiry of the certificate that is due, or "" when the store
// holds no valid one. A PFX without a newer certificate is not imported then.
fn import(params: Value, store: string, local: string, ticks: string) -> Result[unit, string] {
    if ticks != "" && !newer(params, local, ticks)? { return Ok(()) }
    let exportable = if common::param_bool(params, "exportable", false) { " -Exportable" } else { "" }
    log::info("importing certificate into " + store)
    common::ps_run_env("Import-PfxCertificate -FilePath " + common::ps_q(local) + " -CertStoreLocation " +
        common::ps_q(store) + password_arg(params) + exportable + " | Out-Null",
        common::secret_env(common::param_str(params, "password", "")))
}
