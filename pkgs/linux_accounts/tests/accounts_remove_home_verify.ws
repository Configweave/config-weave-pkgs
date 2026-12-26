use value
use fs

fn verify(facts: Value) -> Result[bool, string] {
    let passwd = "\n" + fs::read("/etc/passwd")?
    for name in ["cwleft", "cwowned", "cwnohome", "cwslash"] {
        if passwd.contains("\n" + name + ":") { return Err(name + " not removed") }
    }
    if !fs::exists("/home/cwleft/file") { return Err("cwleft's home was expected to stay: userdel refuses it") }
    if fs::exists("/home/cwowned") { return Err("cwowned's home not removed") }
    if !fs::is_dir("/etc") { return Err("/ was touched") }
    Ok(true)
}
