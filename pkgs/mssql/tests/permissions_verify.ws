use value
use shell

// Runs one query against the local engine as sa and returns its trimmed output.
fn q1(query: string) -> Result[string, string] {
    let out = shell::run("/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -C -h -1 -W -x -b -r 1", Value::Map(#{
        "stdin": Value::String("SET NOCOUNT ON;\n" + query + "\n"),
        "env": Value::Map(#{ "SQLCMDPASSWORD": Value::String("Str0ng!Passw0rd") })
    }))?
    if !out.success { return Err("sqlcmd failed: " + out.stderr.trim() + " " + out.stdout.trim()) }
    Ok(out.stdout.trim())
}

// Fails verify with a message naming the property that is wrong.
fn expect(what: string, got: string, want: string) -> Result[unit, string] {
    if got != want { return Err(what + ": expected '" + want + "', got '" + got + "'") }
    Ok(())
}

// A failed assertion fails verify with the property that was wrong.
fn verify(facts: Value) -> Result[bool, string] {
    assertions()?
    Ok(true)
}

// The entries of one principal on one securable class, sorted, as
// "PERMISSION=state" with D = deny, G = grant and W = grant with grant option.
fn entries(view: string, principal_view: string, principal: string, on: string) -> Result[string, string] {
    q1("SELECT ISNULL(STRING_AGG(CONCAT(p.permission_name COLLATE DATABASE_DEFAULT, '=', p.state COLLATE DATABASE_DEFAULT), ',') WITHIN GROUP (ORDER BY p.permission_name), '') " +
        "FROM " + view + " p JOIN " + principal_view + " g ON g.principal_id = p.grantee_principal_id WHERE g.name = N'" + principal + "' AND " + on + ";")
}

fn server_entries(principal: string) -> Result[string, string] {
    entries("sys.server_permissions", "sys.server_principals", principal, "p.class = 100 AND p.permission_name <> 'CONNECT SQL'")
}

fn db_entries(principal: string, on: string) -> Result[string, string] {
    entries("cw_perm.sys.database_permissions", "cw_perm.sys.database_principals", principal, on)
}

fn object_entries(principal: string, object: string) -> Result[string, string] {
    db_entries(principal, "p.class = 1 AND p.major_id = OBJECT_ID(N'cw_perm." + object + "')")
}

fn role(view: string, members: string, name: string) -> Result[string, string] {
    q1("SELECT CONCAT(o.name, '|', (SELECT STRING_AGG(m.name, ',') WITHIN GROUP (ORDER BY m.name) FROM " + members + " rm JOIN " + view + " m ON m.principal_id = rm.member_principal_id " +
        "WHERE rm.role_principal_id = r.principal_id)) FROM " + view + " r JOIN " + view + " o ON o.principal_id = r.owning_principal_id WHERE r.name = N'" + name + "';")
}

fn server_role(name: string) -> Result[string, string] { role("sys.server_principals", "sys.server_role_members", name) }
fn db_role(name: string) -> Result[string, string] { role("cw_perm.sys.database_principals", "cw_perm.sys.database_role_members", name) }

fn assertions() -> Result[unit, string] {
    expect("cw_srole", server_role("cw_srole")?, "sa|cw_login")?
    expect("cw_old_srole", server_role("cw_old_srole")?, "sa|cw_keep,cw_login")?
    expect("cw_drop_srole gone", server_role("cw_drop_srole")?, "")?
    expect("cw_srole permissions", server_entries("cw_srole")?, "VIEW ANY DEFINITION=G,VIEW SERVER STATE=G")?
    expect("cw_keep server permissions", server_entries("cw_keep")?, "ALTER TRACE=D")?

    let quoted = "cw o''brien]s role"
    expect("quoted role", db_role(quoted)?, "dbo|cw_login,cw_old_role")?
    expect("cw_old_role", db_role("cw_old_role")?, "dbo|cw_keep,cw_staff")?
    expect("cw_drop_role gone", db_role("cw_drop_role")?, "")?
    expect("cw_owning_role keeps its member", db_role("cw_owning_role")?, "dbo|cw_keep")?

    expect("database permissions", db_entries(quoted, "p.class = 0")?, "CREATE TABLE=G,VIEW DEFINITION=G")?
    expect("schema permissions", db_entries(quoted, "p.class = 3")?, "INSERT=G,SELECT=G")?
    expect("procedure permission", object_entries(quoted, "sales.close_day")?, "EXECUTE=W")?
    expect("quoted table permission", object_entries(quoted, "dbo.[o''dd]]name]")?, "SELECT=G")?
    expect("system object permission", entries("master.sys.database_permissions", "master.sys.database_principals", "public",
        "p.major_id = OBJECT_ID(N'master.sys.xp_fixeddrives')")?, "EXECUTE=D")?
    expect("cw_staff schema permissions", db_entries("cw_staff", "p.class = 3")?, "INSERT=D")?

    expect("cw_keep on t1", object_entries("cw_keep", "dbo.t1")?, "DELETE=G,INSERT=G,SELECT=D")?
    // SQL Server drops the column entries of the permission that is granted on
    // the whole table, and keeps those of other permissions.
    expect("cw_column on t1", object_entries("cw_column", "dbo.t1")?, "SELECT=G,UPDATE=D")?
    expect("cw_boss keeps the used grant option on t2", object_entries("cw_boss", "dbo.t2")?, "SELECT=W")?
    expect("cw_staff keeps its grant on t2", object_entries("cw_staff", "dbo.t2")?, "SELECT=G")?
    expect("cw_boss on t3", object_entries("cw_boss", "dbo.t3")?, "SELECT=G")?
    expect("cw_staff lost its grant on t3", object_entries("cw_staff", "dbo.t3")?, "")?
    expect("cw_multi on t4", object_entries("cw_multi", "dbo.t4")?, "")?
    expect("cw_boss and cw_boss2 keep t4", object_entries("cw_boss", "dbo.t4")? + object_entries("cw_boss2", "dbo.t4")?, "SELECT=WSELECT=W")?

    // What a member can do: read the schema through the role, but not insert
    // where it is denied itself.
    expect("cw_login on the server", q1("EXECUTE AS LOGIN = 'cw_login'; SELECT HAS_PERMS_BY_NAME(NULL, NULL, 'VIEW SERVER STATE');")?, "1")?
    expect("cw_login on sales.orders", q1("USE cw_perm; EXECUTE AS USER = 'cw_login'; SELECT CONCAT(HAS_PERMS_BY_NAME('sales.orders', 'OBJECT', 'SELECT'), HAS_PERMS_BY_NAME('sales.orders', 'OBJECT', 'INSERT'));")?, "11")?
    expect("cw_staff on sales.orders", q1("USE cw_perm; EXECUTE AS USER = 'cw_staff'; SELECT CONCAT(HAS_PERMS_BY_NAME('sales.orders', 'OBJECT', 'SELECT'), HAS_PERMS_BY_NAME('sales.orders', 'OBJECT', 'INSERT'));")?, "10")?
    Ok(())
}
