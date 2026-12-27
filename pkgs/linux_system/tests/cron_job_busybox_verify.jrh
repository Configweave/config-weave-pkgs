use value
use shell
use fs

fn verify(facts: Value) -> Result[bool, string] {
    let nobody = shell::bash("crontab -u nobody -l", Value::Null)?
    if !nobody.success || nobody.stdout != "# config-weave: new\n*/5 * * * * /bin/true\n" {
        return Err("job missing or incorrect in nobody's crontab")
    }
    let root = shell::bash("crontab -u root -l", Value::Null)?
    if !root.success || root.stdout != "# keep\n# config-weave: change\n2 * * * * /bin/true\n1 * * * * true\n" {
        return Err("incorrect update or removal in root's crontab")
    }
    if fs::exists("/etc/cron.d/new") || fs::exists("/etc/cron.d/change") {
        return Err("wrote a cron.d file on BusyBox")
    }
    Ok(true)
}
