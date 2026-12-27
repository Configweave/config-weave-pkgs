use value
use shell

fn imported(id: string) -> Result[bool, string] {
    Ok(shell::bash("rpm -q gpg-pubkey-" + id + " >/dev/null 2>&1", Value::Null)?.success)
}

fn verify(facts: Value) -> Result[bool, string] {
    if imported("a60f2d20-6955b900")? { return Err("the replaced key should be gone from the rpm database") }
    if !imported("9d1ce8ed-6955b900")? { return Err("the key that stays in content should be in the rpm database") }
    if !imported("29409301-6955b900")? { return Err("the new key should be in the rpm database") }
    Ok(true)
}
