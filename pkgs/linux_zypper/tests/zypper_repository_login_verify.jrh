use value
use fs
use shell
use encoding

fn login_path(alias: string) -> string { "/etc/zypp/credentials.d/config-weave-" + alias }

fn baseurl(alias: string) -> Result[string, string] {
    let p = "/etc/zypp/repos.d/" + alias + ".repo"
    if !fs::is_file(p) { return Ok("") }
    for l in fs::read(p)?.split("\n") {
        if l.starts_with("baseurl=") { return Ok(l.slice(8, l.len())) }
    }
    Ok("")
}

fn login(alias: string, text: string) -> Result[unit, string] {
    let want = "http://127.0.0.1:8099/" + alias + "?credentials=config-weave-" + alias
    if baseurl(alias)? != want { return Err(alias + " has the url " + baseurl(alias)?) }
    let st = shell::bash("stat -c '%a %u' " + login_path(alias), Value::Null)?
    if st.stdout.trim() != "600 0" { return Err("the login of " + alias + " has mode and owner " + st.stdout.trim()) }
    if fs::read(login_path(alias))? != text { return Err("the login of " + alias + " is not as declared") }
    Ok(())
}

fn verify(facts: Value) -> Result[bool, string] {
    login("cw-login", "username=cw user\npassword=p@ss:w#rd%40'=x\n")?
    login("cw-login-drift", "username=cw\npassword=new\n")?
    if baseurl("cw-login-dropped")? != "http://127.0.0.1:8099/cw-login-dropped" { return Err("cw-login-dropped still has the url " + baseurl("cw-login-dropped")?) }
    if baseurl("cw-login-user")? != "http://cw@127.0.0.1:8099/cw-login-user" { return Err("cw-login-user has the url " + baseurl("cw-login-user")?) }
    for alias in ["cw-login-gone", "cw-login-inurl", "cw-login-half", "cw-login-dir"] {
        if baseurl(alias)? != "" { return Err(alias + " should not be defined") }
    }
    for alias in ["cw-login-dropped", "cw-login-gone", "cw-login-half", "cw-login-dir"] {
        if fs::lexists(login_path(alias)) { return Err("the login of " + alias + " should not exist") }
    }
    let left = shell::bash("ls -A /etc/zypp/credentials.d | grep cw-tmp", Value::Null)?
    if left.success { return Err("a temporary file was left behind: " + left.stdout.trim()) }

    // zypper really sends the login to the server that setup wrote. The
    // refresh itself fails: the server has no repository.
    let cmd = "rm -f /tmp/cw-logins; perl /tmp/cw-login-server.pl & for i in $(seq 100); do test -e /tmp/cw-logins && break; sleep 0.1; done; timeout 60 zypper --non-interactive refresh cw-login >/dev/null 2>&1; kill $!; cat /tmp/cw-logins"
    let out = shell::bash(cmd, Value::Null)?
    let sent = encoding::base64_encode(encoding::utf8("cw user:p@ss:w#rd%40'=x"))?
    if !out.stdout.split("\n").contains(sent) { return Err("zypper did not send the login: " + out.stderr.trim()) }
    Ok(true)
}
