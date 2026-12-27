use value
use fs
use shell

fn expect_file(p: string, text: string, attrs: string) -> Result[unit, string] {
    let out = shell::bash("stat -c '%F %a %U %G' -- " + p, Value::Null)?
    if out.stdout.trim() != "regular file " + attrs { return Err(p + " is " + out.stdout.trim() + ", not a file with " + attrs) }
    if fs::read(p)? != text { return Err(p + " holds " + fs::read(p)?) }
    Ok(())
}

fn verify(facts: Value) -> Result[bool, string] {
    let blob = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOccupiedNameKey"
    expect_file("/home/cwpipe/.ssh/authorized_keys", blob + " x\n", "600 cwpipe users")?
    expect_file("/home/cwtaken/.ssh/authorized_keys", blob + " x\n", "600 cwtaken users")?
    expect_file("/home/cwpipe/.ssh/known_hosts", "cw.example " + blob + "\n", "644 cwpipe users")?
    expect_file("/srv/other.txt", "other\n", "644 root root")?
    if fs::list_dir("/home/cwpipe/.ssh")? != [".authorized_keys.cw-tmp", ".known_hosts.cw-tmp", "authorized_keys", "known_hosts"] { return Err("other files are in /home/cwpipe/.ssh") }
    Ok(true)
}
