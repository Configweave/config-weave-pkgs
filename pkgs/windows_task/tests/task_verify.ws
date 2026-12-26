use value
use shell

// Reads the tasks back as schtasks.exe exports them, not through the objects
// the resource uses, runs those that write a file, and prints what is wrong.
fn verify(facts: Value) -> Result[bool, string] {
    let out = shell::powershell(
        "$ErrorActionPreference = 'Stop'\n" +
        "$bad = New-Object System.Collections.Generic.List[string]\n" +
        "# A statement that fails is one more problem, and the next one still runs\n" +
        "trap {{ $bad.Add('line ' + $_.InvocationInfo.ScriptLineNumber + ': ' + $_.Exception.Message); continue }}\n" +
        "function Same($what, $have, $want) {{ if ([string]$have -cne [string]$want) {{ $bad.Add($what + ' is [' + $have + '], wanted [' + $want + ']') }} }}\n" +
        "function Read($path) {{\n" +
        "  $o = & cmd.exe /c ('schtasks.exe /query /xml /tn \"' + $path + '\" 2>nul')\n" +
        "  if ($LASTEXITCODE -ne 0) {{ $bad.Add($path + ' does not exist'); return $null }}\n" +
        "  return ([xml]($o -join \"`n\")).Task\n" +
        "}}\n" +
        "function Run($path, $name, $who) {{\n" +
        "  $file = 'C:\\cw task\\' + $name + '.txt'\n" +
        "  Remove-Item -Force -ErrorAction SilentlyContinue $file\n" +
        "  $null = & cmd.exe /c ('schtasks.exe /run /tn \"' + $path + '\" 2>nul')\n" +
        "  if ($LASTEXITCODE -ne 0) {{ $bad.Add($path + ' does not start'); return }}\n" +
        "  for ($i = 0; $i -lt 60 -and -not ((Test-Path $file) -and (Get-Item $file).Length -gt 0); $i++) {{ Start-Sleep -Milliseconds 500 }}\n" +
        "  if (Test-Path $file) {{ Same ($path + ' ran as') ([IO.File]::ReadAllText($file).Trim()) $who }} else {{ $bad.Add($path + ' wrote nothing') }}\n" +
        "}}\n" +
        "$pc = $env:COMPUTERNAME.ToLower()\n" +
        "$user = (Get-LocalUser cwtask).SID.Value\n" +
        "function Sid($a) {{ if (-not $a) {{ return '' }}; if ($a -match '^S-1-') {{ return $a }}; return (New-Object System.Security.Principal.NTAccount($a)).Translate([System.Security.Principal.SecurityIdentifier]).Value }}\n" +
        "\n" +
        "$name = 'cw minimal''s ' + [char]0xE9\n" +
        "$x = Read ('\\' + $name)\n" +
        "Same 'minimal program' $x.Actions.Exec.Command 'C:\\cw task\\who.cmd'\n" +
        "Same 'minimal account' (Sid $x.Principals.Principal.UserId) 'S-1-5-18'\n" +
        "Run ('\\' + $name) 'minimal' 'nt authority\\system'\n" +
        "\n" +
        "$x = Read '\\cwnew\\deep\\triggers'\n" +
        "Same 'triggers description' $x.RegistrationInfo.Description 'every \"trigger\" & type'\n" +
        "$t = $x.Triggers\n" +
        "Same 'trigger count' @($t.SelectNodes('*')).Count 9\n" +
        "Same 'once at' $t.TimeTrigger.StartBoundary '2040-01-31T03:00:00'\n" +
        "Same 'once delay' $t.TimeTrigger.RandomDelay 'PT30M'\n" +
        "$c = @($t.CalendarTrigger | Where-Object {{ $_.ScheduleByDay }})[0]\n" +
        "Same 'daily' ($c.StartBoundary + ' ' + $c.ScheduleByDay.DaysInterval + ' ' + $c.Repetition.Interval + ' ' + $c.Repetition.Duration) '2000-01-01T03:00:00 2 PT15M PT8H'\n" +
        "$c = @($t.CalendarTrigger | Where-Object {{ $_.ScheduleByWeek }})[0]\n" +
        "$days = @($c.ScheduleByWeek.DaysOfWeek.SelectNodes('*') | ForEach-Object {{ $_.LocalName }} | Sort-Object) -join ','\n" +
        "Same 'weekly' ($c.StartBoundary + ' ' + $c.EndBoundary + ' ' + $c.ScheduleByWeek.WeeksInterval + ' ' + $days) '2030-01-01T04:30:15 2041-01-01T00:00:00 3 Friday,Monday'\n" +
        "$c = @($t.CalendarTrigger | Where-Object {{ $_.ScheduleByMonth }})[0]\n" +
        "$months = @($c.ScheduleByMonth.Months.SelectNodes('*') | ForEach-Object {{ $_.LocalName }}) -join ','\n" +
        "Same 'monthly' ((@($c.ScheduleByMonth.DaysOfMonth.Day) -join ',') + ' ' + $months) '1,31,Last January,December'\n" +
        "$c = @($t.CalendarTrigger | Where-Object {{ $_.ScheduleByMonthDayOfWeek }})[0]\n" +
        "$s = $c.ScheduleByMonthDayOfWeek\n" +
        "Same 'monthly by weekday' ([DateTimeOffset]::Parse($c.StartBoundary).UtcDateTime.ToString('s') + ' ' + $c.Enabled + ' ' + (@($s.Weeks.Week) -join ',') + ' ' + $s.DaysOfWeek.FirstChild.LocalName + ' ' + @($s.Months.SelectNodes('*')).Count) '2000-01-01T06:00:00 false 2,Last Sunday 12'\n" +
        "Same 'startup delay' $t.BootTrigger.Delay 'PT1M30S'\n" +
        "$l = @($t.LogonTrigger)\n" +
        "Same 'logon count' $l.Count 2\n" +
        "$own = @($l | Where-Object {{ $_.UserId }})\n" +
        "Same 'logon user' (Sid $own[0].UserId) $user\n" +
        "Same 'logon repetition' $own[0].Repetition.Interval 'PT1H'\n" +
        "$select = ([xml]$t.EventTrigger.Subscription).QueryList.Query.Select\n" +
        "Same 'event' ($select.Path + ' ' + $select.InnerText) 'System *[System[Provider[@Name=''User32''] and (EventID=1074) and (Level>0)]]'\n" +
        "if (Test-Path 'C:\\cw task\\triggers.txt') {{ $bad.Add('the task triggers ran when it was registered') }}\n" +
        "\n" +
        "$x = Read '\\cwnew\\settings'\n" +
        "$s = $x.Settings\n" +
        "$have = foreach ($n in 'DisallowStartIfOnBatteries', 'StopIfGoingOnBatteries', 'WakeToRun', 'RunOnlyIfNetworkAvailable', 'RunOnlyIfIdle', 'Enabled', 'Hidden', 'AllowStartOnDemand', 'StartWhenAvailable', 'ExecutionTimeLimit', 'Priority', 'MultipleInstancesPolicy') {{ $n + '=' + $s.$n }}\n" +
        "Same 'settings' ($have -join ' ') 'DisallowStartIfOnBatteries=false StopIfGoingOnBatteries=false WakeToRun=true RunOnlyIfNetworkAvailable=true RunOnlyIfIdle=true Enabled=false Hidden=true AllowStartOnDemand=false StartWhenAvailable=true ExecutionTimeLimit=PT0S Priority=5 MultipleInstancesPolicy=Queue'\n" +
        "Same 'idle' ($s.IdleSettings.StopOnIdleEnd + ' ' + $s.IdleSettings.RestartOnIdle) 'false true'\n" +
        "Same 'restart' ($s.RestartOnFailure.Count + ' ' + $s.RestartOnFailure.Interval) '3 PT10M'\n" +
        "Same 'settings account' ((Sid $x.Principals.Principal.UserId) + ' ' + $x.Principals.Principal.RunLevel) 'S-1-5-20 HighestAvailable'\n" +
        "$e = @($x.Actions.Exec)\n" +
        "Same 'actions' ($e[0].Command + ' ' + $e[0].Arguments + ' ' + $e[0].WorkingDirectory + ' ' + $e[1].Command) '%SystemRoot%\\System32\\cmd.exe /c \"echo one\" C:\\cw task cmd.exe'\n" +
        "\n" +
        "foreach ($p in @('password', 'Password'), @('s4u', 'S4U'), @('interactive', 'InteractiveToken')) {{\n" +
        "  $x = Read ('\\cwnew\\' + $p[0])\n" +
        "  Same ($p[0] + ' account') ((Sid $x.Principals.Principal.UserId) + ' ' + $x.Principals.Principal.LogonType) ($user + ' ' + $p[1])\n" +
        "}}\n" +
        "Run '\\cwnew\\password' 'password' ($pc + '\\cwtask')\n" +
        "Run '\\cwnew\\s4u' 's4u' ($pc + '\\cwtask')\n" +
        "Run '\\cwseed\\rotate' 'rotate' ($pc + '\\cwrotate')\n" +
        "\n" +
        "$x = Read '\\cwseed\\drift'\n" +
        "Same 'drift' ($x.RegistrationInfo.Author + ' ' + $x.RegistrationInfo.Description + ' ' + $x.Settings.Priority + ' ' + $x.Settings.ExecutionTimeLimit + ' ' + $x.SelectNodes('*[local-name()=\"Triggers\"]/*').Count + ' ' + (Sid $x.Principals.Principal.UserId)) 'seed new 4 PT1H 0 S-1-5-18'\n" +
        "$service = New-Object -ComObject Schedule.Service\n" +
        "$service.Connect()\n" +
        "$sddl = $service.GetFolder('\\cwseed').GetTask('drift').GetSecurityDescriptor(4)\n" +
        "if ($sddl -notmatch 'S-1-5-32-546|;BG\\)') {{ $bad.Add('drift lost its access list: ' + $sddl) }}\n" +
        "Run '\\cwseed\\drift' 'drift' 'nt authority\\system'\n" +
        "\n" +
        "$x = Read '\\cwseed\\lastday'\n" +
        "Same 'last day' ($x.Triggers.CalendarTrigger.ScheduleByMonth.DaysOfMonth.Day -join ',') 'Last'\n" +
        "$x = Read '\\cwseed\\lastweek'\n" +
        "$s = $x.Triggers.CalendarTrigger.ScheduleByMonthDayOfWeek\n" +
        "Same 'last week' ($s.Weeks.Week -join ',') 'Last'\n" +
        "Same 'last weekday' $s.DaysOfWeek.FirstChild.LocalName 'Monday'\n" +
        "$x = Read '\\cwseed\\restart'\n" +
        "Same 'restart count' ([int]$x.Settings.RestartOnFailure.Count) 0\n" +
        "Same 'restart interval' $x.Settings.RestartOnFailure.Interval ''\n" +
        "$x = Read '\\cwseed\\keepsystem'\n" +
        "Same 'changed description' $x.RegistrationInfo.Description 'changed'\n" +
        "Same 'unchanged account' (Sid $x.Principals.Principal.UserId) 'S-1-5-18'\n" +
        "Run '\\cwseed\\keepsystem' 'keepsystem' 'nt authority\\system'\n" +
        "\n" +
        "$x = Read '\\cwseed\\toggle'\n" +
        "Same 'toggle' ($x.Settings.Enabled + ' ' + $x.Principals.Principal.LogonType) 'false Password'\n" +
        "$x = Read '\\cwseed\\group'\n" +
        "Same 'group' ($x.RegistrationInfo.Description + ' ' + (Sid $x.Principals.Principal.GroupId)) 'changed S-1-5-32-545'\n" +
        "\n" +
        "$null = & cmd.exe /c 'schtasks.exe /query /tn \\cwseed\\gone 2>nul'\n" +
        "if ($LASTEXITCODE -eq 0) {{ $bad.Add('gone is still there') }}\n" +
        "if (Get-CimInstance Win32_Process -Filter \"Name='ping.exe'\" | Where-Object {{ $_.CommandLine -like '*127.0.0.99*' }}) {{ $bad.Add('the program of gone still runs') }}\n" +
        "$null = & cmd.exe /c 'schtasks.exe /query /tn \\wrong 2>nul'\n" +
        "if ($LASTEXITCODE -eq 0) {{ $bad.Add('a refused step made a task') }}\n" +
        "\n" +
        "$r = Get-Item 'HKLM:\\SOFTWARE\\ConfigWeave\\windows_task'\n" +
        "Same 'revisions' (@($r.GetValueNames() | Sort-Object | ForEach-Object {{ $_ + '=' + $r.GetValue($_) }}) -join ' ') '\\cwnew\\password=1 \\cwseed\\rotate=2'\n" +
        "$bad -join '; '\n", Value::Null)?
    if !out.success { return Err("verify failed: " + out.stderr.trim()) }
    let problems = out.stdout.trim()
    if problems != "" { return Err(problems) }
    Ok(true)
}
