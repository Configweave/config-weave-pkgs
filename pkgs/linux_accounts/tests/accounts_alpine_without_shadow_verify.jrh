use value
use fs

fn verify(facts: Value) -> Result[bool, string] {
    if fs::exists("/usr/sbin/usermod") { return Err("the shadow package is installed") }
    let want = "\ncwhash:$6$cwoldsalt$6WuoAckJ/yW4meizOjdW.7nS4YDyL.Bilyc9CgqKoKPAZuncMU2.JRq.xLFfUtFF0ojeSiL7eFj6izqcro3iD0:"
    if !("\n" + fs::read("/etc/shadow")?).contains(want) { return Err("cwhash does not have the password hash") }
    Ok(true)
}
