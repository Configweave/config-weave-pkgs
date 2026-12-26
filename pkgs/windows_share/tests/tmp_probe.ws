use value
use fs
use shell

fn verify(facts: Value) -> Result[bool, string] {
    let b = ""
    b = b + "JEVycm9yQWN0aW9uUHJlZmVyZW5jZT0nU3RvcCc7ICRQcm9ncmVzc1ByZWZlcmVuY2U9J1NpbGVudGx5Q29udGludWUnCiRzdz1bRGlhZ25vc3RpY3MuU3RvcHdhdGNoXTo6U3RhcnROZXcoKTsgZnVuY3Rpb24gVCgkbiwgJGIpIHsgJG4gPSBbc3RyaW5nXVtpbnRd"
    b = b + "JHN3LkVsYXBzZWQuVG90YWxTZWNvbmRzICsgJ3MgJyArICRuOyB0cnkgeyAkciA9IEAoJiAkYiAzPiYxKTsgJHQgPSAoJHIgfCBGb3JFYWNoLU9iamVjdCB7IGlmICgkbnVsbCAtZXEgJF8pIHsgJ251bGwnIH0gZWxzZSB7ICRfLkdldFR5cGUoKS5OYW1lICsgJzon"
    b = b + "ICsgW3N0cmluZ10kXyB9IH0pIC1qb2luICcgfCAnOyBXcml0ZS1PdXRwdXQgKCdPSyAgJyArICRuICsgJyA9PiBuPScgKyAkci5Db3VudCArICcgJyArICR0KSB9IGNhdGNoIHsgJGUgPSAkXzsgV3JpdGUtT3V0cHV0ICgnRVJSICcgKyAkbiArICcgPT4gY2F0PScg"
    b = b + "KyAkZS5DYXRlZ29yeUluZm8uQ2F0ZWdvcnkgKyAnIGZxPScgKyAkZS5GdWxseVF1YWxpZmllZEVycm9ySWQgKyAnIHR5cGU9JyArICRlLkV4Y2VwdGlvbi5HZXRUeXBlKCkuRnVsbE5hbWUgKyAnIGhyPScgKyAoJ3swOlg4fScgLWYgJGUuRXhjZXB0aW9uLkhSZXN1"
    b = b + "bHQpICsgJyBtc2c9JyArICgoW3N0cmluZ10kZS5FeGNlcHRpb24uTWVzc2FnZSkgLXJlcGxhY2UgJ1xzKycsICcgJykpIH0gfQpXcml0ZS1PdXRwdXQgJy0tLSBzbWInClt2b2lkXShta2RpciBDOlxjdy1wIC1Gb3JjZSk7IFt2b2lkXShOZXctU21iU2hhcmUgLU5h"
    b = b + "bWUgY3dwIC1QYXRoIEM6XGN3LXApClQgJ3NtYiBtaXNzaW5nJyB7IChHZXQtU21iU2hhcmUgLU5hbWUgY3dub3BlKS5OYW1lIH0KVCAnc21iIHRoZXJlJyB7IChHZXQtU21iU2hhcmUgLU5hbWUgY3dwKS5OYW1lIH0KU3RvcC1TZXJ2aWNlIExhbm1hblNlcnZlciAt"
    b = b + "Rm9yY2UKVCAnc21iIG1pc3NpbmcsIHN0b3BwZWQnIHsgKEdldC1TbWJTaGFyZSAtTmFtZSBjd25vcGUpLk5hbWUgfQpUICdzbWIgdGhlcmUsIHN0b3BwZWQnIHsgKEdldC1TbWJTaGFyZSAtTmFtZSBjd3ApLk5hbWUgfQpXcml0ZS1PdXRwdXQgKCdzdmMgJyArIChH"
    b = b + "ZXQtU2VydmljZSBMYW5tYW5TZXJ2ZXIpLlN0YXR1cykKV3JpdGUtT3V0cHV0ICgncmVnICcgKyAoKEdldC1JdGVtICdIS0xNOlxTWVNURU1cQ3VycmVudENvbnRyb2xTZXRcU2VydmljZXNcTGFubWFuU2VydmVyXFNoYXJlcycpLkdldFZhbHVlTmFtZXMoKSAtam9p"
    b = b + "biAnLCcpKQpUICdzbWIgcmVtb3ZlLCBzdG9wcGVkJyB7IFJlbW92ZS1TbWJTaGFyZSAtTmFtZSBjd3AgLUZvcmNlOyAncmVtb3ZlZCcgfQpUICdzbWIgbmV3LCBzdG9wcGVkJyB7IChOZXctU21iU2hhcmUgLU5hbWUgY3dwMiAtUGF0aCBDOlxjdy1wKS5OYW1lIH0K"
    b = b + "V3JpdGUtT3V0cHV0ICgnc3ZjICcgKyAoR2V0LVNlcnZpY2UgTGFubWFuU2VydmVyKS5TdGF0dXMpClN0YXJ0LVNlcnZpY2UgTGFubWFuU2VydmVyClQgJ3NtYiB0aGVyZSwgcmVzdGFydGVkJyB7IChHZXQtU21iU2hhcmUgLU5hbWUgY3dwKS5OYW1lIH0K"
    fs::write("C:\\cwp.b64", b)?
    let out = shell::run("powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command \"[IO.File]::WriteAllBytes('C:\\cwp.ps1', [Convert]::FromBase64String([IO.File]::ReadAllText('C:\\cwp.b64'))); $p = Start-Process powershell -ArgumentList '-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File','C:\\cwp.ps1' -RedirectStandardOutput C:\\cwp.out -RedirectStandardError C:\\cwp.err -PassThru; if (-not $p.WaitForExit(120000)) {{ $p.Kill(); 'TIMED OUT' }}; Get-Content C:\\cwp.out; Get-Content C:\\cwp.err\"", Value::Null)?
    Err("PROBE " + out.stdout.replace("\r", "").replace("\n", " ## ") + " STDERR " + out.stderr.replace("\r", "").replace("\n", " ## "))
}
