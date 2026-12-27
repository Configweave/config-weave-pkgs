use value
use fs
use shell

// Shared by stale_temp_converges (/srv/cw-stale) and
// private_writes_converge (/srv/cw-private).

fn sh(cmd: string) -> Result[string, string] {
    let out = shell::bash(cmd, Value::Null)?
    if !out.success { return Err(cmd + ": " + out.stderr.trim()) }
    Ok(out.stdout.trim())
}

fn expect(what: string, got: string, want: string) -> Result[unit, string] {
    if got != want { return Err(what + ": expected '" + want + "', got '" + got + "'") }
    Ok(())
}

// A regular file at `p` with this content and "mode uid gid".
fn expect_file(p: string, text: string, attrs: string) -> Result[unit, string] {
    if fs::read_link(p).is_ok() { return Err(p + " is a symlink") }
    expect(p, fs::read(p)?, text)?
    expect(p + " attrs", sh("stat -c '%a %u %g' -- " + p)?, attrs)
}

fn no_temp(d: string) -> Result[unit, string] {
    if !fs::glob(d + ".*.cw-tmp*")?.is_empty() { return Err("a temp file was left behind in " + d) }
    Ok(())
}

fn verify_stale() -> Result[unit, string] {
    let d = "/srv/cw-stale/"
    expect_file("/srv/other.txt", "other\n", "644 0 0")?
    expect_file(d + "file.txt", "new\n", "644 0 0")?
    expect_file(d + "template.conf", "name=cw\n", "644 0 0")?
    expect_file(d + "line.conf", "a\nb\n", "600 65534 65534")?
    expect_file(d + "line-new.conf", "b\n", "644 0 0")?
    expect_file(d + "block.conf", "a\n# BEGIN config-weave\nb\n# END config-weave\n", "644 0 0")?
    expect_file(d + "block-new.conf", "# BEGIN config-weave\nb\n# END config-weave\n", "644 0 0")?
    expect_file(d + "substitution.conf", "level=info\n", "640 65534 65534")?
    expect_file(d + "directory.txt", "new\n", "644 0 0")?
    no_temp(d)
}

fn verify_private() -> Result[unit, string] {
    let d = "/srv/cw-private/"
    expect_file(d + "file.txt", "secret\n", "600 1234 0")?
    expect_file(d + "template.conf", "secret=cw\n", "640 0 4321")?
    expect_file(d + "download.txt", "payload\n", "600 1234 0")?
    // The seeded chown logs each file it is given. Content gets its owner in
    // the write itself, so only the downloads are there.
    expect("chown log", sh("grep -v download /srv/chown.log | sort -u")?, "")?
    // The server runs as nobody and logs what it can read halfway through.
    expect("server log", sh("sort -u /srv/server.log")?, "served")?

    for f in ["file", "template", "download"] {
        if fs::lexists(d + "bad-" + f) { return Err("a failed step left bad-" + f) }
    }
    expect_file(d + "bad-existing", "old\n", "604 65534 65534")?

    for f in ["link-new", "link-keep", "link-download", "link-bad", "link-bad-download"] {
        expect(f, fs::read_link(d + f)?, "/srv/cw-targets/" + f)?
    }
    for f in ["link-pipe", "link-pipe-line", "link-pipe-download"] {
        expect(f, fs::read_link(d + f)?, "/srv/cw-targets/pipe")?
    }
    expect("pipe", sh("stat -c %F /srv/cw-targets/pipe")?, "fifo")?
    expect("pipe content", sh("timeout 1 cat /srv/cw-targets/pipe || true")?, "")?
    for f in ["link-bad", "link-bad-download"] {
        if fs::lexists("/srv/cw-targets/" + f) { return Err("a failed step left /srv/cw-targets/" + f) }
    }
    expect_file("/srv/cw-targets/link-new", "secret\n", "600 1234 0")?
    expect_file("/srv/cw-targets/link-keep", "new\n", "600 65534 65534")?
    expect_file("/srv/cw-targets/link-download", "payload\n", "640 65534 65534")?
    no_temp("/srv/cw-targets/")?
    no_temp(d)
}

fn verify(facts: Value) -> Result[bool, string] {
    let stale = fs::is_dir("/srv/cw-stale")
    let private = fs::is_dir("/srv/cw-private")
    if !stale && !private { return Err("neither /srv/cw-stale nor /srv/cw-private exists") }
    if stale { verify_stale()? }
    if private { verify_private()? }
    Ok(true)
}
