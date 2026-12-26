use value
use fs

// The swap entries are the lines whose third field is swap. Their order is
// free.
fn verify(facts: Value) -> Result[bool, string] {
    let text = fs::read("/etc/fstab")?
    let got = text.split("\n").filter(|l| !l.starts_with("#") && l.split(" ").get(2).unwrap_or("") == "swap")
    let want = [
        "/dev/cw-other none swap sw 0 0",
        "/dev/cw-new1 none swap sw 0 0",
        "/cw\\040swap none swap sw 0 0",
        "/dev/cw-opts none swap sw,pri=5 0 0",
        "/dev/cw-word none swap sw 0 0",
    ]
    for w in want {
        if got.filter(|l| l == w).len() != 1 { return Err("expected one '" + w + "' in fstab:\n" + text) }
    }
    if got.len() != want.len() { return Err("fstab has other swap entries:\n" + text) }
    Ok(true)
}
