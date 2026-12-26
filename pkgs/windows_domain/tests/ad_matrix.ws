// Scenario driver for windows_domain: drives the declared `ad-lab` VMs
// through a full AD topology across real reboots and asserts each stage.
// Run by `config-weave test` via the `testlab` host API. The VMs are
// defined in tests/ad-lab/vmlab.wcl; here we just bring each up by name and
// configure it.
//
//   dc01     forest root for corp.example.com, serves DNS   (domain_controller, :auto creates the forest)
//   member01 joins corp.example.com renamed and into an OU,  (domain_member: new_name, ou_path,
//            has its account moved back and reconciled,       the OU move, ensure = :absent;
//            also as a local administrator,
//            leaves the domain, then changes workgroup        workgroup_member)
//   dc02     additional DC in site Branch with its own       (domain_controller: site_name, paths,
//            database, log and SYSVOL folders, then demoted   force_removal)
//   dc-alt   a second, independent forest alt.test, then     (domain_controller: forest options,
//            demoted as the last DC of its domain             last_dc_in_domain)
//
// Credentials: the windows-server-2025 template's built-in Administrator is
// `vmlab123!`; after dc01 promotes, that account becomes CORP\Administrator.
//
// Symbol params (ensure = :absent, mode = :new_forest) are passed as plain
// strings: testlab renders a top-level string as a symbol when the param is
// declared `type = "symbol"`.

use testlab
use value

// Small Value builders so the resource property maps stay readable.
fn s(v: string) -> Value { Value::String(v) }
fn b(v: bool) -> Value { Value::Bool(v) }

// Readers over the windows_domain.membership gatherer's value.
fn gv_str(m: Value, key: string) -> string {
    if let Some(v) = m.get(key) { if let Some(x) = v.as_string() { return x } }
    ""
}
fn gv_bool(m: Value, key: string) -> bool {
    if let Some(v) = m.get(key) { if let Some(x) = v.as_bool() { return x } }
    false
}
fn gv_count(m: Value, key: string) -> int {
    if let Some(v) = m.get(key) { if let Some(l) = v.as_list() { return l.len() } }
    0
}

// The membership facts for a machine, via the package's own gatherer —
// the scenario asserts through the same lens playbooks will use.
fn membership(m: Machine) -> Result[Value, string] {
    m.gather("windows_domain.membership", Value::Null)
}

// ---------------------------------------------------------------- helpers

// Apply a reboot-requiring resource, check that it reports the reboot as
// still pending, reboot, and apply again — proving it converges across the
// reboot it asked for. A change can take more than one reboot (a servicing
// reboot Windows wants first, a rename finished after a join), so up to
// three are allowed, each one asked for by the resource.
fn promote(m: Machine, key: string, props: Value) -> Result[bool, string] {
    let r = m.apply_resource(key, props)?
    if r.status != "reboot_required" {
        return Err(key + ": expected reboot_required, got " + r.status + " (" + r.message + ")")
    }
    let p = m.check_resource(key, props)?
    if p.status != "reboot_required" {
        return Err(key + ": before the reboot, check should report reboot_required, got " + p.status + " (" + p.message + ")")
    }
    for i in 0..3 {
        m.reboot()?
        let r2 = m.apply_resource(key, props)?
        if r2.status == "already_configured" { return Ok(true) }
        if r2.status != "reboot_required" {
            return Err(key + ": after reboot {i}, got " + r2.status + " (" + r2.message + ")")
        }
    }
    Err(key + ": still asking for a reboot after three")
}

// Install the AD-DS role and fail loudly if it does not converge.
fn install_role(m: Machine) -> Result[bool, string] {
    let r = m.apply_resource("windows_features.windows_server_feature", Value::Map(#{
        "name": s("AD-Domain-Services"),
        "include_management_tools": b(true)
    }))?
    if !r.ok {
        return Err("AD-DS role install failed: " + r.status + " (" + r.message + ")")
    }
    // The feature can ask for a restart, and promotion refuses to start
    // until it has had one.
    if r.status == "reboot_required" {
        m.reboot()?
        let _ready = settle(m)?
    }
    Ok(true)
}

// Poll an AD query in-guest until `cond` (a PowerShell boolean over $v) holds
// or ~5 minutes elapse, returning the final value. AD Web Services takes a
// while to start after a promotion reboot, so a one-shot Get-ADDomain right
// after `reboot()` races it — this waits it out.
fn ad_wait(m: Machine, value_expr: string, cond: string) -> Result[string, string] {
    let ps = "$ErrorActionPreference='SilentlyContinue'; $v=$null; " +
        "for($i=0; $i -lt 60; $i++){{ try{{ $v=" + value_expr + "; if(" + cond + "){{ break }} }}catch{}; Start-Sleep -Seconds 5 }}; " +
        "\"$v\""
    let r = m.powershell(ps)?
    Ok(r.stdout.trim())
}

fn ps(m: Machine, script: string) -> Result[string, string] {
    let r = m.powershell("$ErrorActionPreference='Stop'; " + script)?
    if r.exit_code != 0 { return Err(m.name() + ": powershell failed: " + r.stderr.trim()) }
    Ok(r.stdout.trim())
}

// Wait until `m` can resolve `name` via its DNS (the DC), so a join/promote
// doesn't race the DC's DNS coming up.
fn wait_resolve(m: Machine, name: string) -> Result[bool, string] {
    let ps = "$ok=$false; for($i=0; $i -lt 60; $i++){{ if(Resolve-DnsName -Name '" + name +
        "' -ErrorAction SilentlyContinue){{ $ok=$true; break }}; Start-Sleep -Seconds 5 }}; " +
        "if($ok){{'ok'}}else{{'no'}}"
    let r = m.powershell(ps)?
    if r.stdout.trim() != "ok" {
        return Err(m.name() + " cannot resolve " + name + " (DC DNS not reachable)")
    }
    Ok(true)
}

// A freshly booted guest's vmlab agent can drop the channel on its first
// execs while it settles (vmlab updates and restarts it), so the first
// contact is retried until a trivial command answers.
fn settle(m: Machine) -> Result[bool, string] {
    for i in 0..30 {
        if let Ok(r) = m.powershell("'ok'") {
            if r.stdout.trim() == "ok" { return Ok(true) }
        }
        if let Err(_) = m.wait_ready(60) { }
    }
    Err(m.name() + ": the guest agent never answered a command")
}

// Check or apply ("check" | "apply") a resource as `user`, a local
// administrator of `m`, and return "status|message". testlab itself always
// runs as SYSTEM, so check_resource stages the playbook, and a scheduled task
// of the user, with its full token, runs that copy again.
fn as_local_admin(m: Machine, user: string, pw: string, mode: string, key: string, props: Value) -> Result[string, string] {
    let _staged = m.check_resource(key, props)?
    ps(m, "$p = @(Get-ChildItem 'C:\\weave\\s\\*\\playbook\\playbook.wcl' | Sort-Object {{ $_.Directory.Parent.CreationTimeUtc }})[-1].DirectoryName; " +
        "Remove-Item 'C:\\weave\\local.*' -ErrorAction SilentlyContinue; " +
        "$a = New-ScheduledTaskAction -Execute cmd.exe -Argument ('/c whoami >C:\\weave\\local.who & C:\\weave\\config-weave.exe " + mode + " ' + $p + ' test --json --continue-on-error >C:\\weave\\local.json 2>C:\\weave\\local.err'); " +
        "$null = Register-ScheduledTask -Force -TaskName cw-local -Action $a -User ($env:COMPUTERNAME + '\\" + user + "') -Password '" + pw + "' -RunLevel Highest; " +
        "Start-ScheduledTask -TaskName cw-local; " +
        // 267009: still running, 267011: not started yet.
        "$i = 0; while ((Get-ScheduledTaskInfo -TaskName cw-local).LastTaskResult -in 267009, 267011) {{ if (++$i -gt 300) {{ throw 'the run as a local administrator did not end' }}; Start-Sleep 2 }}; " +
        "$who = (Get-Content C:\\weave\\local.who -Raw).Trim(); " +
        "if ($who -ine ($env:COMPUTERNAME + '\\" + user + "')) {{ throw ('ran as ' + $who) }}; " +
        "$j = Get-Content C:\\weave\\local.json -Raw; if (-not $j) {{ throw ('no report: ' + (Get-Content C:\\weave\\local.err -Raw)) }}; " +
        "$s = @(($j | ConvertFrom-Json).steps)[0]; $s.status + '|' + $s.message")
}

fn expect_local(m: Machine, mode: string, props: Value, want: string) -> Result[string, string] {
    let got = as_local_admin(m, "weaveadm", "Local-Adm-7731!", mode, "windows_domain.domain_member", props)?
    if !got.starts_with(want + "|") { return Err("domain_member " + mode + " as a local administrator: expected " + want + ", got " + got) }
    Ok(got)
}

fn run(lab: Lab) -> Result[bool, string] {
    // --- dc01: new forest, serving DNS for the corp segment --------------
    // mode defaults to :auto: no credential, no DC answers and the name does
    // not resolve, so the forest is created.
    lab.log("bringing up dc01 (forest root, DNS server)")
    let dc1 = lab.machine("dc01")?
    settle(dc1)?
    install_role(dc1)?
    promote(dc1, "windows_domain.domain_controller",
        Value::Map(#{
            "domain_name": s("corp.example.com"),
            "safe_mode_password": s("P@ssw0rd-DSRM!"),
            "install_dns": b(true)
        }))?
    let d1 = ad_wait(dc1, "(Get-ADDomain).DNSRoot", "$v -eq 'corp.example.com'")?
    if d1 != "corp.example.com" {
        return Err("dc01 is not a DC for corp.example.com: '" + d1 + "'")
    }
    // The forest root holds every FSMO role — assert through the gatherer.
    let m1 = membership(dc1)?
    if !gv_bool(m1, "is_dc") || gv_str(m1, "domain") != "corp.example.com" || gv_str(m1, "netbios_name") != "CORP" {
        return Err("membership gatherer disagrees on dc01: domain '" + gv_str(m1, "domain") + "', netbios '" + gv_str(m1, "netbios_name") + "'")
    }
    let fsmo = gv_count(m1, "fsmo_roles")
    if !gv_bool(m1, "fsmo_known") || fsmo != 5 {
        return Err("dc01 should hold all 5 FSMO roles, gatherer reports {fsmo} (" + gv_str(m1, "fsmo_error") + ")")
    }
    // An OU for member01 and a second site for dc02.
    ps(dc1, "New-ADOrganizationalUnit -Name Servers -Path 'DC=corp,DC=example,DC=com'; New-ADReplicationSite -Name Branch")?
    lab.log("dc01 is up as a DC for corp.example.com (FSMO x5), with OU=Servers and site Branch")

    // --- member01: join renamed, into an OU ------------------------------
    lab.log("bringing up member01 (member server)")
    let mem = lab.machine("member01")?
    settle(mem)?
    wait_resolve(mem, "corp.example.com")?
    let join = Value::Map(#{
        "domain_name": s("corp.example.com"),
        "credential_user": s("CORP\\Administrator"),
        "credential_password": s("vmlab123!"),
        "new_name": s("MEMBER01X"),
        "ou_path": s("OU=Servers,DC=corp,DC=example,DC=com")
    })
    promote(mem, "windows_domain.domain_member", join)?
    let pm = membership(mem)?
    if !gv_bool(pm, "part_of_domain") || gv_str(pm, "role") != "member_server" || gv_str(pm, "computer_name") != "MEMBER01X" {
        return Err("member01 did not join as MEMBER01X (role '" + gv_str(pm, "role") + "', name '" + gv_str(pm, "computer_name") + "')")
    }
    let where = ad_wait(dc1, "(Get-ADComputer MEMBER01X).DistinguishedName", "$v -like 'CN=MEMBER01X,OU=Servers,*'")?
    if !where.starts_with("CN=MEMBER01X,OU=Servers,") { return Err("MEMBER01X is at '" + where + "', not in OU=Servers") }
    // The NetBIOS name of the domain names the same membership.
    let nb = mem.check_resource("windows_domain.domain_member", Value::Map(#{
        "domain_name": s("CORP"),
        "credential_user": s("CORP\\Administrator"),
        "credential_password": s("vmlab123!")
    }))?
    if nb.status != "already_configured" { return Err("domain_member by NetBIOS name: expected already_configured, got " + nb.status + " (" + nb.message + ")") }
    // The account moved out of its OU is moved back, without a reboot.
    ps(dc1, "Get-ADComputer MEMBER01X | Move-ADObject -TargetPath 'CN=Computers,DC=corp,DC=example,DC=com'")?
    let c = mem.check_resource("windows_domain.domain_member", join)?
    if c.status != "not_configured" { return Err("ou drift: expected not_configured, got " + c.status + " (" + c.message + ")") }
    let a = mem.apply_resource("windows_domain.domain_member", join)?
    if a.status != "configured" { return Err("ou drift: expected configured, got " + a.status + " (" + a.message + ")") }
    let a2 = mem.apply_resource("windows_domain.domain_member", join)?
    if a2.status != "already_configured" { return Err("ou drift: expected already_configured, got " + a2.status + " (" + a2.message + ")") }
    lab.log("member01 joined as MEMBER01X in OU=Servers, and its moved account was put back")

    // A local administrator has no access to the directory of its own, so
    // ou_path is read, and drift repaired, with the credential.
    ps(mem, "$null = New-LocalUser weaveadm -Password (ConvertTo-SecureString 'Local-Adm-7731!' -AsPlainText -Force); " +
        "Add-LocalGroupMember -SID S-1-5-32-544 -Member weaveadm")?
    expect_local(mem, "check", join, "already_configured")?
    ps(dc1, "Get-ADComputer MEMBER01X | Move-ADObject -TargetPath 'CN=Computers,DC=corp,DC=example,DC=com'")?
    expect_local(mem, "check", join, "not_configured")?
    expect_local(mem, "apply", join, "configured")?
    expect_local(mem, "apply", join, "already_configured")?
    let back = ps(dc1, "(Get-ADComputer MEMBER01X).DistinguishedName")?
    if !back.starts_with("CN=MEMBER01X,OU=Servers,") { return Err("a local administrator's run left MEMBER01X at '" + back + "'") }
    // The NetBIOS name of the domain, and a UPN as the credential.
    expect_local(mem, "check", Value::Map(#{
        "domain_name": s("CORP"),
        "credential_user": s("Administrator@corp.example.com"),
        "credential_password": s("vmlab123!"),
        "ou_path": s("ou=servers, dc=corp, dc=example, dc=com")
    }), "already_configured")?
    // Without a credential the error says what to set.
    let bare = Value::Map(#{ "domain_name": s("corp.example.com"), "ou_path": s("OU=Servers,DC=corp,DC=example,DC=com") })
    let no_cred = expect_local(mem, "check", bare, "error")?
    if !no_cred.contains("credential_user") { return Err("ou_path without a credential: the error does not name credential_user: " + no_cred) }
    // Leaving does not read the OU, so there it needs no credential.
    expect_local(mem, "check", Value::Map(#{
        "domain_name": s("corp.example.com"),
        "ensure": s("absent"),
        "ou_path": s("OU=Servers,DC=corp,DC=example,DC=com")
    }), "not_configured")?
    // SYSTEM reads the directory with the machine's account, so it needs no
    // credential, and a credential that no longer works does not matter.
    let sys = mem.check_resource("windows_domain.domain_member", bare)?
    if sys.status != "already_configured" { return Err("ou_path as SYSTEM without a credential: expected already_configured, got " + sys.status + " (" + sys.message + ")") }
    let stale = mem.check_resource("windows_domain.domain_member", Value::Map(#{
        "domain_name": s("corp.example.com"),
        "credential_user": s("CORP\\Administrator"),
        "credential_password": s("no-longer-valid"),
        "ou_path": s("OU=Servers,DC=corp,DC=example,DC=com")
    }))?
    if stale.status != "already_configured" { return Err("ou_path as SYSTEM with a stale credential: expected already_configured, got " + stale.status + " (" + stale.message + ")") }
    lab.log("a local administrator reads and repairs the OU with the credential")

    // A domain that answers is never re-created, even when :new_forest asks.
    let nf = mem.apply_resource("windows_domain.domain_controller", Value::Map(#{
        "domain_name": s("corp.example.com"),
        "mode": s("new_forest"),
        "safe_mode_password": s("P@ssw0rd-DSRM!")
    }))?
    if nf.status != "error" || !nf.message.contains("refusing to create a second forest") {
        return Err("mode = :new_forest for an existing domain: expected the refusal, got " + nf.status + " (" + nf.message + ")")
    }
    // A credential under :auto means "join", so an unknown domain is an error.
    let ad = mem.apply_resource("windows_domain.domain_controller", Value::Map(#{
        "domain_name": s("nosuch.example.com"),
        "safe_mode_password": s("P@ssw0rd-DSRM!"),
        "credential_user": s("CORP\\Administrator"),
        "credential_password": s("vmlab123!")
    }))?
    if ad.status != "error" || !ad.message.contains("can be found") {
        return Err(":auto with a credential for an unknown domain: expected an error, got " + ad.status + " (" + ad.message + ")")
    }

    // --- dc02: additional DC, in site Branch, with its own folders --------
    lab.log("bringing up dc02 (additional DC)")
    let dc2 = lab.machine("dc02")?
    settle(dc2)?
    wait_resolve(dc2, "corp.example.com")?
    install_role(dc2)?
    promote(dc2, "windows_domain.domain_controller",
        Value::Map(#{
            "domain_name": s("corp.example.com"),
            "safe_mode_password": s("P@ssw0rd-DSRM!"),
            "credential_user": s("CORP\\Administrator"),
            "credential_password": s("vmlab123!"),
            "site_name": s("Branch"),
            "database_path": s("C:\\NTDS2"),
            "log_path": s("C:\\NTDS2LOG"),
            "sysvol_path": s("C:\\SYSVOL2")
        }))?
    let dcs = ad_wait(dc2, "(Get-ADDomainController -Filter *).Count", "$v -ge 2")?
    if dcs == "0" || dcs == "1" {
        return Err("dc02 did not register as a second DC (count='" + dcs + "')")
    }
    let placed = ps(dc2,
        "$n = Get-ItemProperty 'HKLM:\\SYSTEM\\CurrentControlSet\\Services\\NTDS\\Parameters'; " +
        "[System.DirectoryServices.ActiveDirectory.ActiveDirectorySite]::GetComputerSite().Name + '|' + (Split-Path $n.'DSA Database file') + '|' + $n.'Database log files path' + '|' + " +
        "(Split-Path (Get-ItemProperty 'HKLM:\\SYSTEM\\CurrentControlSet\\Services\\Netlogon\\Parameters').SysVol)")?
    if placed.to_upper() != "BRANCH|C:\\NTDS2|C:\\NTDS2LOG|C:\\SYSVOL2" { return Err("dc02 site and folders are '" + placed + "'") }
    // Demoting "a DC of alt.test" must leave this DC of corp alone.
    let od = dc2.check_resource("windows_domain.domain_controller", Value::Map(#{
        "domain_name": s("alt.test"),
        "ensure": s("absent"),
        "local_admin_password": s("vmlab123!")
    }))?
    if od.status != "already_configured" {
        return Err(":absent for another domain on dc02: expected already_configured, got " + od.status + " (" + od.message + ")")
    }
    lab.log("dc02 replicated into corp.example.com, in site Branch")

    // --- dc-alt: a second, independent forest with explicit levels ------
    lab.log("bringing up dc-alt (second forest)")
    let alt = lab.machine("dc-alt")?
    settle(alt)?
    install_role(alt)?
    promote(alt, "windows_domain.domain_controller",
        Value::Map(#{
            "domain_name": s("alt.test"),
            "netbios_name": s("ALT"),
            "forest_mode": s("WinThreshold"),
            "domain_mode": s("WinThreshold"),
            "safe_mode_password": s("P@ssw0rd-DSRM!"),
            "install_dns": b(true)
        }))?
    let da = ad_wait(alt, "(Get-ADDomain).DNSRoot", "$v -eq 'alt.test'")?
    if da != "alt.test" {
        return Err("dc-alt is not a DC for alt.test: '" + da + "'")
    }
    lab.log("dc-alt is up as a DC for alt.test")

    // --- dc-alt again: demote the last DC, taking the domain with it ------
    lab.log("demoting dc-alt as the last DC of alt.test")
    promote(alt, "windows_domain.domain_controller", Value::Map(#{
        "domain_name": s("alt.test"),
        "ensure": s("absent"),
        "local_admin_password": s("vmlab123!"),
        "last_dc_in_domain": b(true),
        "credential_user": s("ALT\\Administrator"),
        "credential_password": s("vmlab123!")
    }))?
    let ma = membership(alt)?
    if gv_bool(ma, "is_dc") || gv_bool(ma, "part_of_domain") {
        return Err("dc-alt is still a DC or domain member after removing the last DC (role '" + gv_str(ma, "role") + "')")
    }
    lab.log("dc-alt demoted (role '" + gv_str(ma, "role") + "')")

    // --- dc02 again: forced demotion -------------------------------------
    lab.log("demoting dc02 with force_removal")
    promote(dc2, "windows_domain.domain_controller", Value::Map(#{
        "domain_name": s("corp.example.com"),
        "ensure": s("absent"),
        "local_admin_password": s("vmlab123!"),
        "force_removal": b(true),
        "credential_user": s("CORP\\Administrator"),
        "credential_password": s("vmlab123!")
    }))?
    let m2 = membership(dc2)?
    if gv_bool(m2, "is_dc") {
        return Err("dc02 is still a DC after demotion (role '" + gv_str(m2, "role") + "')")
    }
    if gv_count(m2, "fsmo_roles") != 0 {
        return Err("demoted dc02 still reports FSMO roles")
    }
    lab.log("dc02 demoted (role '" + gv_str(m2, "role") + "')")

    // --- member01 again: leave the domain, then change workgroup ----------
    lab.log("member01 leaves corp.example.com")
    promote(mem, "windows_domain.domain_member", Value::Map(#{
        "domain_name": s("corp.example.com"),
        "ensure": s("absent"),
        "credential_user": s("CORP\\Administrator"),
        "credential_password": s("vmlab123!")
    }))?
    let out = membership(mem)?
    if gv_bool(out, "part_of_domain") || gv_str(out, "workgroup") != "WORKGROUP" {
        return Err("member01 did not land in WORKGROUP (workgroup '" + gv_str(out, "workgroup") + "')")
    }
    lab.log("moving member01 into workgroup TESTWG")
    promote(mem, "windows_domain.workgroup_member", Value::Map(#{ "workgroup_name": s("TESTWG") }))?
    let wg = membership(mem)?
    if gv_bool(wg, "part_of_domain") || gv_str(wg, "workgroup") != "TESTWG" {
        return Err("member01 did not land in TESTWG (workgroup '" + gv_str(wg, "workgroup") + "')")
    }
    lab.log("member01 left the domain and moved into TESTWG")

    Ok(true)
}
