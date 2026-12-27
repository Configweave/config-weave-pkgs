use value
use fs
use shell

fn expect_file(p: string, text: string, attrs: string) -> Result[unit, string] {
    if fs::read(p)? != text { return Err(p + " holds '" + fs::read(p)? + "'") }
    let out = shell::bash("stat -c '%a %u %g' -- " + p, Value::Null)?
    if out.stdout.trim() != attrs { return Err(p + " is " + out.stdout.trim() + ", not " + attrs) }
    Ok(())
}

fn verify(facts: Value) -> Result[bool, string] {
    let d = "/srv/cw-special/"
    expect_file(d + "sticky/file", "new\n", "640 65534 65534")?
    expect_file(d + "other/refused", "old\n", "644 0 0")?
    if fs::read_link(d + "sticky/link")? != d + "other/refused" { return Err("sticky/link was replaced") }
    // both names of the mounted file: it was written, not replaced
    expect_file(d + "other/mounted", "new\n", "600 1234 0")?
    expect_file(d + "mounted-source", "new\n", "600 1234 0")?
    if fs::read_link(d + "mounted")? != d + "other/mounted" { return Err("mounted was replaced") }
    if fs::list_dir(d + "sticky")? != ["file", "link"] { return Err("a temp file was left behind") }
    Ok(true)
}
