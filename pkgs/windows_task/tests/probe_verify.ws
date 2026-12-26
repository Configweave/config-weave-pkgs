use value
use shell
use scheduler
fn verify(facts: Value) -> Result[bool, string] {
    let out = shell::powershell("$ErrorActionPreference = 'Stop'\n" + scheduler::tree() + scheduler::accounts() + scheduler::lsa_type() + scheduler::definition() +
            "$b = @(\"who=$(whoami)\")\n" +
            "$spec = [pscustomobject]@{{ triggers = $null; actions = $null }}\n" +
            "$b += 'STORED ' + (CwTriggers $service.GetFolder('\\cwnew\\deep').GetTask('triggers').Definition)\n" +
            "$b += 'XML ' + ($service.GetFolder('\\cwnew\\deep').GetTask('triggers').Xml -replace '\\s+', ' ')\n" +
            "$sid = CwSid 'cwtask'; $n = CwName $sid\n" +
            "[CwLsa]::Add($sid, 'SeBatchLogonRight')\n" +
            "$r = $service.GetFolder('\\'); $f = $service.GetFolder('\\cwseed')\n" +
            "function Def($id, $lt) {{ $d = $service.NewTask(0); $a = $d.Actions.Create(0); $a.Path = 'C:\\cw task\\who.cmd'; $a.Arguments = 'probe'; $d.Principal.UserId = $id; if ($lt) {{ $d.Principal.LogonType = $lt }}; return $d }}\n" +
            "function Try1($what, $code) {{ try {{ [void](& $code); $script:b += \"$what ok\" }} catch {{ $script:b += \"$what ERR \" + $_.Exception.Message }} }}\n" +
            "Try1 'root s4u name' {{ $r.RegisterTaskDefinition('p1', (Def $n 2), 6, $n, $null, 2, $null) }}\n" +
            "Try1 'seed s4u name' {{ $f.RegisterTaskDefinition('p2', (Def $n 2), 6, $n, $null, 2, $null) }}\n" +
            "Try1 'no acl flag' {{ $r.RegisterTaskDefinition('p3', (Def $n 2), 22, $n, $null, 2, $null) }}\n" +
            "Try1 'user null' {{ $r.RegisterTaskDefinition('p4', (Def $n 2), 6, $null, $null, 2, $null) }}\n" +
            "Try1 'sddl' {{ $r.RegisterTaskDefinition('p5', (Def $n 2), 6, $n, $null, 2, 'D:(A;;FA;;;BA)(A;;FA;;;SY)') }}\n" +
            "Try1 'cmdlet' {{ Register-ScheduledTask -TaskName p6 -Action (New-ScheduledTaskAction -Execute cmd.exe) -Principal (New-ScheduledTaskPrincipal -UserId $n -LogonType S4U) }}\n" +
            "$b += 'schtasks ' + (& cmd.exe /c \"schtasks /create /tn p7 /tr cmd.exe /sc onstart /ru $n /np 2>&1\" | Out-String)\n" +
            "Try1 'interactive then s4u' {{ $r.RegisterTaskDefinition('p8', (Def $n 3), 6, $n, $null, 3, $null); $r.RegisterTaskDefinition('p8', (Def $n 2), 6, $n, $null, 2, $null) }}\n" +
            "Try1 'password s4u update' {{ $r.RegisterTaskDefinition('p9', (Def $n 1), 6, $n, 'Wv-Pa55w0rd1', 1, $null); $r.RegisterTaskDefinition('p9', (Def $n 2), 6, $n, $null, 2, $null) }}\n" +
            "Try1 'password given' {{ $r.RegisterTaskDefinition('p13', (Def $n 2), 6, $n, 'Wv-Pa55w0rd1', 2, $null) }}\n" +
            "[void](& cmd.exe /c \"net localgroup Administrators cwtask /add 2>&1\")\n" +
            "Try1 'as admin member' {{ $r.RegisterTaskDefinition('p10', (Def $n 2), 6, $n, $null, 2, $null) }}\n" +
            "[void](& cmd.exe /c \"net localgroup Administrators cwtask /delete 2>&1\")\n" +
            "Try1 'member removed' {{ $r.RegisterTaskDefinition('p11', (Def $n 2), 6, $n, $null, 2, $null) }}\n" +
            "$log = Get-WinEvent -MaxEvents 5 -FilterHashtable @{{ LogName = 'Security'; Id = 4625 }} -ErrorAction SilentlyContinue\n" +
            "foreach ($e in $log) {{ $b += 'SEC ' + ($e.Message -replace '\\s+', ' ') }}\n" +
            "$self = New-ScheduledTaskPrincipal -UserId \"$env:COMPUTERNAME\\Administrator\" -LogonType S4U\n" +
            "Try1 'Administrator s4u' {{ Register-ScheduledTask -TaskName p12 -Action (New-ScheduledTaskAction -Execute cmd.exe) -Principal $self }}\n" +
            "$b += 'folder acl ' + $r.GetSecurityDescriptor(7)\n" +
            "$b += 'dir acl ' + (Get-Acl C:\\Windows\\System32\\Tasks).Sddl\n" +
            "$b += 'drift acl ' + $f.GetTask('drift').GetSecurityDescriptor(7)\n" +
            "(($b -join \" ## \") -replace \"\\s+\", \" \")\n", Value::Null)?
    Err(out.stdout.trim() + " ## STDERR " + out.stderr.replace("\r", " ").replace("\n", " "))
}
