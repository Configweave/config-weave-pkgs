use value
use log
use common

// What the permissions are on, from `scope` and the params that name it.
struct Securable {
    server: bool,
    db: string,       // the database the batches run in
    kind: string,     // class_desc of sys.fn_builtin_permissions
    class: string,    // class of sys.server_permissions / sys.database_permissions
    major: string,    // T-SQL expression for major_id, NULL when it is missing
    on: string,       // ON clause of GRANT, DENY and REVOKE
    label: string,
}

fn securable(params: Value) -> Result[Securable, string] {
    let scope = common::require(params, "scope")?
    let db = common::param_str(params, "database", "")
    let schema = common::param_str(params, "schema", "")
    let object = common::param_str(params, "object", "")
    // A name that the scope does not use would otherwise widen the grant
    // without a word, e.g. `object` with scope = :schema.
    if object != "" && scope != "object" { return Err("'object' is only for scope = :object, not :" + scope) }
    if schema != "" && scope != "object" && scope != "schema" { return Err("'schema' is only for scope = :schema or :object, not :" + scope) }
    if scope == "server" {
        if db != "" { return Err("'database' is not for scope = :server") }
        return Ok(Securable { server: true, db: "master", kind: "SERVER", class: "100", major: "0", on: "", label: "the server" })
    }
    if db == "" { return Err("scope = :" + scope + " needs 'database'") }
    if scope == "database" {
        return Ok(Securable { server: false, db: db, kind: "DATABASE", class: "0", major: "0", on: "", label: "database '" + db + "'" })
    }
    if scope == "schema" {
        if schema == "" { return Err("scope = :schema needs 'schema'") }
        return Ok(Securable {
            server: false, db: db, kind: "SCHEMA", class: "3",
            major: "(SELECT s.schema_id FROM sys.schemas s WHERE s.name = " + common::tsql_lit(schema) + ")",
            on: " ON SCHEMA::" + common::tsql_id(schema),
            label: "schema '" + schema + "' in '" + db + "'"
        })
    }
    if scope == "object" {
        if object == "" { return Err("scope = :object needs 'object'") }
        let s = if schema != "" { schema } else { "dbo" }
        return Ok(Securable {
            server: false, db: db, kind: "OBJECT", class: "1",
            major: "(SELECT o.object_id FROM sys.all_objects o JOIN sys.schemas s ON s.schema_id = o.schema_id " +
                "WHERE s.name = " + common::tsql_lit(s) + " AND o.name = " + common::tsql_lit(object) + ")",
            on: " ON OBJECT::" + common::tsql_id(s) + "." + common::tsql_id(object),
            label: "object '" + s + "." + object + "' in '" + db + "'"
        })
    }
    Err("invalid 'scope' value '" + scope + "' (expected :server, :database, :schema or :object)")
}

fn principals(sec: Securable) -> string { if sec.server { "sys.server_principals" } else { "sys.database_principals" } }

// The permission names in upper case. They are spliced into T-SQL as bare
// words, so each must be one that this server knows for the securable.
fn permissions(params: Value, sec: Securable) -> Result[List[string], string] {
    let out = []
    for p in common::csv(common::require(params, "permissions")?) {
        let name = p.to_upper()
        if !common::only_chars(name, " ") { return Err("invalid permission '" + p + "'") }
        if !out.contains(name) { out.push(name) }
    }
    if out.is_empty() { return Err("'permissions' names no permission") }
    let unknown = out.map(|p| "SELECT N'" + p + "' AS n WHERE NOT EXISTS (SELECT 1 FROM sys.fn_builtin_permissions(N'" + sec.kind +
        "') b WHERE b.permission_name = N'" + p + "')").join(" UNION ALL ")
    let bad = common::run_scalar(params, "SELECT TOP (1) n FROM (" + unknown + ") u;")?
    if bad != "" { return Err("'" + bad + "' is not a permission on " + sec.label + " in this version of SQL Server") }
    Ok(out)
}

// The catalog states (D = deny, G = grant, W = grant with grant option) of
// the wanted entry, and of those that contradict it, as a T-SQL list.
// wanted is "" for ensure = :absent.
fn states(params: Value) -> Result[List[string], string] {
    let s = common::param_str(params, "state", "grant")
    if !common::want_present(params)? { return Ok(["", "'D','G','W'"]) }
    if s == "grant" { return Ok(["G", "'D','W'"]) }
    if s == "grant_with_grant_option" { return Ok(["W", "'D'"]) }
    if s == "deny" { return Ok(["D", "'G','W'"]) }
    Err("invalid 'state' value '" + s + "' (expected :grant, :grant_with_grant_option or :deny)")
}

// Permission entries on the securable itself, as alias p. minor_id is a column.
fn entries(sec: Securable) -> string {
    (if sec.server { "sys.server_permissions" } else { "sys.database_permissions" }) +
        " p WHERE p.class = " + sec.class + " AND p.major_id = " + sec.major
}

// The same for the principal of the step and one permission.
fn own_entries(sec: Securable, principal: string, perm: string) -> string {
    entries(sec) + " AND p.minor_id = 0 AND p.permission_name = N'" + perm + "' AND p.grantee_principal_id = " +
        "(SELECT g.principal_id FROM " + principals(sec) + " g WHERE g.name = " + common::tsql_lit(principal) + ")"
}

// The permissions that differ, None when the principal or the securable is missing.
fn current(params: Value, sec: Securable, principal: string, perms: List[string], st: List[string]) -> Result[Option[List[string]], string] {
    if !common::db_exists(params, sec.db)? { return Ok(None) }
    let checks = []
    for p in perms {
        let own = own_entries(sec, principal, p)
        let clean = "NOT EXISTS (SELECT 1 FROM " + own + " AND p.state IN (" + st[1] + "))"
        let cond = if st[0] == "" { clean } else { clean + " AND EXISTS (SELECT 1 FROM " + own + " AND p.state = '" + st[0] + "')" }
        checks.push([p.replace(" ", "_"), cond])
    }
    let from = "FROM " + principals(sec) + " g WHERE g.name = " + common::tsql_lit(principal) + " AND " + sec.major + " IS NOT NULL"
    common::drift_in(params, sec.db, from, checks)
}

// Taking away a grant option also takes away what the principal granted with
// it (SQL Server insists on CASCADE), so that needs `cascade`.
fn check_dependents(params: Value, sec: Securable, principal: string, perms: List[string], st: List[string]) -> Result[unit, string] {
    if common::param_bool(params, "cascade", false) || !st[1].contains("W") { return Ok(()) }
    let queries = perms.map(|perm|
        "SELECT N'" + perm + "' AS perm, d.name AS grantee FROM " + principals(sec) + " d WHERE " +
            "EXISTS (SELECT 1 FROM " + own_entries(sec, principal, perm) + " AND p.state = 'W') AND " +
            "EXISTS (SELECT 1 FROM " + entries(sec) + " AND p.permission_name = N'" + perm + "' AND p.grantee_principal_id = d.principal_id " +
            "AND p.grantor_principal_id = (SELECT g.principal_id FROM " + principals(sec) + " g WHERE g.name = " + common::tsql_lit(principal) + "))")
    let r = common::run_scalar(params, "USE " + common::tsql_id(sec.db) + "; SELECT TOP (1) CONCAT(perm, N' to ''', grantee, N'''') FROM (" +
        queries.join(" UNION ALL ") + ") q;")?
    if r == "" { return Ok(()) }
    Err("'" + principal + "' holds a grant option on " + sec.label + " and used it to grant or deny " + r +
        ", which SQL Server revokes with it; set cascade = true to allow that")
}

fn check(params: Value) -> Result[CheckResult, string] {
    let sec = securable(params)?
    let principal = common::require(params, "principal")?
    let st = states(params)?
    let perms = permissions(params, sec)?
    let Some(d) = current(params, sec, principal, perms, st)? else {
        // Without the principal or the securable there is no permission. For
        // :present an earlier step may still create them.
        if st[0] == "" { return Ok(CheckResult::AlreadyConfigured) }
        return Ok(CheckResult::NotConfigured)
    }
    if d.is_empty() { return Ok(CheckResult::AlreadyConfigured) }
    check_dependents(params, sec, principal, perms, st)?
    log::info("permissions of '" + principal + "' on " + sec.label + " differ in: " + d.join(", "))
    Ok(CheckResult::NotConfigured)
}

fn apply(params: Value) -> Result[ApplyResult, string] {
    let sec = securable(params)?
    let principal = common::require(params, "principal")?
    let st = states(params)?
    let perms = permissions(params, sec)?
    let Some(d) = current(params, sec, principal, perms, st)? else {
        if st[0] == "" { return Ok(ApplyResult::Success) }
        if !common::db_exists(params, sec.db)? { return Err("database '" + sec.db + "' does not exist") }
        let found = common::run_scalar(params, "USE " + common::tsql_id(sec.db) + "; SELECT CASE WHEN EXISTS (SELECT 1 FROM " + principals(sec) +
            " WHERE name = " + common::tsql_lit(principal) + ") THEN '1' ELSE '0' END;")?
        if found == "1" { return Err(sec.label + " does not exist") }
        if sec.server { return Err("login or server role '" + principal + "' does not exist; create it in an earlier step") }
        return Err("user or role '" + principal + "' does not exist in database '" + sec.db + "'; create it in an earlier step")
    }
    if d.is_empty() { return Ok(ApplyResult::Success) }
    check_dependents(params, sec, principal, perms, st)?

    let drifted = perms.filter(|p| d.contains(p.replace(" ", "_")))
    let to = common::tsql_id(principal)
    // Each grantor has an entry of its own, and REVOKE takes away only that of
    // the grantor it names. A changed state is revoked first, because GRANT
    // and DENY leave the entries of other grantors and the grant option.
    let revokes = drifted.map(|p|
        "SELECT @sql += N'REVOKE " + p + "' + " + common::tsql_lit(sec.on + " FROM " + to + " CASCADE AS ") +
            " + QUOTENAME((SELECT r.name FROM " + principals(sec) + " r WHERE r.principal_id = p.grantor_principal_id)) + N'; ' " +
            "FROM " + own_entries(sec, principal, p) + " AND p.state IN (" + st[1] + "); ").join("")
    let list = drifted.join(", ")
    let option = if st[0] == "W" { " WITH GRANT OPTION" } else { "" }
    let verb = if st[0] == "D" { "DENY " } else { "GRANT " }
    let set = if st[0] == "" { "" } else { verb + list + sec.on + " TO " + to + option + "; " }
    // One transaction: nobody loses access between the REVOKE and the GRANT.
    common::run_exec(params, "USE " + common::tsql_id(sec.db) + "; SET XACT_ABORT ON; DECLARE @sql nvarchar(max) = N''; " + revokes +
        "BEGIN TRANSACTION; EXEC sys.sp_executesql @sql; " + set + "COMMIT;")?
    Ok(ApplyResult::Success)
}
