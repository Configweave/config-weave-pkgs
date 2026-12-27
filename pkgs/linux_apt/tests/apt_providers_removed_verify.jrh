use value
use shell

fn installed(name: string) -> Result[bool, string] {
    let out = shell::bash("dpkg-query -W -f='${{db:Status-Status}}' " + name + " 2>/dev/null", Value::Null)?
    Ok(out.stdout.trim() == "installed")
}

fn verify(facts: Value) -> Result[bool, string] {
    for n in ["cw-mta", "cw-mta-a", "cw-mta-b"] {
        if installed(n)? { return Err(n + " should have been removed") }
    }
    for n in ["cw-mta-doc", "cw-db-impl", "cw-db-user", "cw-locked-impl"] {
        if !installed(n)? { return Err(n + " should still be installed") }
    }
    Ok(true)
}
