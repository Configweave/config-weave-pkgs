use value
use shell
use scheduler
fn verify(facts: Value) -> Result[bool, string] {
    let out = shell::powershell("$ErrorActionPreference = 'Stop'\n" + scheduler::tree() + scheduler::accounts() + scheduler::lsa_type() + scheduler::definition() +
            "$t = $service.GetFolder('\\cwnew\\deep').GetTask('triggers').Definition\n" +
            "((CwTriggers $t).Split(\"`n\") | Where-Object {{ $_ -notmatch '^\\[\"[01]\"' }}) -replace '[\\[\\]\"]', '' -replace '2000-01-01T', '~' -join ' # '\n", Value::Null)?
    Err(out.stdout.trim() + " ## STDERR " + out.stderr.replace("\r", " ").replace("\n", " "))
}
