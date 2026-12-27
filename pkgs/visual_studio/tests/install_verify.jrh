use value
use fs
use path
use common

fn build_tools() -> Result[Value, string] {
    let found = common::instances("Microsoft.VisualStudio.Product.BuildTools", "[17.0,18.0)", true)?
    if found.is_empty() { return Err("vswhere finds no Build Tools 2022 instance") }
    Ok(found.get(0).unwrap())
}

fn has_package(inst: Value, id: string) -> bool {
    common::get_list(inst, "packages").any(|p| common::get_str(p, "id").to_lower() == id.to_lower())
}

fn explicit(inst: Value) -> Result[List[string], string] {
    let out: List[string] = []
    for p in common::selected_packages(common::get_str(inst, "instanceId"))? {
        if common::is_explicit_selection(p) { out.push(common::get_str(p, "id").to_lower()) }
    }
    Ok(out)
}

// The accounts besides SYSTEM and Administrators that can create, replace or
// delete a file in `dir` or in a directory above it, up to the drive root.
fn check_admin_only(dir: string) -> Result[unit, string] {
    let script = "$ok = 'S-1-5-18', 'S-1-5-32-544', 'S-1-3-0', 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464'\n" +
        "$sid = [Security.Principal.SecurityIdentifier]\n" +
        "$bad = @()\n" +
        "$d = $env:CW_DIR.TrimEnd([char]92)\n" +
        "while ($d.Length -gt 3) {{\n" +
        "  $a = Get-Acl -LiteralPath $d\n" +
        "  if ($ok -notcontains $a.GetOwner($sid).Value) {{ $bad += $d + ' is owned by ' + $a.Owner }}\n" +
        "  foreach ($r in $a.GetAccessRules($true, $true, $sid)) {{ if ($r.AccessControlType -eq 'Allow' -and $ok -notcontains $r.IdentityReference.Value -and ([int]$r.FileSystemRights -band 0xD0046)) {{ $bad += $d + ' grants ' + $r.IdentityReference.Value + ' ' + $r.FileSystemRights }} }}\n" +
        "  $d = [IO.Path]::GetDirectoryName($d)\n" +
        "}}\n" +
        "if ($bad.Count) {{ [Console]::Error.WriteLine($bad -join '; '); exit 1 }}\n"
    let out = common::run_ps(script, #{ "CW_DIR": Value::String(dir) }, 120)?
    if !out.success { return Err(common::failure("the access to " + dir, out)) }
    Ok(())
}

fn verify(facts: Value) -> Result[bool, string] {
    let inst = build_tools()?
    if !common::get_bool(inst, "isComplete") { return Err("the Build Tools instance is not complete") }
    if !has_package(inst, "Microsoft.VisualStudio.Workload.MSBuildTools") { return Err("the MSBuild workload is not installed") }
    if common::get_str(inst, "channelUri") != "https://aka.ms/vs/17/release/channel" { return Err("channelUri is " + common::get_str(inst, "channelUri")) }
    // The bootstrapper was kept, and no response file (product key) was
    // left behind.
    let kept = fs::glob("C:\\Program Files\\config-weave\\visual_studio\\*\\vs_buildtools.exe")?
    if kept.is_empty() { return Err("the bootstrapper was not kept") }
    // It ran from a directory only administrators can write to.
    for f in kept { check_admin_only(path::parent(f))? }
    if fs::exists("C:\\ProgramData\\config-weave\\visual_studio") { return Err("the bootstrapper was also written under ProgramData") }
    if !fs::glob("C:\\Program Files\\config-weave\\visual_studio\\response-*")?.is_empty() { return Err("a response directory was left behind") }
    if !fs::glob("C:\\Program Files\\config-weave\\visual_studio\\*\\*.part")?.is_empty() { return Err("a partial download was left behind") }
    Ok(true)
}
