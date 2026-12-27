use value
use fs
use shell

fn want(file: string, key: string, expected: string) -> Result[bool, string] {
    let got = shell::bash("git config --file " + file + " --get " + key, Value::Null)?.stdout.trim()
    if got == expected { return Ok(true) }
    Err(file + ": " + key + " = '" + got + "', expected '" + expected + "'")
}

fn link(p: string, target: string) -> Result[bool, string] {
    if fs::read_link(p)? == target { return Ok(true) }
    Err(p + " no longer leads to " + target)
}

// The refused links and their targets are as setup made them; the followed
// ones are still links, and the file behind them has the new keys.
fn verify(facts: Value) -> Result[bool, string] {
    let d = "/root/cw-protected-git"
    if fs::read(d + "/config")? != "[cw]\n\tsecret = 1\n" { return Err("the refused target was changed") }
    if fs::list_dir(d)? != ["config", "shared"] { return Err(d + " holds " + fs::list_dir(d)?.join(", ")) }

    let links = link("/home/cwgitp/.gitconfig", d + "/config")? &&
        link("/home/cwgitd/.gitconfig", d + "/missing")? &&
        link("/home/cwgitc/.gitconfig", "dots/gitconfig")? &&
        link("/home/cwgitc/dots/gitconfig", d + "/config")? &&
        link("/home/cwgito/.gitconfig", "dots/gitconfig")? &&
        link("/home/cwgitr/.gitconfig", d + "/shared")?

    let own = "/home/cwgito/dots/gitconfig"
    let written = want(own, "cw.seeded", "1")? &&
        want(own, "user.name", "Own Dotfiles")? &&
        want(own, "alias.co", "checkout")? &&
        want(d + "/shared", "cw.seeded", "1")? &&
        want(d + "/shared", "user.name", "Shared")?
    Ok(links && written)
}
