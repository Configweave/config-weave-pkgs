// Choosing between the two generations of the repository and module
// cmdlets: PowerShellGet v2 and PSResourceGet v3.
use value
use common

// Probing the cmdlet rather than listing the module: PSResourceGet ships
// inside PowerShell 7 and stays usable even when PSModulePath has been
// overridden so that Get-Module -ListAvailable no longer finds it. Getting
// this wrong falls back to the v2 cmdlets, which under pwsh on Windows go
// through the Windows PowerShell compatibility layer and can block.
fn provider(params: Value) -> Result[string, string] {
    let requested = common::param_str(params, "provider", "auto")
    if requested == "psresourceget" { return Ok("psresourceget") }
    if requested == "powershellget" { return Ok("powershellget") }
    if requested != "auto" { return Err("invalid 'provider' value '" + requested + "'") }
    let edition = common::param_str(params, "edition", "auto")
    let probe = "if (Get-Command Get-PSResourceRepository -ErrorAction SilentlyContinue) {{ Write-Output 'psresourceget' }} else {{ Write-Output 'powershellget' }}"
    // The edition not being installed yet (run 1 checks every step before
    // the install step has applied) falls back to its usual generation.
    if let Some(detected) = common::query(edition, probe)? {
        if detected != "" { return Ok(detected) }
    }
    if common::resolved_edition(edition) == "windows_powershell" { return Ok("powershellget") }
    Ok("psresourceget")
}

fn import_line(kind: string) -> string {
    if kind == "psresourceget" { return "Import-Module Microsoft.PowerShell.PSResourceGet\n" }
    ""
}

// The `version` param, with "*" (any version) as the empty string.
fn wanted(params: Value) -> string {
    let v = common::param_str(params, "version", "").trim()
    if v == "*" { "" } else { v }
}

// Whether a version is a NuGet range ("[1.0.0, 3.0.0)") or a wildcard
// ("2.*"), the two forms PSResourceGet resolves to the newest match. A bare
// version, also a short one such as 2.1, is exact.
fn is_range(version: string) -> bool {
    version.starts_with("[") || version.starts_with("(") || version.contains("*")
}

// Install-Module and Install-Script take one exact -RequiredVersion.
fn require_exact(version: string) -> Result[unit, string] {
    if !is_range(version) { return Ok(()) }
    Err("PowerShellGet v2 cannot install the version range '" + version + "': install PSResourceGet, or set 'version' to an exact version")
}

// Whether a prerelease counts: with `prerelease` set, or in a range that names
// one. check matches with this and apply passes -Prerelease for it, because
// the cmdlet itself looks only at the switch, not at the range.
fn with_prerelease(version: string, prerelease: bool) -> bool {
    prerelease || (is_range(version) && version.contains("-"))
}

// Whether one of the installed `versions` satisfies `version`, the way
// Install-PSResource -Version reads it.
fn satisfied(versions: List[string], version: string, prerelease: bool) -> Result[bool, string] {
    if version == "" { return Ok(!versions.is_empty()) }
    if !is_range(version) { return Ok(versions.any(|v| version_eq(v, version))) }
    let r = parse_range(version)?
    let pre = with_prerelease(version, prerelease)
    Ok(versions.any(|v| (pre || !v.contains("-")) && in_range(v, r)))
}

// An empty bound is open.
struct Range {
    min: string,
    min_inclusive: bool,
    max: string,
    max_inclusive: bool,
}

fn in_range(v: string, r: Range) -> bool {
    // NuGet compares prerelease labels case-insensitively.
    let have = v.to_lower()
    if r.min != "" {
        let c = common::version_cmp(have, r.min)
        if c < 0 || (c == 0 && !r.min_inclusive) { return false }
    }
    if r.max != "" {
        let c = common::version_cmp(have, r.max)
        if c > 0 || (c == 0 && !r.max_inclusive) { return false }
    }
    true
}

fn parse_range(version: string) -> Result[Range, string] {
    let bad = "'version' is not a valid version range: '" + version + "' (use a NuGet range such as [1.0.0, 3.0.0), (1.0, ) or [1.2.3], or a wildcard such as 2.* or 2.1.*)"
    let s = version.to_lower()
    if s.contains("*") {
        // PSResourceGet reads 2.1.* as [2.1.0, 2.1.999999].
        if !s.ends_with(".*") { return Err(bad) }
        let head = s.slice(0, s.len() - 2)
        if !is_version(head) || head.contains("-") || head.split(".").len() > 3 { return Err(bad) }
        return Ok(Range { min: head + ".0", min_inclusive: true, max: head + ".999999", max_inclusive: true })
    }
    let min_inclusive = s.starts_with("[")
    let max_inclusive = s.ends_with("]")
    if s.len() < 3 || !(max_inclusive || s.ends_with(")")) { return Err(bad) }
    let parts = s.slice(1, s.len() - 1).split(",").map(|p| p.trim())
    if parts.len() > 2 || parts.all(|p| p == "") { return Err(bad) }
    if !parts.all(|p| p == "" || is_version(p)) { return Err(bad) }
    // One version is exact, and only with both brackets square.
    if parts.len() == 1 && !(min_inclusive && max_inclusive) { return Err(bad) }
    let min = parts[0]
    let max = parts[parts.len() - 1]
    // A range that no version can be in, such as [3.0, 1.0] or (1.0, 1.0].
    if min != "" && max != "" {
        let c = common::version_cmp(min, max)
        if c > 0 || (c == 0 && !(min_inclusive && max_inclusive)) { return Err(bad) }
    }
    Ok(Range { min: min, min_inclusive: min_inclusive, max: max, max_inclusive: max_inclusive })
}

// One to four numeric parts and an optional prerelease label.
fn is_version(v: string) -> bool {
    let core = v
    if let Some(i) = v.find("-") {
        if i + 1 == v.len() { return false }
        core = v.slice(0, i)
    }
    let parts = core.split(".")
    parts.len() <= 4 && parts.all(|p| p != "" && p.chars().all(|c| "0123456789".contains(str(c))))
}

// PowerShellGet v2 needs the NuGet package provider, and bootstraps it with a
// prompt that a non-interactive run cannot answer. -Force used to answer it,
// but -Force also answers the untrusted-repository prompt, so the provider is
// bootstrapped on its own and -Force is kept for trust_repository.
fn v2_bootstrap() -> string {
    "if (-not (Get-PackageProvider -ListAvailable -Name NuGet -ErrorAction SilentlyContinue | Where-Object {{ $_.Version -ge [version]'2.8.5.201' }})) {{ Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force | Out-Null }}\n"
}

// Versions compared the way NuGet does: 1.0.0 and 1.0.0.0 are equal (the
// providers report the four-part System.Version), and prerelease labels
// compare case-insensitively.
fn version_eq(a: string, b: string) -> bool { norm_version(a) == norm_version(b) }

fn norm_version(v: string) -> string {
    let s = v.trim().to_lower()
    let label = ""
    if let Some(i) = s.find("-") {
        label = s.slice(i, s.len())
        s = s.slice(0, i)
    }
    let parts = s.split(".")
    while parts.len() < 4 { parts.push("0") }
    let out: List[string] = []
    for p in parts {
        if let Some(n) = p.parse_int() { out.push(str(n)) } else { out.push(p) }
    }
    out.join(".") + label
}
