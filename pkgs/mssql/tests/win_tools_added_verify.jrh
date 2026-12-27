use value
use fs
use registry

fn verify(facts: Value) -> Result[bool, string] {
    if !fs::exists("C:\\Program Files\\sqlcmd\\sqlcmd.exe") { return Err("sqlcmd was not installed") }
    if registry::read("HKLM\\SOFTWARE\\Microsoft\\Microsoft SQL Server\\MSSQL16.CWTOOLS\\MSSQLServer", "LoginMode")?.is_some() {
        return Err("LoginMode was written although the engine could not be compared")
    }
    Ok(true)
}
