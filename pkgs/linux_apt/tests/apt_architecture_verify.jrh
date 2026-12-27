use value
use shell

fn verify(facts: Value) -> Result[bool, string] {
    let out = shell::bash("apt-mark showhold", Value::Null)?
    if !out.success { return Err(out.stderr.trim()) }
    let held = out.stdout.trim().replace("\n", " ")
    if held != "bash sed" { return Err("expected holds on bash and sed, apt-mark lists '" + held + "'") }
    let tz = shell::bash("test \"$(dpkg-query -W -f='${{db:Status-Status}}' tzdata 2>/dev/null)\" = installed", Value::Null)?
    if tz.success { return Err("tzdata should have been removed") }
    Ok(true)
}
