use value
use fs
use shell
use sys
use registry
use env
use service
use time
use http
use hash
use json
use path
use log

// Shared helpers for the mssql package: parameter access, quoting for the
// shells and for T-SQL, and the sqlcmd runner every T-SQL resource uses.

// --- parameters ---------------------------------------------------------------

fn param_str(params: Value, key: string, fallback: string) -> string {
    if let Some(v) = params.get(key) { if let Some(s) = v.as_string() { return s } }
    fallback
}

fn param_int(params: Value, key: string, fallback: int) -> int {
    if let Some(v) = params.get(key) { if let Some(i) = v.as_int() { return i } }
    fallback
}

fn param_bool(params: Value, key: string, fallback: bool) -> bool {
    if let Some(v) = params.get(key) { if let Some(b) = v.as_bool() { return b } }
    fallback
}

fn want_present(params: Value) -> Result[bool, string] {
    let e = param_str(params, "ensure", "present")
    if e == "present" { return Ok(true) }
    if e == "absent" { return Ok(false) }
    Err("invalid 'ensure' value '" + e + "' (expected :present or :absent)")
}

fn require(params: Value, key: string) -> Result[string, string] {
    let v = param_str(params, key, "")
    if v == "" { return Err("missing '" + key + "' parameter") }
    Ok(v)
}

fn csv(s: string) -> List[string] {
    let out = []
    for part in s.split(",") {
        let t = part.trim()
        if t != "" { out.push(t) }
    }
    out
}

// --- quoting ------------------------------------------------------------------

// POSIX single quoting. Valid for `shell::bash` and for `shell::run`, whose
// shell-words splitter follows the same rules on every platform.
fn q(s: string) -> string { "'" + s.replace("'", "'\\''") + "'" }

// PowerShell single-quoted literal. PowerShell also treats the curly single
// quotes U+2018 to U+201B as quote characters, so they are doubled too.
fn ps_q(s: string) -> string {
    "'" + s.replace("'", "''").replace("‘", "‘‘").replace("’", "’’").replace("‚", "‚‚").replace("‛", "‛‛") + "'"
}

// T-SQL Unicode string literal and bracket-quoted identifier.
fn tsql_lit(s: string) -> string { "N'" + s.replace("'", "''") + "'" }
fn tsql_id(s: string) -> string { "[" + s.replace("]", "]]") + "]" }
fn tsql_bool(b: bool) -> string { if b { "1" } else { "0" } }

// --- validation ---------------------------------------------------------------

fn only_chars(s: string, extra: string) -> bool {
    for c in s.chars() {
        let ok = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || extra.contains(str(c))
        if !ok { return false }
    }
    true
}

// A collation name is spliced into T-SQL and mssql-conf as a bare word.
fn check_collation(c: string) -> Result[unit, string] {
    if c != "" && !only_chars(c, "_") {
        return Err("invalid collation '" + c + "' (letters, digits and _ only)")
    }
    Ok(())
}

// An instance name becomes part of a registry path, a service name and a
// PowerShell argument.
fn check_instance(name: string) -> Result[unit, string] {
    if name != "" && !only_chars(name, "_$") {
        return Err("invalid instance name '" + name + "' (letters, digits, _ and $ only)")
    }
    Ok(())
}

fn no_newlines(key: string, v: string) -> Result[unit, string] {
    if v.contains("\n") || v.contains("\r") { return Err("'" + key + "' must not contain a line break") }
    Ok(())
}

// --- errors -------------------------------------------------------------------

// The useful text of a failed command: stderr, else stdout, plus the code.
fn cmd_error(what: string, out: CmdOutput) -> string {
    let detail = if out.stderr.trim() != "" { out.stderr.trim() } else { out.stdout.trim() }
    what + " failed (exit " + str(out.code) + "): " + detail
}

// --- sqlcmd -------------------------------------------------------------------

fn sqlcmd_bin() -> string {
    if sys::family() == "windows" {
        if fs::exists("C:\\Program Files\\sqlcmd\\sqlcmd.exe") { return "C:\\Program Files\\sqlcmd\\sqlcmd.exe" }
        for v in ["170", "160", "150", "130"] {
            let p = "C:\\Program Files\\Microsoft SQL Server\\Client SDK\\ODBC\\" + v + "\\Tools\\Binn\\SQLCMD.EXE"
            if fs::exists(p) { return p }
        }
        return "sqlcmd"
    }
    if fs::exists("/opt/mssql-tools18/bin/sqlcmd") { return "/opt/mssql-tools18/bin/sqlcmd" }
    if fs::exists("/opt/mssql-tools/bin/sqlcmd") { return "/opt/mssql-tools/bin/sqlcmd" }
    "sqlcmd"
}

fn sqlcmd_target(params: Value) -> string {
    let server = param_str(params, "server", "")
    let inst = param_str(params, "instance", "")
    let base = if server != "" { server } else if sys::family() == "windows" { "(local)" } else { "localhost" }
    if inst != "" && inst != "MSSQLSERVER" { base + "\\" + inst } else { base }
}

// Whether `server` (host[\instance][,port]) names this machine.
fn is_local_server(server: string) -> bool {
    let host = server.split("\\").get(0).unwrap_or("").split(",").get(0).unwrap_or("").trim().to_lower()
    host == "" || host == "localhost" || host == "." || host == "(local)" || host == "127.0.0.1" || host == env::hostname().to_lower()
}

// is_local_server for anything sqlcmd -S takes: with a protocol prefix, as a
// pipe path (\\host\pipe\...), or as this machine's name with its domain.
fn connects_locally(server: string) -> bool {
    let s = server.trim().to_lower()
    for p in ["admin:", "tcp:", "np:", "lpc:"] {
        if s.starts_with(p) { s = s.slice(p.len(), s.len()).trim() }
    }
    if s.starts_with("\\\\") { s = s.slice(2, s.len()) }
    if is_local_server(s) || s == "::1" { return true }
    if sys::family() != "windows" { return false }
    let host = s.split("\\").get(0).unwrap_or("").split(",").get(0).unwrap_or("").trim()
    let own = env::hostname().to_lower() + "."
    if !host.starts_with(own) { return false }
    let Ok(Some(domain)) = registry::read("HKLM\\SYSTEM\\CurrentControlSet\\Services\\Tcpip\\Parameters", "Domain") else { return false }
    host == own + domain.as_string().unwrap_or("").to_lower()
}

// Runs a T-SQL batch. The batch goes to sqlcmd on stdin and the SQL password
// through SQLCMDPASSWORD, so neither reaches the command line or the disk.
fn sqlcmd(params: Value, batch: string, scalar: bool) -> Result[string, string] {
    let user = param_str(params, "sql_user", "")
    let pw = param_str(params, "sql_password", "")
    let trusted = param_bool(params, "trust_server_certificate", connects_locally(param_str(params, "server", "")))
    // go-sqlcmd and the ODBC sqlcmd before 18 validate the certificate only
    // when -N asks for an encrypted connection; 18 always does.
    let trust = if trusted { " -C" } else { " -N" }
    let fmt_args = if scalar { " -h -1 -W" } else { "" }
    // Keep $(...) literal in Agent commands and passwords.
    let cmd = q(sqlcmd_bin()) + " -S " + q(sqlcmd_target(params)) + trust + " -x -l 30 -b -r 1" + fmt_args
    let stdin = Value::String("SET NOCOUNT ON;\n" + batch + "\n")
    let out = if user != "" {
        // sqlcmd prompts for a password it was not given, and would read the
        // batch from stdin as that password.
        if pw == "" { return Err("'sql_password' is required when 'sql_user' is set") }
        shell::run(cmd + " -U " + q(user), Value::Map(#{
            "stdin": stdin,
            "env": Value::Map(#{ "SQLCMDPASSWORD": Value::String(pw) })
        }))?
    } else {
        shell::run(cmd + " -E", Value::Map(#{ "stdin": stdin }))?
    }
    if !out.success {
        let e = cmd_error("sqlcmd", out)
        if !trusted && e.contains("certificate") {
            return Err(e + " (the server certificate is validated; 'trust_server_certificate = true' connects without that)")
        }
        return Err(e)
    }
    Ok(out.stdout)
}

fn run_scalar(params: Value, query: string) -> Result[string, string] {
    let out = sqlcmd(params, query, true)?
    Ok(out.trim())
}

fn run_exec(params: Value, batch: string) -> Result[unit, string] {
    sqlcmd(params, batch, false)?
    Ok(())
}

fn db_exists(params: Value, db: string) -> Result[bool, string] {
    Ok(run_scalar(params, "SELECT CASE WHEN DB_ID(" + tsql_lit(db) + ") IS NULL THEN '0' ELSE '1' END;")? == "1")
}

// Compares an object's properties server-side. `from_where` selects at most
// one row; each check is [name, condition]. Returns None when there is no row,
// otherwise the names of the checks whose condition is not true (a NULL
// comparison counts as drift).
fn drift(params: Value, from_where: string, checks: List[List[string]]) -> Result[Option[List[string]], string] {
    drift_in(params, "", from_where, checks)
}

// drift() run in the context of database `db` ("" = the login's default).
fn drift_in(params: Value, db: string, from_where: string, checks: List[List[string]]) -> Result[Option[List[string]], string] {
    let parts = checks.map(|c| "CASE WHEN " + c[1] + " THEN N'' ELSE N' " + c[0] + "' END")
    let sel = if parts.is_empty() { "N'ROW'" } else { "CONCAT(N'ROW', " + parts.join(", ") + ")" }
    let use_db = if db != "" { "USE " + tsql_id(db) + "; " } else { "" }
    let r = run_scalar(params, use_db + "SELECT TOP (1) " + sel + " " + from_where + ";")?
    if r == "" { return Ok(None) }
    let names = []
    for w in r.split(" ") {
        if w != "" && w != "ROW" { names.push(w) }
    }
    Ok(Some(names))
}

// --- Windows service plumbing --------------------------------------------------

fn win_service_name(inst: string) -> string {
    if inst == "" || inst == "MSSQLSERVER" { "MSSQLSERVER" } else { "MSSQL$" + inst }
}

fn win_agent_name(inst: string) -> string {
    if inst == "" || inst == "MSSQLSERVER" { "SQLSERVERAGENT" } else { "SQLAgent$" + inst }
}

// The instance id (e.g. MSSQL16.MSSQLSERVER) that names its registry hive,
// or "" when the instance is not installed.
fn win_instance_id(inst: string) -> Result[string, string] {
    win_component_id("SQL", inst)
}

// The id of one component of an instance, from the key setup registers it
// under: Instance Names\SQL for the engine (MSSQL15.X), OLAP for Analysis
// Services (MSAS15.X) and RS for Reporting Services (MSRS13.X, or SSRS for
// the 2017+ standalone server). "" when that component is not installed.
fn win_component_id(kind: string, inst: string) -> Result[string, string] {
    check_instance(inst)?
    let name = if inst == "" { "MSSQLSERVER" } else { inst }
    let key = "HKLM\\SOFTWARE\\Microsoft\\Microsoft SQL Server\\Instance Names\\" + kind
    if let Some(v) = registry::read(key, name)? {
        if let Some(s) = v.as_string() { return Ok(s) }
    }
    Ok("")
}

// Restarts the engine and waits for it. The SCM will not stop a service
// whose dependents are running (SQL Server Agent depends on the engine), so
// stop_dependents has the host stop the running dependents first, in the
// SCM's order, and start them again after the engine is back.
fn win_restart_engine(inst: string) -> Result[unit, string] {
    check_instance(inst)?
    let engine = win_service_name(inst)
    let opts = Value::Map(#{ "timeout": Value::Int(300), "stop_dependents": Value::Bool(true) })
    service::restart(engine, opts)?
    restart_done(engine)
}

// --- pending restarts -----------------------------------------------------------
//
// A setting that only a restart puts in use is written before the restart. If
// that restart fails, the setting is right at the next run and nothing would
// restart the service again. So restart_wanted leaves a mark before the
// setting is written, and restart_done removes it once the service is back.
// The mark names the process that ran at that time: while the service still
// runs in it, or is stopped, the restart is pending. A restart by anyone else
// puts the setting in use too, so a new process ends it.
//
// On Windows the mark also names the dependents (SQL Server Agent) that ran
// before the restart. It stays until they run again, also when the service
// has restarted: dependents_left names those that do not run yet, and
// restart_done starts them.

fn linux_restart_mark(svc: string) -> string { "/var/lib/config-weave/mssql/restart/" + svc }
fn win_restart_mark(svc: string) -> string { "HKLM\\SOFTWARE\\config-weave\\mssql\\restart\\" + svc }

// What tells one start of the service from the next, or "stopped".
fn service_run(svc: string) -> Result[string, string] {
    if sys::family() == "windows" {
        return ps("reading the process of " + svc,
            "$p = (Get-CimInstance Win32_Service -Filter " + ps_q("Name='" + svc + "'") + ").ProcessId\n" +
            "if ($p) {{ [string]$p + '@' + (Get-CimInstance Win32_Process -Filter ('ProcessId=' + $p)).CreationDate.ToFileTimeUtc() }} else {{ 'stopped' }}")
    }
    let out = shell::bash("systemctl show -p ActiveState -p InvocationID " + q(svc), Value::Null)?
    let state = ""
    let id = ""
    for line in out.stdout.split("\n") {
        if line.starts_with("ActiveState=") { state = line.slice(12, line.len()).trim() }
        if line.starts_with("InvocationID=") { id = line.slice(13, line.len()).trim() }
    }
    if state == "" || state == "inactive" || state == "failed" { return Ok("stopped") }
    Ok(id)
}

// One value of a service's mark, None when there is no mark.
fn restart_mark(svc: string, name: string) -> Result[Option[string], string] {
    if sys::family() == "windows" {
        let Some(v) = registry::read(win_restart_mark(svc), name)? else { return Ok(None) }
        return Ok(Some(v.as_string().unwrap_or("")))
    }
    if !fs::exists(linux_restart_mark(svc)) { return Ok(None) }
    Ok(Some(fs::read(linux_restart_mark(svc))?.trim()))
}

// The dependents that a mark names. No service name contains a slash.
fn marked_dependents(svc: string) -> Result[List[string], string] {
    Ok(restart_mark(svc, "dependents")?.unwrap_or("").split("/").filter(|d| d != ""))
}

// The dependents that ran before `svc` restarted and do not run now. Empty
// while the restart itself is pending, which brings them back. A mark whose
// dependents all run is over, so it is removed here: one that is stopped
// later by hand stays stopped.
fn dependents_left(svc: string) -> Result[List[string], string] {
    if sys::family() != "windows" || restart_mark(svc, "run")?.is_none() || restart_pending(svc)? { return Ok([]) }
    let left = []
    for d in marked_dependents(svc)? {
        // One that was uninstalled since has no status.
        if let Ok(state) = service::status(d) { if state != "running" { left.push(d) } }
    }
    if left.is_empty() {
        registry::delete_key(win_restart_mark(svc))?
    } else {
        log::info(left.join(", ") + " ran before " + svc + " restarted, and is not running")
    }
    Ok(left)
}

fn restart_pending(svc: string) -> Result[bool, string] {
    let Some(marked) = restart_mark(svc, "run")? else { return Ok(false) }
    let now = service_run(svc)?
    let pending = now == "stopped" || now == marked
    if pending { log::info(svc + " still has to restart to use its settings: an earlier restart failed") }
    Ok(pending)
}

// Call it before a setting is written that `svc` must restart for.
fn restart_wanted(svc: string) -> Result[unit, string] {
    let run = service_run(svc)?
    if sys::family() != "windows" {
        fs::mkdir(path::parent(linux_restart_mark(svc)))?
        return fs::write(linux_restart_mark(svc), run + "\n")
    }
    // The dependents to have back, with those an earlier restart left
    // stopped.
    let deps = marked_dependents(svc)?
    for d in service::dependents(svc)? {
        if !deps.contains(d) && service::status(d)? == "running" { deps.push(d) }
    }
    registry::write(win_restart_mark(svc), "dependents", Value::String(deps.join("/")), "sz")?
    registry::write(win_restart_mark(svc), "run", Value::String(run), "sz")
}

// Call it after `svc` restarted: starts the dependents that the restart, or
// an earlier one, left stopped, and removes the mark once they run.
fn restart_done(svc: string) -> Result[unit, string] {
    if restart_mark(svc, "run")?.is_none() { return Ok(()) }
    if sys::family() != "windows" { return fs::delete(linux_restart_mark(svc)) }
    for d in marked_dependents(svc)? {
        // One that was uninstalled since has no status.
        if let Ok(state) = service::status(d) {
            if state == "running" { continue }
            if let Err(e) = service::start_with(d, Value::Map(#{ "timeout": Value::Int(300) })) {
                return Err(d + " ran before " + svc + " restarted, and does not start again: " + e +
                    " (to leave it stopped, delete the registry key " + win_restart_mark(svc) + ")")
            }
        }
    }
    registry::delete_key(win_restart_mark(svc))
}

// Polls until the engine accepts a connection, for up to `secs` seconds.
fn wait_for_engine(params: Value, secs: int) -> Result[unit, string] {
    let start = time::instant()
    let last = ""
    loop {
        match run_scalar(params, "SELECT 1;") {
            Ok(_) => return Ok(()),
            Err(e) => last = e
        }
        if time::elapsed(start) > float(secs) { return Err("SQL Server did not accept connections within " + str(secs) + "s: " + last) }
        time::sleep(2000)
    }
}

// --- PowerShell -----------------------------------------------------------------

// Windows PowerShell 5.1 writes stdout in the OEM code page unless told
// otherwise, which mangles non-ASCII names; the wrapper reduces a terminating
// error to its message rather than the echoed source line.
fn ps_preamble() -> string {
    "$ErrorActionPreference = 'Stop'\n$ProgressPreference = 'SilentlyContinue'\n" +
        "try {{ [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false }} catch {{ }}\n"
}

// Runs `script` with `env` (secrets travel here, read as $env:NAME) and
// returns its trimmed stdout. `timeout` 0 = the host default.
fn ps_env(what: string, script: string, env: Map[string, Value], timeout: int) -> Result[string, string] {
    let opts = #{}
    if env.len() > 0 { opts.insert("env", Value::Map(env)) }
    if timeout > 0 { opts.insert("timeout", Value::Int(timeout)) }
    let body = ps_preamble() + "try {{\n" + script + "\nexit 0\n}} catch {{ [Console]::Error.WriteLine($_.Exception.Message); exit 1 }}"
    let out = shell::powershell(body, Value::Map(opts))?
    if !out.success { return Err(cmd_error(what, out)) }
    Ok(out.stdout.trim())
}

fn ps(what: string, script: string) -> Result[string, string] { ps_env(what, script, #{}, 0) }

// A script whose stdout is one JSON document.
fn ps_json(what: string, script: string, env: Map[string, Value]) -> Result[Value, string] {
    ps_json_text(what, ps_env(what, script, env, 0)?)
}

fn ps_json_text(what: string, text: string) -> Result[Value, string] {
    if text == "" { return Err(what + " printed nothing") }
    match json::parse(text) {
        Ok(v) => Ok(v),
        Err(e) => Err(what + " printed something that is not JSON (" + e + "): " + text)
    }
}

// --- downloads ----------------------------------------------------------------

// Downloads `url` to `dest`, retried up to three times and checked against
// `sha256` when one is given. http::download writes a .part file beside
// `dest` and renames it into place only once complete and verified.
fn download_verified(url: string, dest: string, sha256: string) -> Result[unit, string] {
    let opts = #{ "retries": Value::Int(3) }
    let want = sha256.trim()
    if want != "" { opts.insert("sha256", Value::String(want)) }
    log::info("downloading " + url)
    http::download(url, dest, Value::Map(opts))?
    Ok(())
}

// A local copy of an installer that may be given as a URL. Returns the path
// and whether it is a temporary download the caller deletes.
fn local_installer(src: string, name: string, sha256: string) -> Result[List[string], string] {
    if src.starts_with("http://") || src.starts_with("https://") {
        let dir = fs::temp_dir()?
        let f = path::join(dir, name)
        if let Err(e) = download_verified(src, f, sha256) {
            fs::delete_dir(dir).unwrap_or(())
            return Err(e)
        }
        return Ok([f, dir])
    }
    if !fs::exists(src) { return Err("installer '" + src + "' does not exist") }
    if sha256 != "" && hash::sha256_file(src)?.to_lower() != sha256.trim().to_lower() {
        return Err("installer '" + src + "' does not match its sha256")
    }
    Ok([src, ""])
}

// local_installer for a Microsoft installer that runs as administrator. A
// file from a URL is checked before it runs: against `sha256` (the value of
// the param named `sha_param`) when that is set, otherwise it must carry a
// valid Authenticode signature from Microsoft, which its published
// installers and any unchanged mirror copy of them do. A local file is only
// checked against `sha256`.
fn microsoft_installer(src: string, name: string, sha256: string, sha_param: string) -> Result[List[string], string] {
    let got = local_installer(src, name, sha256)?
    if got[1] == "" || sha256.trim() != "" { return Ok(got) }
    if let Err(e) = verify_microsoft_signature(got[0]) {
        fs::delete_dir(got[1]).unwrap_or(())
        return Err("not running the file from " + src + ": " + e + "; set '" + sha_param + "' to its SHA-256 to use it anyway")
    }
    Ok(got)
}

fn verify_microsoft_signature(file: string) -> Result[unit, string] {
    ps("checking its signature",
        "$s = Get-AuthenticodeSignature -LiteralPath " + ps_q(file) + "\n" +
        "if ($s.Status -ne 'Valid') {{ throw ('its Authenticode signature is ' + $s.Status) }}\n" +
        "if ($s.SignerCertificate.Subject -notmatch '(^|, )O=Microsoft Corporation(,|$)') {{ throw ('it is signed by ' + $s.SignerCertificate.Subject + ', not Microsoft') }}")?
    Ok(())
}
