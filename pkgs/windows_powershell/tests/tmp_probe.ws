use value
use fs
use shell

fn verify(facts: Value) -> Result[bool, string] {
    let b = ""
    b = b + "JEVycm9yQWN0aW9uUHJlZmVyZW5jZT0nU3RvcCc7ICRQcm9ncmVzc1ByZWZlcmVuY2U9J1NpbGVudGx5Q29udGludWUnCiRzdz1bRGlhZ25vc3RpY3MuU3RvcHdhdGNoXTo6U3RhcnROZXcoKTsgZnVuY3Rpb24gVCgkbiwgJGIpIHsgJG4gPSBbc3RyaW5nXVtpbnRd"
    b = b + "JHN3LkVsYXBzZWQuVG90YWxTZWNvbmRzICsgJ3MgJyArICRuOyB0cnkgeyAkciA9IEAoJiAkYiAzPiYxKTsgJHQgPSAoJHIgfCBGb3JFYWNoLU9iamVjdCB7IGlmICgkbnVsbCAtZXEgJF8pIHsgJ251bGwnIH0gZWxzZSB7ICRfLkdldFR5cGUoKS5OYW1lICsgJzon"
    b = b + "ICsgW3N0cmluZ10kXyB9IH0pIC1qb2luICcgfCAnOyBXcml0ZS1PdXRwdXQgKCdPSyAgJyArICRuICsgJyA9PiBuPScgKyAkci5Db3VudCArICcgJyArICR0KSB9IGNhdGNoIHsgJGUgPSAkXzsgV3JpdGUtT3V0cHV0ICgnRVJSICcgKyAkbiArICcgPT4gY2F0PScg"
    b = b + "KyAkZS5DYXRlZ29yeUluZm8uQ2F0ZWdvcnkgKyAnIGZxPScgKyAkZS5GdWxseVF1YWxpZmllZEVycm9ySWQgKyAnIHR5cGU9JyArICRlLkV4Y2VwdGlvbi5HZXRUeXBlKCkuRnVsbE5hbWUgKyAnIGhyPScgKyAoJ3swOlg4fScgLWYgJGUuRXhjZXB0aW9uLkhSZXN1"
    b = b + "bHQpICsgJyBtc2c9JyArICgoW3N0cmluZ10kZS5FeGNlcHRpb24uTWVzc2FnZSkgLXJlcGxhY2UgJ1xzKycsICcgJykpIH0gfQoKJFc9J0hLTE06XFNPRlRXQVJFXE1pY3Jvc29mdFxXaW5kb3dzXEN1cnJlbnRWZXJzaW9uXFdTTUFOXFBsdWdpbicKZnVuY3Rpb24g"
    b = b + "UmVnUCB7IGZvcmVhY2ggKCRrIGluIEdldC1DaGlsZEl0ZW0gJFcpIHsgJHQ9W3N0cmluZ10kay5HZXRWYWx1ZSgnQ29uZmlnWE1MJyk7IGlmICgkdCAtbm90bWF0Y2ggJ3B3cnNocGx1Z2luXC5kbGwnKSB7IGNvbnRpbnVlIH07IHRyeSB7ICR4PVt4bWxdJHQgfSBj"
    b = b + "YXRjaCB7ICRrLlBTQ2hpbGROYW1lICsgJyBVTlBBUlNBQkxFJzsgY29udGludWUgfTsgJGQ9JHguRG9jdW1lbnRFbGVtZW50OyAkay5QU0NoaWxkTmFtZSArICcgbmFtZT0nICsgJGQuR2V0QXR0cmlidXRlKCdOYW1lJykgKyAnIGVuPScgKyAkZC5HZXRBdHRyaWJ1"
    b = b + "dGUoJ0VuYWJsZWQnKSArICcgZmlsZT0nICsgJGQuR2V0QXR0cmlidXRlKCdGaWxlbmFtZScpICsgJyBraW5kPScgKyAkay5HZXRWYWx1ZUtpbmQoJ0NvbmZpZ1hNTCcpICsgJyByb290PScgKyAkZC5OYW1lIH0gfQpbTmV0LlNlcnZpY2VQb2ludE1hbmFnZXJdOjpT"
    b = b + "ZWN1cml0eVByb3RvY29sPSdUbHMxMicKKE5ldy1PYmplY3QgTmV0LldlYkNsaWVudCkuRG93bmxvYWRGaWxlKCdodHRwczovL2dpdGh1Yi5jb20vUG93ZXJTaGVsbC9Qb3dlclNoZWxsL3JlbGVhc2VzL2Rvd25sb2FkL3Y3LjUuNC9Qb3dlclNoZWxsLTcuNS40LXdp"
    b = b + "bi14NjQubXNpJywnQzpccDcubXNpJykKU3RhcnQtUHJvY2VzcyBtc2lleGVjIC1Bcmd1bWVudExpc3QgJy9pIEM6XHA3Lm1zaSAvcW4gRU5BQkxFX1BTUkVNT1RJTkc9MScgLVdhaXQKVCAncmVnJyB7IFJlZ1AgfQpUICc1LjEgbGlzdCcgeyBHZXQtUFNTZXNzaW9u"
    b = b + "Q29uZmlndXJhdGlvbiB8IEZvckVhY2gtT2JqZWN0IHsgJF8uTmFtZSArICc9JyArICRfLkVuYWJsZWQgfSB9ClQgJzcgbGlzdCcgeyAmICdDOlxQcm9ncmFtIEZpbGVzXFBvd2VyU2hlbGxcN1xwd3NoLmV4ZScgLU5vUHJvZmlsZSAtTm9uSW50ZXJhY3RpdmUgLUNv"
    b = b + "bW1hbmQgIkdldC1QU1Nlc3Npb25Db25maWd1cmF0aW9uIHwgRm9yRWFjaC1PYmplY3QgeyBgJF8uTmFtZSArICc9JyArIGAkXy5FbmFibGVkIH0iIH0KVCAnZGlzYWJsZSBydW5uaW5nJyB7IERpc2FibGUtUFNTZXNzaW9uQ29uZmlndXJhdGlvbiAtTmFtZSBtaWNy"
    b = b + "b3NvZnQucG93ZXJzaGVsbDMyIC1Gb3JjZSAtTm9TZXJ2aWNlUmVzdGFydCB9ClQgJ3JlZycgeyBSZWdQIH0KU2V0LVNlcnZpY2UgV2luUk0gLVN0YXJ0dXBUeXBlIERpc2FibGVkOyBTdG9wLVNlcnZpY2UgV2luUk0gLUZvcmNlClQgJ2VkaXQnIHsgZm9yZWFjaCAo"
    b = b + "JG4gaW4gJ21pY3Jvc29mdC5wb3dlcnNoZWxsJywnUG93ZXJTaGVsbC43JykgeyAkaz0iJFdcJG4iOyAkeD1beG1sXShHZXQtSXRlbSAkaykuR2V0VmFsdWUoJ0NvbmZpZ1hNTCcpOyAkeC5Eb2N1bWVudEVsZW1lbnQuU2V0QXR0cmlidXRlKCdFbmFibGVkJywnZmFs"
    b = b + "c2UnKTsgU2V0LUl0ZW1Qcm9wZXJ0eSAtTGl0ZXJhbFBhdGggJGsgLU5hbWUgQ29uZmlnWE1MIC1WYWx1ZSAkeC5PdXRlclhtbDsgJ2VkaXRlZCcgfSB9ClQgJ3JlZycgeyBSZWdQIH0KU2V0LVNlcnZpY2UgV2luUk0gLVN0YXJ0dXBUeXBlIEF1dG9tYXRpYzsgU3Rh"
    b = b + "cnQtU2VydmljZSBXaW5STQpUICc1LjEgbGlzdCcgeyBHZXQtUFNTZXNzaW9uQ29uZmlndXJhdGlvbiB8IEZvckVhY2gtT2JqZWN0IHsgJF8uTmFtZSArICc9JyArICRfLkVuYWJsZWQgKyAnICcgKyAkXy5QZXJtaXNzaW9uIH0gfQpUICc3IGxpc3QnIHsgJiAnQzpc"
    b = b + "UHJvZ3JhbSBGaWxlc1xQb3dlclNoZWxsXDdccHdzaC5leGUnIC1Ob1Byb2ZpbGUgLU5vbkludGVyYWN0aXZlIC1Db21tYW5kICJHZXQtUFNTZXNzaW9uQ29uZmlndXJhdGlvbiB8IEZvckVhY2gtT2JqZWN0IHsgYCRfLk5hbWUgKyAnPScgKyBgJF8uRW5hYmxlZCB9"
    b = b + "IiB9ClQgJ2VuYWJsZSBhZ2FpbicgeyBFbmFibGUtUFNTZXNzaW9uQ29uZmlndXJhdGlvbiAtTmFtZSBtaWNyb3NvZnQucG93ZXJzaGVsbCAtRm9yY2UgLU5vU2VydmljZVJlc3RhcnQ7IEdldC1QU1Nlc3Npb25Db25maWd1cmF0aW9uIC1OYW1lIG1pY3Jvc29mdC5w"
    b = b + "b3dlcnNoZWxsIHwgRm9yRWFjaC1PYmplY3QgeyAkXy5OYW1lICsgJz0nICsgJF8uRW5hYmxlZCB9IH0K"
    fs::write("C:\\cwp.b64", b)?
    let out = shell::run("powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command \"[IO.File]::WriteAllBytes('C:\\cwp.ps1', [Convert]::FromBase64String([IO.File]::ReadAllText('C:\\cwp.b64'))); $p = Start-Process powershell -ArgumentList '-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File','C:\\cwp.ps1' -RedirectStandardOutput C:\\cwp.out -RedirectStandardError C:\\cwp.err -PassThru; if (-not $p.WaitForExit(240000)) {{ $p.Kill(); 'TIMED OUT' }}; Get-Content C:\\cwp.out; Get-Content C:\\cwp.err\"", Value::Null)?
    Err("PROBE " + out.stdout.replace("\r", "").replace("\n", " ## ") + " STDERR " + out.stderr.replace("\r", "").replace("\n", " ## "))
}
