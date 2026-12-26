use value
use shell
use common

fn validate(params: Value) -> Result[unit, string] {
    common::operand("name", common::param_str(params, "name", ""))?
    let version = common::param_str(params, "version", "")
    if version != "" {
        common::exact_pin("version", version)?
        common::operand("version", version)?
    }
    Ok(())
}

// One [status, version, package] entry per installed architecture that name
// asks for; none when dpkg has never heard of the package. The version
// survives in the removed-but-config ("rc") state, so it is only meaningful
// next to the status.
fn states(name: string) -> Result[List[List[string]], string] {
    let archs = common::wanted_archs(name)?
    let out = shell::bash("dpkg-query -W -f='${{db:Status-Status}} ${{Version}} ${{binary:Package}} ${{Architecture}}\\n' " + common::q(common::base_name(name)) + " 2>/dev/null", Value::Null)?
    let found = []
    if !out.success { return Ok(found) }
    for l in out.stdout.split("\n") {
        let f = l.trim().split(" ")
        if f.len() == 4 && (archs.is_empty() || archs.contains(f[3])) { found.push([f[0], f[1], f[2]]) }
    }
    Ok(found)
}

// One [status, version, package] entry per package dpkg knows whose Provides
// field lists name. An entry of that field is "awk", "foo (= 1.0)" or
// "foo:arch"; without an architecture it has the one of its package.
fn providers(name: string) -> Result[List[List[string]], string] {
    let archs = common::wanted_archs(name)?
    let base = common::base_name(name)
    let out = common::output("dpkg-query -W", "dpkg-query -W -f='${{db:Status-Status}}\\t${{Version}}\\t${{binary:Package}}\\t${{Architecture}}\\t${{Provides}}\\n'")?
    let found = []
    for l in out.stdout.split("\n") {
        let f = l.split("\t")
        if f.len() != 5 { continue }
        for entry in f[4].split(",") {
            let provided = entry.trim().split(" ")[0]
            if common::base_name(provided) != base { continue }
            let arch = if provided == base { f[3] } else { provided.slice(base.len() + 1, provided.len()) }
            if archs.is_empty() || archs.contains(arch) {
                found.push([f[0], f[1], f[2]])
                break
            }
        }
    }
    Ok(found)
}

// Whether a package index offers a real package of this name. madison lists
// index entries only, never what dpkg alone knows. An apt that cannot read
// its sources offers nothing.
fn offered(name: string) -> Result[bool, string] {
    let want = common::apt_name(name)?
    let out = shell::bash("apt-cache madison " + common::q(name) + " 2>/dev/null", Value::Null)?
    for l in out.stdout.split("\n") {
        let f = l.split("|")
        if f.len() == 3 && f[0].trim() == want && f[2].trim().ends_with(" Packages") { return Ok(true) }
    }
    Ok(false)
}

// Unpacked and configured. A package waiting only on triggers is installed
// for every practical purpose.
fn is_installed(status: string) -> bool {
    status == "installed" || status == "triggers-pending" || status == "triggers-awaited"
}

// Anything dpkg has files for: absent means not-installed or config-files.
fn has_files(status: string) -> bool {
    status != "not-installed" && status != "config-files"
}

// The installed packages that ensure = :absent removes: those of this name,
// and with remove_providers those that provide it too.
fn removable(params: Value) -> Result[List[string], string] {
    let name = common::param_str(params, "name", "")
    let found = states(name)?
    if common::param_bool(params, "remove_providers", false) {
        for p in providers(name)? { found.push(p) }
    }
    let names = []
    for p in found {
        if has_files(p[0]) && !names.contains(p[2]) { names.push(p[2]) }
    }
    Ok(names)
}

fn converged(params: Value) -> Result[bool, string] {
    if !common::want_present(params)? { return Ok(removable(params)?.is_empty()) }
    let name = common::param_str(params, "name", "")
    let version = common::param_str(params, "version", "")
    if states(name)?.any(|s| is_installed(s[0]) && (version == "" || s[1] == version)) { return Ok(true) }
    // apt installs a real package of this name when an index offers one, and
    // only otherwise looks at what provides it. A version always names a
    // real package.
    if version != "" || !providers(name)?.any(|s| is_installed(s[0])) { return Ok(false) }
    Ok(!offered(name)?)
}

fn check(params: Value) -> Result[CheckResult, string] {
    validate(params)?
    if converged(params)? { Ok(CheckResult::AlreadyConfigured) } else { Ok(CheckResult::NotConfigured) }
}

fn quoted(names: List[string]) -> string { names.map(|n| common::q(n)).join(" ") }

// apt-get remove also removes every package that depends on these, without
// asking. Simulate first and refuse when anything else would go. "foo:amd64"
// and "foo" are one package to this guard.
fn guard_dependents(names: List[string]) -> Result[unit, string] {
    let what = names.join(", ")
    let bases = names.map(|n| common::base_name(n))
    let sim = common::output("simulating removal of " + what, common::apt_get("-s remove " + quoted(names)))?
    let others = []
    for l in sim.stdout.split("\n") {
        if !l.starts_with("Remv ") { continue }
        let pkg = l.slice(5, l.len()).split(" ")[0]
        if !bases.contains(common::base_name(pkg)) { others.push(pkg) }
    }
    if !others.is_empty() {
        return Err("removing " + what + " would also remove " + others.join(", ") + "; remove those first or set remove_dependents = true")
    }
    Ok(())
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    validate(params)?
    let name = common::param_str(params, "name", "")
    let version = common::param_str(params, "version", "")
    let present = common::want_present(params)?
    // Without remove_providers apt is asked for exactly this name.
    let names = if !present && common::param_bool(params, "remove_providers", false) { removable(params)? } else { [name] }
    // A hold makes apt refuse to change the package at all, pinned version
    // or removal alike. The hold is the caller's own explicit lock, so it is
    // reported rather than overridden.
    for n in names {
        if common::held(n)? {
            return Err(n + " is held (apt-mark hold), so apt will not change it; release the hold first with linux_apt.hold ensure = :absent")
        }
    }
    if present {
        let target = if version != "" { name + "=" + version } else { name }
        // A pin below the installed version is a downgrade, which apt-get
        // refuses under -y without --allow-downgrades.
        common::run("apt-get install " + target, common::apt_get("install --allow-downgrades " + common::q(target)))?
    } else if !names.is_empty() {
        if !common::param_bool(params, "remove_dependents", false) { guard_dependents(names)? }
        common::run("apt-get remove " + names.join(" "), common::apt_get("remove " + quoted(names)))?
    }
    Ok(ApplyResult::Success)
}
