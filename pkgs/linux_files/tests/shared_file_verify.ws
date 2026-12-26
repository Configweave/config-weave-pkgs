use value
use fs

// one_file_many_edits: the order of the edits is free, so each one is looked
// for on its own.
fn verify(facts: Value) -> Result[bool, string] {
    let text = fs::read("/tmp/cw-shared/app.conf")?
    let lines = text.split("\n")
    for want in ["keep", "mode=new", "line1", "line2", "line3", "line4", "line5", "line6"] {
        let n = lines.filter(|l| l == want).len()
        if n != 1 { return Err("'" + want + "' is in the file " + str(n) + " times:\n" + text) }
    }
    for gone in ["drop", "mode=old"] {
        if lines.contains(gone) { return Err("'" + gone + "' is still in the file:\n" + text) }
    }
    for block in ["# BEGIN a\na1\na2\n# END a\n", "# BEGIN b\nb1\n# END b\n"] {
        if !text.contains(block) { return Err("a block is missing:\n" + text) }
    }
    // 8 lines, 2 blocks of 4 and 3 lines, and the empty part after the last newline
    if lines.len() != 16 { return Err("the file has lines that no step wrote:\n" + text) }
    if !fs::glob("/tmp/cw-shared/.*.cw-tmp")?.is_empty() { return Err("a temp file was left behind") }
    Ok(true)
}
