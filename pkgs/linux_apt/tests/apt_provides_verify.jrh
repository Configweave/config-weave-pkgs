use value
use shell

fn installed(name: string) -> Result[bool, string] {
    let out = shell::bash("dpkg-query -W -f='${{db:Status-Status}}' " + name + " 2>/dev/null", Value::Null)?
    Ok(out.stdout.trim() == "installed")
}

fn verify(facts: Value) -> Result[bool, string] {
    for n in ["mawk", "cw-mta-a", "cw-solo-impl", "cw-real", "cw-alt"] {
        if !installed(n)? { return Err(n + " should be installed") }
    }
    if installed("cw-mta-b")? { return Err("cw-mta-b should not be installed: cw-mta-a provides cw-mta already") }
    Ok(true)
}
