use value
use fs
use shell

fn stat(p: string) -> Result[string, string] {
    let out = shell::bash("stat -c '%a %U %G' -- '" + p + "'", Value::Null)?
    if !out.success { return Err("stat " + p + " failed") }
    Ok(out.stdout.trim())
}

fn verify(facts: Value) -> Result[bool, string] {
    let root = fs::read("/root/.ssh/known_hosts")?
    let want = "cw-rot.example ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINewRotatedHostKey\ncw-rot.example ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABOtherTypeKey\n[cw-gone.example]:2222 ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKeepPortKey\ncw-default.example ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDefaultHomeKey\n"
    want = want + "[cw-rot.example]:2222 ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAlternatePortKey\n"
    want = want + "[cw-rot.example]:2200 ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBarePortKey\n"
    if root != want { return Err("root known_hosts is\n" + root) }
    if fs::exists("/.ssh/known_hosts") { return Err("an entry was written under HOME=/") }
    if stat("/root/.ssh")? != "700 root root" { return Err("/root/.ssh is " + stat("/root/.ssh")?) }

    let user = fs::read("/home/cwkh/.ssh/known_hosts")?
    if user != "cw-user.example ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIUserHomeHostKey\n" { return Err("cwkh known_hosts is\n" + user) }
    if stat("/home/cwkh/.ssh")? != "700 cwkh users" { return Err("/home/cwkh/.ssh is " + stat("/home/cwkh/.ssh")?) }
    if !stat("/home/cwkh/.ssh/known_hosts")?.ends_with(" cwkh users") { return Err("cwkh known_hosts is " + stat("/home/cwkh/.ssh/known_hosts")?) }

    // the planted links are left alone, and so are their targets
    if fs::read_link("/home/cwkhl/.ssh/known_hosts")? != "/root/cw-secret-hosts" { return Err("cwkhl known_hosts is no longer the planted symlink") }
    if fs::read_link("/home/cwkhd/.ssh/known_hosts")? != "/root/cw-nowhere-hosts" { return Err("cwkhd known_hosts is no longer the planted symlink") }
    if stat("/root/cw-secret-hosts")? != "600 root root" { return Err("the symlink target is now " + stat("/root/cw-secret-hosts")?) }
    if fs::read("/root/cw-secret-hosts")? != "cw-secret.example ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPlantedLinkSecretKey\n" { return Err("the symlink target was changed") }
    if fs::lexists("/root/cw-nowhere-hosts") { return Err("a file was created at the dangling symlink's target") }

    if fs::read("/etc/ssh/ssh_known_hosts")? != "@cert-authority *.cw.example ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICertAuthorityKey\n" { return Err("ssh_known_hosts not written") }

    // a linked .ssh: another account's directory is untouched, the user's own is edited
    if fs::read_link("/home/cwkhp/.ssh")? != "/root/cw-protected-kh" { return Err("cwkhp .ssh is no longer the planted symlink") }
    if fs::list_dir("/root/cw-protected-kh")? != ["known_hosts"] { return Err("files were left in the directory cwkhp .ssh leads to") }
    if fs::read("/root/cw-protected-kh/known_hosts")? != "cw-prot.example ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIProtectedDirKey\n" { return Err("known_hosts was changed through the linked .ssh") }
    if stat("/root/cw-protected-kh")? != "700 root root" { return Err("/root/cw-protected-kh is now " + stat("/root/cw-protected-kh")?) }
    if fs::read_link("/home/cwkho/.ssh")? != "dotssh" { return Err("cwkho .ssh is no longer a symlink") }
    if fs::read("/home/cwkho/dotssh/known_hosts")? != "cw-stay.example ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOwnDirKeyStays\n" { return Err("cwkho known_hosts is\n" + fs::read("/home/cwkho/dotssh/known_hosts")?) }
    Ok(true)
}
