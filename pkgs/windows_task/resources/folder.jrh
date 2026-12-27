use value
use common
use scheduler

fn wanted(params: Value) -> Result[Value, string] {
    if common::param_str(params, "path", "") == "" { return Err("missing 'path' parameter") }
    let path = common::folder_path(params, "path")?
    if path == "\\" { return Err("'path' is the root of the task tree, which always exists") }
    Ok(Value::Map(#{ "path": Value::String(path) }))
}

fn check(params: Value) -> Result[CheckResult, string] {
    let want = wanted(params)?
    let path = common::get_str(want, "path")
    let found = common::ps("reading the task folder " + path, scheduler::tree() +
        "if ($null -ne (Get-CwFolder $spec.path)) {{ 'found' }}\n", want, "")? == "found"
    if found == common::want_present(params)? { return Ok(CheckResult::AlreadyConfigured) }
    Ok(CheckResult::NotConfigured)
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let want = wanted(params)?
    let path = common::get_str(want, "path")
    if common::want_present(params)? {
        common::ps("creating the task folder " + path, scheduler::tree() + "[void](New-CwFolder $spec.path)\n", want, "")?
        return Ok(ApplyResult::Success)
    }
    // Hidden tasks count: GetTasks(1) lists them too.
    common::ps("removing the task folder " + path, scheduler::tree() +
        "$folder = Get-CwFolder $spec.path\n" +
        "if ($null -ne $folder) {{\n" +
        "  $inside = @($folder.GetTasks(1) | ForEach-Object {{ $_.Name }}) + @($folder.GetFolders(0) | ForEach-Object {{ $_.Name + '\\' }})\n" +
        "  if ($inside.Count -gt 0) {{ throw ('the folder is not empty, it holds ' + ($inside -join ', ')) }}\n" +
        "  $cut = $spec.path.LastIndexOf('\\')\n" +
        "  $parent = $service.GetFolder($(if ($cut -eq 0) {{ '\\' }} else {{ $spec.path.Substring(0, $cut) }}))\n" +
        "  $parent.DeleteFolder($spec.path.Substring($cut + 1), 0)\n" +
        "}}\n", want, "")?
    Ok(ApplyResult::Success)
}
