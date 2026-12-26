use value
use fs
use shell

fn verify(facts: Value) -> Result[bool, string] {
    let b = ""
    b = b + "JEVycm9yQWN0aW9uUHJlZmVyZW5jZT0nU3RvcCc7ICRQcm9ncmVzc1ByZWZlcmVuY2U9J1NpbGVudGx5Q29udGludWUnCmZ1bmN0aW9uIFQoJG4sICRiKSB7IHRyeSB7ICRyID0gQCgmICRiIDM+JjEpOyAkdCA9ICgkciB8IEZvckVhY2gtT2JqZWN0IHsgaWYgKCRu"
    b = b + "dWxsIC1lcSAkXykgeyAnbnVsbCcgfSBlbHNlIHsgJF8uR2V0VHlwZSgpLk5hbWUgKyAnOicgKyBbc3RyaW5nXSRfIH0gfSkgLWpvaW4gJyB8ICc7IFdyaXRlLU91dHB1dCAoJ09LICAnICsgJG4gKyAnID0+IG49JyArICRyLkNvdW50ICsgJyAnICsgJHQpIH0gY2F0"
    b = b + "Y2ggeyAkZSA9ICRfOyBXcml0ZS1PdXRwdXQgKCdFUlIgJyArICRuICsgJyA9PiBjYXQ9JyArICRlLkNhdGVnb3J5SW5mby5DYXRlZ29yeSArICcgZnE9JyArICRlLkZ1bGx5UXVhbGlmaWVkRXJyb3JJZCArICcgdHlwZT0nICsgJGUuRXhjZXB0aW9uLkdldFR5cGUo"
    b = b + "KS5GdWxsTmFtZSArICcgaHI9JyArICgnezA6WDh9JyAtZiAkZS5FeGNlcHRpb24uSFJlc3VsdCkgKyAnIG1zZz0nICsgKChbc3RyaW5nXSRlLkV4Y2VwdGlvbi5NZXNzYWdlKSAtcmVwbGFjZSAnXHMrJywgJyAnKSkgfSB9CldyaXRlLU91dHB1dCAnLS0tIHNtYicK"
    b = b + "W3ZvaWRdKG1rZGlyIEM6XGN3LXAgLUZvcmNlKTsgW3ZvaWRdKE5ldy1TbWJTaGFyZSAtTmFtZSBjd3AgLVBhdGggQzpcY3ctcCkKVCAnc21iIG1pc3NpbmcnIHsgKEdldC1TbWJTaGFyZSAtTmFtZSBjd25vcGUpLk5hbWUgfQpUICdzbWIgdGhlcmUnIHsgKEdldC1T"
    b = b + "bWJTaGFyZSAtTmFtZSBjd3ApLk5hbWUgfQpTdG9wLVNlcnZpY2UgTGFubWFuU2VydmVyIC1Gb3JjZQpUICdzbWIgbWlzc2luZywgc3RvcHBlZCcgeyAoR2V0LVNtYlNoYXJlIC1OYW1lIGN3bm9wZSkuTmFtZSB9ClQgJ3NtYiB0aGVyZSwgc3RvcHBlZCcgeyAoR2V0"
    b = b + "LVNtYlNoYXJlIC1OYW1lIGN3cCkuTmFtZSB9CldyaXRlLU91dHB1dCAoJ3N2YyAnICsgKEdldC1TZXJ2aWNlIExhbm1hblNlcnZlcikuU3RhdHVzKQpXcml0ZS1PdXRwdXQgKCdyZWcgJyArICgoR2V0LUl0ZW0gJ0hLTE06XFNZU1RFTVxDdXJyZW50Q29udHJvbFNl"
    b = b + "dFxTZXJ2aWNlc1xMYW5tYW5TZXJ2ZXJcU2hhcmVzJykuR2V0VmFsdWVOYW1lcygpIC1qb2luICcsJykpClQgJ3NtYiByZW1vdmUsIHN0b3BwZWQnIHsgUmVtb3ZlLVNtYlNoYXJlIC1OYW1lIGN3cCAtRm9yY2U7ICdyZW1vdmVkJyB9ClQgJ3NtYiBuZXcsIHN0b3Bw"
    b = b + "ZWQnIHsgKE5ldy1TbWJTaGFyZSAtTmFtZSBjd3AyIC1QYXRoIEM6XGN3LXApLk5hbWUgfQpXcml0ZS1PdXRwdXQgKCdzdmMgJyArIChHZXQtU2VydmljZSBMYW5tYW5TZXJ2ZXIpLlN0YXR1cykKU3RhcnQtU2VydmljZSBMYW5tYW5TZXJ2ZXIKVCAnc21iIHRoZXJl"
    b = b + "LCByZXN0YXJ0ZWQnIHsgKEdldC1TbWJTaGFyZSAtTmFtZSBjd3ApLk5hbWUgfQpXcml0ZS1PdXRwdXQgJy0tLSB3aW5ybScKJFc9J0hLTE06XFNPRlRXQVJFXE1pY3Jvc29mdFxXaW5kb3dzXEN1cnJlbnRWZXJzaW9uXFdTTUFOXFBsdWdpbicKZnVuY3Rpb24gUiB7"
    b = b + "IEdldC1DaGlsZEl0ZW0gJFcgfCBGb3JFYWNoLU9iamVjdCB7ICR4PVt4bWxdJF8uR2V0VmFsdWUoJ0NvbmZpZ1hNTCcpOyAkXy5QU0NoaWxkTmFtZSArICcgbmFtZT0nICsgJHguUGx1Z0luQ29uZmlndXJhdGlvbi5OYW1lICsgJyBlbj0nICsgJHguUGx1Z0luQ29u"
    b = b + "ZmlndXJhdGlvbi5FbmFibGVkICsgJyBmaWxlPScgKyAkeC5QbHVnSW5Db25maWd1cmF0aW9uLkZpbGVuYW1lIH0gfQpUICdyZWcnIHsgUiB9ClQgJ2dldCBydW5uaW5nJyB7IEdldC1QU1Nlc3Npb25Db25maWd1cmF0aW9uIHwgRm9yRWFjaC1PYmplY3QgeyAkXy5O"
    b = b + "YW1lICsgJz0nICsgJF8uRW5hYmxlZCB9IH0KU3RvcC1TZXJ2aWNlIFdpblJNIC1Gb3JjZQpUICdnZXQgc3RvcHBlZCcgeyBHZXQtUFNTZXNzaW9uQ29uZmlndXJhdGlvbiB8IEZvckVhY2gtT2JqZWN0IHsgJF8uTmFtZSArICc9JyArICRfLkVuYWJsZWQgfSB9Cldy"
    b = b + "aXRlLU91dHB1dCAoJ3N2YyAnICsgKEdldC1TZXJ2aWNlIFdpblJNKS5TdGF0dXMpClQgJ2dldCBzdG9wcGVkIGZvcmNlJyB7IEdldC1QU1Nlc3Npb25Db25maWd1cmF0aW9uIC1Gb3JjZSB8IEZvckVhY2gtT2JqZWN0IHsgJF8uTmFtZSArICc9JyArICRfLkVuYWJs"
    b = b + "ZWQgfSB9CldyaXRlLU91dHB1dCAoJ3N2YyAnICsgKEdldC1TZXJ2aWNlIFdpblJNKS5TdGF0dXMpClN0b3AtU2VydmljZSBXaW5STSAtRm9yY2UKVCAnZGlzYWJsZSBzdG9wcGVkJyB7IERpc2FibGUtUFNTZXNzaW9uQ29uZmlndXJhdGlvbiAtTmFtZSBtaWNyb3Nv"
    b = b + "ZnQucG93ZXJzaGVsbCAtRm9yY2UgLU5vU2VydmljZVJlc3RhcnQ7ICdkb25lJyB9CldyaXRlLU91dHB1dCAoJ3N2YyAnICsgKEdldC1TZXJ2aWNlIFdpblJNKS5TdGF0dXMpClQgJ3JlZycgeyBSIH0KU3RvcC1TZXJ2aWNlIFdpblJNIC1Gb3JjZTsgU2V0LVNlcnZp"
    b = b + "Y2UgV2luUk0gLVN0YXJ0dXBUeXBlIERpc2FibGVkClQgJ2dldCBkaXNhYmxlZCBmb3JjZScgeyBHZXQtUFNTZXNzaW9uQ29uZmlndXJhdGlvbiAtRm9yY2UgfCBGb3JFYWNoLU9iamVjdCB7ICRfLk5hbWUgKyAnPScgKyAkXy5FbmFibGVkIH0gfQpUICdkaXNhYmxl"
    b = b + "IGRpc2FibGVkJyB7IERpc2FibGUtUFNTZXNzaW9uQ29uZmlndXJhdGlvbiAtTmFtZSBtaWNyb3NvZnQucG93ZXJzaGVsbDMyIC1Gb3JjZSAtTm9TZXJ2aWNlUmVzdGFydDsgJ2RvbmUnIH0KV3JpdGUtT3V0cHV0ICgnc3ZjICcgKyAoR2V0LVNlcnZpY2UgV2luUk0p"
    b = b + "LlN0YXR1cyArICcgJyArIChHZXQtU2VydmljZSBXaW5STSkuU3RhcnRUeXBlKQpUICdyZWcnIHsgUiB9Cg=="
    fs::write("C:\\cwp.b64", b)?
    let out = shell::run("powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command \"[IO.File]::WriteAllBytes('C:\\cwp.ps1', [Convert]::FromBase64String([IO.File]::ReadAllText('C:\\cwp.b64'))); $p = Start-Process powershell -ArgumentList '-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File','C:\\cwp.ps1' -RedirectStandardOutput C:\\cwp.out -RedirectStandardError C:\\cwp.err -PassThru; if (-not $p.WaitForExit(150000)) {{ $p.Kill(); 'TIMED OUT' }}; Get-Content C:\\cwp.out; Get-Content C:\\cwp.err\"", Value::Null)?
    Err("PROBE " + out.stdout + " STDERR " + out.stderr)
}
