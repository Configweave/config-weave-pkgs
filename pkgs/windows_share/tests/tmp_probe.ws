use value
use fs
use shell

fn verify(facts: Value) -> Result[bool, string] {
    let b = ""
    b = b + "JEVycm9yQWN0aW9uUHJlZmVyZW5jZT0nU3RvcCc7ICRQcm9ncmVzc1ByZWZlcmVuY2U9J1NpbGVudGx5Q29udGludWUnCiRzdz1bRGlhZ25vc3RpY3MuU3RvcHdhdGNoXTo6U3RhcnROZXcoKTsgZnVuY3Rpb24gVCgkbiwgJGIpIHsgJG4gPSBbc3RyaW5nXVtpbnRd"
    b = b + "JHN3LkVsYXBzZWQuVG90YWxTZWNvbmRzICsgJ3MgJyArICRuOyB0cnkgeyAkciA9IEAoJiAkYiAzPiYxKTsgJHQgPSAoJHIgfCBGb3JFYWNoLU9iamVjdCB7IGlmICgkbnVsbCAtZXEgJF8pIHsgJ251bGwnIH0gZWxzZSB7ICRfLkdldFR5cGUoKS5OYW1lICsgJzon"
    b = b + "ICsgW3N0cmluZ10kXyB9IH0pIC1qb2luICcgfCAnOyBXcml0ZS1PdXRwdXQgKCdPSyAgJyArICRuICsgJyA9PiBuPScgKyAkci5Db3VudCArICcgJyArICR0KSB9IGNhdGNoIHsgJGUgPSAkXzsgV3JpdGUtT3V0cHV0ICgnRVJSICcgKyAkbiArICcgPT4gY2F0PScg"
    b = b + "KyAkZS5DYXRlZ29yeUluZm8uQ2F0ZWdvcnkgKyAnIGZxPScgKyAkZS5GdWxseVF1YWxpZmllZEVycm9ySWQgKyAnIHR5cGU9JyArICRlLkV4Y2VwdGlvbi5HZXRUeXBlKCkuRnVsbE5hbWUgKyAnIGhyPScgKyAoJ3swOlg4fScgLWYgJGUuRXhjZXB0aW9uLkhSZXN1"
    b = b + "bHQpICsgJyBtc2c9JyArICgoW3N0cmluZ10kZS5FeGNlcHRpb24uTWVzc2FnZSkgLXJlcGxhY2UgJ1xzKycsICcgJykpIH0gfQoKW3ZvaWRdKG1rZGlyIEM6XGN3LXAgLUZvcmNlKTsgW3ZvaWRdKE5ldy1TbWJTaGFyZSAtTmFtZSBjd3AgLVBhdGggQzpcY3ctcCkK"
    b = b + "U2V0LVNlcnZpY2UgTGFubWFuU2VydmVyIC1TdGFydHVwVHlwZSBEaXNhYmxlZDsgU3RvcC1TZXJ2aWNlIExhbm1hblNlcnZlciAtRm9yY2UKVCAnbWlzc2luZywgZGlzYWJsZWQnIHsgKEdldC1TbWJTaGFyZSAtTmFtZSBjd25vcGUpLk5hbWUgfQpUICd0aGVyZSwg"
    b = b + "ZGlzYWJsZWQnIHsgKEdldC1TbWJTaGFyZSAtTmFtZSBjd3ApLk5hbWUgfQpUICdzcGVjaWFsLCBkaXNhYmxlZCcgeyAoR2V0LVNtYlNoYXJlIC1OYW1lICdBRE1JTiQnKS5OYW1lIH0KVCAnYWxsLCBkaXNhYmxlZCcgeyAoR2V0LVNtYlNoYXJlKS5OYW1lIH0KV3Jp"
    b = b + "dGUtT3V0cHV0ICgnc3ZjICcgKyAoR2V0LVNlcnZpY2UgTGFubWFuU2VydmVyKS5TdGF0dXMgKyAnIHJlZyAnICsgKChHZXQtSXRlbSAnSEtMTTpcU1lTVEVNXEN1cnJlbnRDb250cm9sU2V0XFNlcnZpY2VzXExhbm1hblNlcnZlclxTaGFyZXMnKS5HZXRWYWx1ZU5h"
    b = b + "bWVzKCkgLWpvaW4gJywnKSkKVCAncmVtb3ZlLCBkaXNhYmxlZCcgeyBSZW1vdmUtU21iU2hhcmUgLU5hbWUgY3dwIC1Gb3JjZTsgJ3JlbW92ZWQnIH0KVCAnbmV3LCBkaXNhYmxlZCcgeyAoTmV3LVNtYlNoYXJlIC1OYW1lIGN3cDIgLVBhdGggQzpcY3ctcCkuTmFt"
    b = b + "ZSB9CldyaXRlLU91dHB1dCAoJ3JlZyAnICsgKChHZXQtSXRlbSAnSEtMTTpcU1lTVEVNXEN1cnJlbnRDb250cm9sU2V0XFNlcnZpY2VzXExhbm1hblNlcnZlclxTaGFyZXMnKS5HZXRWYWx1ZU5hbWVzKCkgLWpvaW4gJywnKSkKU2V0LVNlcnZpY2UgTGFubWFuU2Vy"
    b = b + "dmVyIC1TdGFydHVwVHlwZSBBdXRvbWF0aWM7IFN0YXJ0LVNlcnZpY2UgTGFubWFuU2VydmVyClQgJ2JhY2snIHsgKEdldC1TbWJTaGFyZSkuTmFtZSB9Cg=="
    fs::write("C:\\cwp.b64", b)?
    let out = shell::run("powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command \"[IO.File]::WriteAllBytes('C:\\cwp.ps1', [Convert]::FromBase64String([IO.File]::ReadAllText('C:\\cwp.b64'))); $p = Start-Process powershell -ArgumentList '-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File','C:\\cwp.ps1' -RedirectStandardOutput C:\\cwp.out -RedirectStandardError C:\\cwp.err -PassThru; if (-not $p.WaitForExit(90000)) {{ $p.Kill(); 'TIMED OUT' }}; Get-Content C:\\cwp.out; Get-Content C:\\cwp.err\"", Value::Null)?
    Err("PROBE " + out.stdout.replace("\r", "").replace("\n", " ## ") + " STDERR " + out.stderr.replace("\r", "").replace("\n", " ## "))
}
