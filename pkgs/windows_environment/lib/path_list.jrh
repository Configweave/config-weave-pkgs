// The entries of a PATH value. Entries are only ever split at their
// separators and joined again, so the text of the entries that a step does
// not name comes back unchanged, except that appending fills a final empty entry.

// Splits at each ';' outside double quotes. With an unpaired quote there is
// no telling what it encloses, so each ';' separates.
fn split(raw: string) -> List[string] {
    let pieces = raw.split(";")
    if raw.split("\"").len() % 2 == 0 { return pieces }
    let out: List[string] = []
    let open = false
    for piece in pieces {
        if open {
            let last = out.pop().unwrap_or("")
            out.push(last + ";" + piece)
        } else {
            out.push(piece)
        }
        if piece.split("\"").len() % 2 == 0 { open = !open }
    }
    out
}

// The form in which two spellings of one directory are equal: any case,
// either slash, ignoring quotes, surrounding spaces and trailing backslashes.
// A %NAME% reference is compared as it is written.
fn canonical(entry: string) -> string {
    let e = entry.replace("\"", "").trim().replace("/", "\\").to_lower()
    while e.ends_with("\\") && !e.ends_with(":\\") { e = e.slice(0, e.len() - 1) }
    e
}

fn contains(raw: string, entry: string) -> bool {
    let want = canonical(entry)
    split(raw).any(|e| canonical(e) == want)
}

fn append(raw: string, entry: string) -> string {
    if raw == "" || raw.ends_with(";") { return raw + entry }
    raw + ";" + entry
}

fn remove(raw: string, entry: string) -> string {
    let want = canonical(entry)
    split(raw).filter(|e| canonical(e) != want).join(";")
}
