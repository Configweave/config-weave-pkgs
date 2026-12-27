use value
use fs
use log
use common
use lvm

// One LVM volume group and the devices that are its physical volumes. The
// group only gets larger here: a device is added, never taken out.

struct Want {
    name: string,
    devices: List[string],
    allow: bool,
    present: bool,
}

// action is "none", "wait" (an earlier step can still bring what is missing or
// remove what is in the way), "change" or "remove". add, clear and grow hold
// kernel names: devices that become physical volumes, those of them that are
// wiped first, and physical volumes that are smaller than their device.
struct Plan {
    action: string,
    create: bool,
    add: List[string],
    clear: List[string],
    grow: List[string],
    why: string,
}

fn want(params: Value) -> Result[Want, string] {
    let present = common::want_present(params)?
    let devices: List[string] = []
    if present {
        if let Some(l) = params.get("devices").unwrap_or(Value::Null).as_list() {
            for d in l { devices.push(common::dev_param(Value::Map(#{ "devices": d }), "devices")?) }
        }
        if devices.len() == 0 { return Err("'devices' is required when ensure is :present") }
    }
    Ok(Want {
        name: lvm::name_param(params, "name")?,
        devices: devices,
        allow: common::param_bool(params, "allow_reformat", false),
        present: present,
    })
}

fn simple(action: string, why: string) -> Plan {
    let none: List[string] = []
    Plan { action: action, create: false, add: none, clear: none, grow: none, why: why }
}

fn plan(w: Want) -> Result[Plan, string] {
    let tool = common::missing_tool(["vgs", "pvs", "lvs", "wipefs"])?
    if tool != "" { return Ok(simple("wait", tool)) }
    let vg = lvm::find_vg(w.name)?
    if !w.present {
        if vg.is_none() { return Ok(simple("none", "")) }
        let held: List[string] = []
        for l in lvm::lvs(w.name)? { held.push(l.name) }
        if held.len() > 0 {
            return Ok(simple("wait", "removing the volume group " + w.name + " is refused, because it holds logical volumes (" + held.join(", ") + "); remove them with linux_storage.lvm_logical_volume first"))
        }
        return Ok(simple("remove", "volume group " + w.name + " exists"))
    }
    if vg.is_none() && fs::lexists("/dev/" + w.name) { return Err("a volume group cannot have the name " + w.name + ", because /dev/" + w.name + " exists") }

    let extent = if let Some(v) = vg { v.extent } else { 0 }
    let have = lvm::pvs()?
    let missing = ""
    let seen: List[string] = []
    let add: List[string] = []
    let clear: List[string] = []
    let grow: List[string] = []
    for d in w.devices {
        let name = common::kernel_name(d)?
        if name == "" {
            missing = d
            continue
        }
        if seen.contains(name) { continue }
        seen.push(name)
        let owner = ""
        let is_pv = false
        let slack = 0
        for p in have {
            if p.name == name {
                is_pv = true
                owner = p.vg
                slack = p.slack
            }
        }
        if owner == w.name {
            if slack >= extent { grow.push(name) }
            continue
        }
        let what = "adding " + d + " to the volume group " + w.name
        if owner != "" { return Err(what + " is refused, because it belongs to the volume group " + owner) }
        if !common::is_partition(name) && common::kernel_parts(name)?.len() > 0 {
            return Err(what + " is refused, because it is a disk with partitions; list a partition, or remove them with linux_storage.partition first")
        }
        let used_by = common::in_use(name)?
        if used_by != "" { return Err(what + " is refused, because " + used_by) }
        add.push(name)
        // A physical volume of no group holds nothing.
        if is_pv { continue }
        let sigs = common::signatures(name)?
        if sigs.len() > 0 {
            if !w.allow { return Err(d + " holds " + sigs.join(", ") + ", and " + what + " destroys its data; set allow_reformat = true to allow it") }
            clear.push(name)
        }
    }
    if missing != "" { return Ok(simple("wait", "there is no device " + missing)) }
    if add.len() == 0 && grow.len() == 0 { return Ok(simple("none", "")) }
    let why = "volume group " + w.name + (if vg.is_none() { " does not exist" } else if add.len() > 0 { " lacks " + add.join(", ") } else { " does not use all of " + grow.join(", ") })
    Ok(Plan { action: "change", create: vg.is_none(), add: add, clear: clear, grow: grow, why: why })
}

fn check(params: Value) -> Result[CheckResult, string] {
    let p = plan(want(params)?)?
    if p.action == "none" { return Ok(CheckResult::AlreadyConfigured) }
    if p.action == "wait" { log::warn(p.why) }
    Ok(CheckResult::NotConfigured)
}

fn nodes(names: List[string]) -> string {
    let out: List[string] = []
    for n in names { out.push(common::q(common::node(n))) }
    out.join(" ")
}

// The physical volumes are wiped as well, so the devices are blank again.
fn remove(w: Want) -> Result[unit, string] {
    common::need(["vgremove", "pvremove"])?
    let devs: List[string] = []
    for p in lvm::pvs()? { if p.vg == w.name { devs.push(common::q(p.path)) } }
    common::run("removing the volume group " + w.name, "vgremove -- " + common::q(w.name))?
    common::run("removing the physical volumes of " + w.name, "pvremove -- " + devs.join(" "))
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let w = want(params)?
    let p = plan(w)?
    if p.action == "wait" {
        // The link of a partition that was just made can come a moment late.
        common::settle()?
        p = plan(w)?
        if p.action == "wait" { return Err(p.why) }
    }
    if p.action == "none" { return Ok(ApplyResult::Success) }
    log::info(p.why + ": " + p.action)
    if p.action == "remove" {
        remove(w)?
    } else {
        common::need(["vgcreate", "vgextend", "pvresize"])?
        for n in p.clear { common::wipe(n)? }
        // Without --yes: when LVM finds something to ask about, it fails.
        if p.add.len() > 0 {
            let cmd = if p.create { "vgcreate" } else { "vgextend" }
            common::run(cmd + " " + w.name, cmd + " -- " + common::q(w.name) + " " + nodes(p.add))?
        }
        if p.grow.len() > 0 { common::run("growing the physical volumes of " + w.name, "pvresize -- " + nodes(p.grow))? }
    }
    common::settle()?
    Ok(ApplyResult::Success)
}
