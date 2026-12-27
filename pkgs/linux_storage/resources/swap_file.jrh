use value
use fs
use path
use log
use regex
use common

// A file that the kernel swaps to. What a swap file holds is worth nothing
// once it is off, so a file with a swap signature is replaced freely; any
// other file is data.

struct Want {
    path: string,
    size: int,
    allow: bool,
    present: bool,
}

struct State {
    exists: bool,
    swap: bool,
    active: bool,
    size: int,
    private: bool,
}

fn want(params: Value) -> Result[Want, string] {
    let p = common::param_str(params, "path", "")
    if !p.starts_with("/") || p.ends_with("/") || regex::is_match("[\\x00-\\x1f]", p) { return Err("'path' must be the absolute path of a file") }
    if p.starts_with("/dev/") { return Err("'path' must be a file, not a device") }
    let present = common::want_present(params)?
    let size = common::param_str(params, "size", "")
    if present && size == "" { return Err("'size' is required when ensure is :present") }
    Ok(Want {
        path: p,
        size: if present { common::bytes("size", size)? } else { 0 },
        allow: common::param_bool(params, "allow_reformat", false),
        present: present,
    })
}

fn require_regular(w: Want) -> Result[unit, string] {
    let md = fs::metadata(w.path)?
    if !common::param_bool(md, "is_file", false) || common::param_bool(md, "is_symlink", false) { return Err(w.path + " exists and is not a regular file") }
    Ok(())
}

fn state(w: Want) -> Result[State, string] {
    if !fs::lexists(w.path) { return Ok(State { exists: false, swap: false, active: false, size: 0, private: false }) }
    require_regular(w)?
    let md = fs::metadata(w.path)?
    common::need(["blkid"])?
    let out = common::sh("blkid -p -o value -s TYPE -- " + common::q(w.path))?
    if !out.success && out.code != 2 && out.code != 8 { return Err(common::cmd_err("blkid " + w.path, out)) }
    let real = common::output("realpath " + w.path, "realpath -- " + common::q(w.path))?.trim()
    Ok(State {
        exists: true,
        swap: out.stdout.trim() == "swap",
        active: common::active_swaps()?.contains(real),
        size: common::param_int(md, "size", 0),
        private: common::param_int(md, "mode", 0) == 384 && common::param_int(md, "uid", -1) == 0,
    })
}

fn refuse_data(w: Want, s: State) -> Result[unit, string] {
    if s.exists && !s.swap && !s.active && !w.allow {
        return Err(w.path + " exists and is not a swap file; set allow_reformat = true to allow destroying what it holds")
    }
    Ok(())
}

fn check(params: Value) -> Result[CheckResult, string] {
    let w = want(params)?
    if fs::lexists(w.path) {
        // Without blkid nothing can tell what the file holds, and an earlier
        // step can still install it.
        require_regular(w)?
        let tool = common::missing_tool(["blkid"])?
        if tool != "" {
            log::warn(tool)
            return Ok(CheckResult::NotConfigured)
        }
    }
    let s = state(w)?
    refuse_data(w, s)?
    let ok = if w.present { s.exists && s.swap && s.active && s.private && s.size == w.size } else { !s.exists }
    if ok { return Ok(CheckResult::AlreadyConfigured) }
    Ok(CheckResult::NotConfigured)
}

fn off(w: Want, s: State) -> Result[unit, string] {
    if !s.active { return Ok(()) }
    log::info("turning off swap on " + w.path)
    common::run("swapoff " + w.path, "swapoff -- " + common::q(w.path))
}

// The file is filled with real blocks, because the kernel refuses a file
// with holes, and on btrfs also one with copy-on-write. The swap that is
// active now is turned off only when nothing but the swap itself can fail:
// a write that fails, on a disk that fills up for example, leaves it active.
fn create(w: Want, s: State) -> Result[unit, string] {
    let dir = path::parent(w.path)
    if !fs::is_dir(dir) { return Err("the directory " + dir + " does not exist") }
    let free = common::output("reading the free space of " + dir, "df -P -k -- " + common::q(dir) + " | tail -n 1 | tr -s ' ' | cut -d ' ' -f 4")?.trim().parse_int().unwrap_or(0) * 1024
    if free + s.size < w.size { return Err("there is no room for " + w.path + ": " + str(w.size / 1048576) + " MiB wanted, " + str((free + s.size) / 1048576) + " MiB free") }
    if free < w.size {
        if s.swap { return resize(w, s) }
        // data that the step may destroy, and no room for the new file beside it
        off(w, s)?
        fs::delete(w.path)?
    }
    replace(w, s)
}

// Write the file in full under another name and rename it when it is a
// complete swap area, so a run that is cut off leaves no half-made file at
// `path`.
fn replace(w: Want, s: State) -> Result[unit, string] {
    let tmp = path::join(path::parent(w.path), "." + path::filename(w.path) + ".cw-tmp")
    let t = common::q(tmp)
    log::info("creating swap file " + w.path)
    let made = common::run("creating " + w.path,
        "umask 077; rm -f -- " + t + " && : > " + t + " && " +
        "if [ \"$(stat -f -c %T -- " + t + ")\" = btrfs ]; then chattr +C -- " + t + "; fi && " +
        "dd if=/dev/zero of=" + t + " bs=1048576 count=" + str(w.size / 1048576) + " conv=notrunc,fsync 2>&1 && " +
        "chown 0:0 -- " + t + " && mkswap -- " + t)
    if made.is_ok() {
        made = off(w, s)
        if made.is_ok() { made = fs::move(tmp, w.path) }
    }
    if let Err(e) = made {
        if fs::lexists(tmp) { fs::delete(tmp).unwrap_or(()) }
        return Err(e)
    }
    Ok(())
}

// Without room for a second file the swap file itself gets the new size. Its
// swap area is written last, so when the file cannot grow, cutting it back
// gives the old swap file again.
fn resize(w: Want, s: State) -> Result[unit, string] {
    let f = common::q(w.path)
    off(w, s)?
    log::info("resizing swap file " + w.path)
    let kept = s.size / 1048576
    let fill = if w.size > s.size { "dd if=/dev/zero of=" + f + " bs=1048576 seek=" + str(kept) + " count=" + str(w.size / 1048576 - kept) + " conv=notrunc,fsync 2>&1" } else { "truncate -s " + str(w.size) + " -- " + f }
    if let Err(e) = common::run("resizing " + w.path, "chown 0:0 -- " + f + " && chmod 0600 -- " + f + " && " + fill) {
        let back = "truncate -s " + str(s.size) + " -- " + f + (if s.active { " && swapon -- " + f } else { "" })
        if let Err(b) = common::run("turning the old swap file on again", back) { return Err(e + "; " + b) }
        return Err(e)
    }
    common::run("mkswap " + w.path, "mkswap -- " + f)
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let w = want(params)?
    let s = state(w)?
    refuse_data(w, s)?
    if !w.present {
        if !s.exists { return Ok(ApplyResult::Success) }
        common::need(["swapoff"])?
        off(w, s)?
        fs::delete(w.path)?
        return Ok(ApplyResult::Success)
    }
    common::need(["mkswap", "swapon", "swapoff"])?
    let keep = s.exists && s.swap && s.size == w.size
    if keep && !s.private {
        fs::chown(w.path, Value::Int(0), Value::Int(0))?
        fs::chmod(w.path, Value::String("0600"))?
    }
    if !keep { create(w, s)? }
    if !keep || !s.active { common::run("swapon " + w.path, "swapon -- " + common::q(w.path))? }
    Ok(ApplyResult::Success)
}
