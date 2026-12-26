use value
use log
use common

// Server roles and user-defined database roles. The two differ only in their
// catalog views, their DDL keywords and the database the batch runs in, so
// both resources call this module with `server` set or not.

fn principals(server: bool) -> string { if server { "sys.server_principals" } else { "sys.database_principals" } }
fn role_members(server: bool) -> string { if server { "sys.server_role_members" } else { "sys.database_role_members" } }
fn keyword(server: bool) -> string { if server { "SERVER ROLE" } else { "ROLE" } }

// The database the role lives in: `master` for a server role.
fn home(params: Value, server: bool) -> Result[string, string] {
    if server { return Ok("master") }
    common::require(params, "database")
}

fn exists_cond(server: bool, name: string) -> string {
    "EXISTS (SELECT 1 FROM " + principals(server) + " WHERE type = 'R' AND name = " + common::tsql_lit(name) + ")"
}

fn member_cond(server: bool, role: string, member: string) -> string {
    "EXISTS (SELECT 1 FROM " + role_members(server) + " rm " +
        "JOIN " + principals(server) + " r ON r.principal_id = rm.role_principal_id AND r.name = " + common::tsql_lit(role) + " " +
        "JOIN " + principals(server) + " m ON m.principal_id = rm.member_principal_id AND m.name = " + common::tsql_lit(member) + ")"
}

fn owner_cond(server: bool, name: string, owner: string) -> string {
    "EXISTS (SELECT 1 FROM " + principals(server) + " r JOIN " + principals(server) + " o ON o.principal_id = r.owning_principal_id " +
        "WHERE r.type = 'R' AND r.name = " + common::tsql_lit(name) + " AND o.name = " + common::tsql_lit(owner) + ")"
}

// A drift name goes into a T-SQL literal and is read back split at spaces.
fn label(s: string) -> string { s.replace(" ", "_").replace("'", "''") }

fn check(params: Value, server: bool) -> Result[CheckResult, string] {
    let name = common::require(params, "name")?
    let present = common::want_present(params)?
    let db = home(params, server)?
    // The database may be created by an earlier step that has not run yet.
    if !common::db_exists(params, db)? {
        if present { return Ok(CheckResult::NotConfigured) }
        return Ok(CheckResult::AlreadyConfigured)
    }
    let checks = []
    if present {
        let owner = common::param_str(params, "owner", "")
        if owner != "" { checks.push(["owner", owner_cond(server, name, owner)]) }
        for m in common::csv(common::param_str(params, "members", "")) {
            checks.push(["member:" + label(m), member_cond(server, name, m)])
        }
    }
    let from = "FROM " + principals(server) + " p WHERE p.type = 'R' AND p.name = " + common::tsql_lit(name)
    let Some(d) = common::drift_in(params, db, from, checks)? else {
        if present { return Ok(CheckResult::NotConfigured) }
        return Ok(CheckResult::AlreadyConfigured)
    }
    if !present { return Ok(CheckResult::NotConfigured) }
    if d.is_empty() { return Ok(CheckResult::AlreadyConfigured) }
    log::info("role '" + name + "' differs in: " + d.join(", "))
    Ok(CheckResult::NotConfigured)
}

fn apply(params: Value, server: bool) -> Result[ApplyResult, string] {
    let name = common::require(params, "name")?
    let id = common::tsql_id(name)
    let kw = keyword(server)
    let present = common::want_present(params)?
    let db = home(params, server)?
    if !common::db_exists(params, db)? {
        if present { return Err("database '" + db + "' does not exist; create it with mssql.database in an earlier step") }
        return Ok(ApplyResult::Success)
    }
    let use_db = "USE " + common::tsql_id(db) + "; "
    if !present {
        // Only an empty role can be dropped. One transaction, so a role that
        // cannot be dropped (it owns a schema, or is fixed) keeps its members.
        common::run_exec(params, use_db + "SET XACT_ABORT ON; IF " + exists_cond(server, name) + " BEGIN " +
            "DECLARE @sql nvarchar(max) = N''; " +
            "SELECT @sql += N'ALTER " + kw + " ' + QUOTENAME(r.name) + N' DROP MEMBER ' + QUOTENAME(m.name) + N'; ' " +
            "FROM " + role_members(server) + " rm " +
            "JOIN " + principals(server) + " r ON r.principal_id = rm.role_principal_id " +
            "JOIN " + principals(server) + " m ON m.principal_id = rm.member_principal_id " +
            "WHERE r.name = " + common::tsql_lit(name) + "; " +
            "BEGIN TRANSACTION; EXEC sys.sp_executesql @sql; DROP " + kw + " " + id + "; COMMIT; END;")?
        return Ok(ApplyResult::Success)
    }
    let create = "IF NOT " + exists_cond(server, name) + " CREATE " + kw + " " + id + "; "
    let owner = common::param_str(params, "owner", "")
    let owner_stmt = if owner != "" {
        "IF NOT " + owner_cond(server, name, owner) + " ALTER AUTHORIZATION ON " + kw + "::" + id + " TO " + common::tsql_id(owner) + "; "
    } else { "" }
    let member_adds = common::csv(common::param_str(params, "members", "")).fold("", |acc, m|
        acc + "IF NOT " + member_cond(server, name, m) + " ALTER " + kw + " " + id + " ADD MEMBER " + common::tsql_id(m) + "; ")
    common::run_exec(params, use_db + create + owner_stmt + member_adds)?
    Ok(ApplyResult::Success)
}
