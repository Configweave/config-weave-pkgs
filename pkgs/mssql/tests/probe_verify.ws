use value
use fs

fn verify(facts: Value) -> Result[bool, string] {
    Err(fs::read("/tmp/result")?.replace("\n", " ; "))
}
