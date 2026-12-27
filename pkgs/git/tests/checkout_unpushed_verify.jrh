use value
use fs

// checkout_removal_unpushed: work that is nowhere else is still there, and
// the checkouts without such work, or removed with force, are gone.
fn gone(p: string) -> Result[bool, string] {
    if fs::lexists(p) { return Err(p + " should have been removed") }
    Ok(true)
}

fn kept(p: string) -> Result[bool, string] {
    if !fs::lexists(p) { return Err(p + " should still exist") }
    Ok(true)
}

fn verify(facts: Value) -> Result[bool, string] {
    let b = "/srv/cw-co/unpushed"
    let refused = kept(b + "/commit/.git")? && kept(b + "/branch/.git")? &&
        kept(b + "/detached/.git")? && kept(b + "/stash/.git/refs/stash")? &&
        kept(b + "/ignored/.env")?
    let removed = gone(b + "/forced")? && gone(b + "/pushed")? &&
        gone(b + "/tag")? && gone(b + "/pinned")?
    let source = kept(b + "/origin.git/HEAD")?
    Ok(refused && removed && source)
}
