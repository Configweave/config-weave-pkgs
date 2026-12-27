use value
use fs
use shell

fn stat(p: string) -> Result[string, string] {
    Ok(shell::bash("stat -c '%F %U' -- " + p, Value::Null)?.stdout.trim())
}

fn verify(facts: Value) -> Result[bool, string] {
    let c = "/home/cwspec/.config/"
    if stat(c + "piperc")? != "fifo cwspec" { return Err("piperc is now " + stat(c + "piperc")?) }
    let read = shell::bash("timeout 1 cat " + c + "piperc", Value::Null)?
    if read.stdout != "" { return Err("piperc was written to: " + read.stdout) }
    // the source shows that the mounted file was written, not replaced
    for p in [c + "mountedrc", "/srv/mounted-source"] {
        if fs::read(p)? != "[G]\nkeep=1\nk=v\n" { return Err(p + " holds " + fs::read(p)?) }
        if stat(p)? != "regular file cwspec" { return Err(p + " is " + stat(p)?) }
    }
    Ok(true)
}
