use value
use regex
use shell
use common

// What LVM says about its volume groups, physical volumes and logical
// volumes. Sizes are bytes. Nothing here changes a disk.

struct Vg {
    name: string,
    extent: int,
    free: int,
}

// name is the kernel name of the device, "" when it is missing. slack is
// the space at the end of the device that the physical volume does not use.
struct Pv {
    name: string,
    path: string,
    vg: string,
    slack: int,
}

// origin is what a snapshot is a snapshot of, pool the pool of a thin
// volume, and layout LVM's own description, such as linear or thin,sparse.
struct Lv {
    name: string,
    size: int,
    layout: string,
    origin: string,
    pool: string,
}

fn name_param(params: Value, key: string) -> Result[string, string] {
    let v = common::param_str(params, key, "")
    if !regex::is_match("^[A-Za-z0-9_+][A-Za-z0-9_+.-]*$", v) || v.len() > 127 {
        return Err("invalid '" + key + "' '" + v + "' (letters, digits, underscores, plus signs, dots and hyphens, not starting with a dot or hyphen)")
    }
    Ok(v)
}

// The number of a row in the reports below, 0 when the field is empty.
fn num(row: List[string], i: int) -> int { row.get(i).unwrap_or("").parse_int().unwrap_or(0) }

// The rows of an LVM report. No name can hold the separator.
fn report(cmd: string, fields: string, rest: string) -> Result[List[List[string]], string] {
    let out: List[List[string]] = []
    for l in common::output(cmd, cmd + " --noheadings --nosuffix --units b --separator '|' -o " + fields + rest)?.split("\n") {
        if l.trim() == "" { continue }
        let row: List[string] = []
        for f in l.split("|") { row.push(f.trim()) }
        out.push(row)
    }
    Ok(out)
}

fn find_vg(name: string) -> Result[Option[Vg], string] {
    let have: Option[Vg] = None
    for r in report("vgs", "vg_name,vg_extent_size,vg_free_count", "")? {
        if r.get(0).unwrap_or("") != name { continue }
        if have.is_some() { return Err("there are two volume groups with the name " + name) }
        have = Some(Vg { name: name, extent: num(r, 1), free: num(r, 2) })
    }
    Ok(have)
}

fn pvs() -> Result[List[Pv], string] {
    let out: List[Pv] = []
    for r in report("pvs", "pv_name,vg_name,dev_size,pv_size,pe_start,pv_mda_count,pv_mda_size", "")? {
        let p = r.get(0).unwrap_or("")
        // A second metadata area lies behind the extents.
        let tail = if num(r, 5) > 1 { 2 * num(r, 6) } else { 0 }
        out.push(Pv {
            name: if p.starts_with("/dev/") { common::kernel_name(p)? } else { "" },
            path: p,
            vg: r.get(1).unwrap_or(""),
            slack: num(r, 2) - num(r, 3) - num(r, 4) - tail,
        })
    }
    Ok(out)
}

fn lvs(vg: string) -> Result[List[Lv], string] {
    let out: List[Lv] = []
    for r in report("lvs", "lv_name,lv_size,lv_layout,origin,pool_lv", " -- " + common::q(vg))? {
        out.push(Lv {
            name: r.get(0).unwrap_or(""),
            size: num(r, 1),
            layout: r.get(2).unwrap_or(""),
            origin: r.get(3).unwrap_or(""),
            pool: r.get(4).unwrap_or(""),
        })
    }
    Ok(out)
}
