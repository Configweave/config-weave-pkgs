use value
use shell

// Reads the tasks back as schtasks.exe exports them, and runs the one with a
// stored password.
fn verify(facts: Value) -> Result[bool, string] {
    let out = shell::powershell(
        "$ErrorActionPreference = 'Stop'\n" +
        "$bad = New-Object System.Collections.Generic.List[string]\n" +
        "$t = ([xml]((& schtasks.exe /query /xml /tn '\\cw2022\\new\\triggers') -join [char]10)).Task\n" +
        "$have = @($t.RegistrationInfo.Description, $t.Principals.Principal.UserId, $t.Settings.ExecutionTimeLimit) -join '|'\n" +
        "if ($have -ne 'three triggers|S-1-5-18|PT1H') {{ $bad.Add('triggers is ' + $have) }}\n" +
        "$c = @($t.Triggers.CalendarTrigger)\n" +
        "$daily = $c | Where-Object {{ $_.ScheduleByDay }}\n" +
        "if ($c.Count -ne 2 -or $daily.Repetition.Interval -ne 'PT15M' -or $daily.Repetition.Duration -ne 'PT8H') {{ $bad.Add('the daily trigger is ' + $daily.OuterXml) }}\n" +
        "$days = @(($c | Where-Object {{ $_.ScheduleByMonth }}).ScheduleByMonth.DaysOfMonth.Day) -join ','\n" +
        "if ($days -ne '1,Last') {{ $bad.Add('the monthly trigger has the days ' + $days) }}\n" +
        "if ($t.Triggers.BootTrigger.Delay -notin 'PT90S', 'PT1M30S') {{ $bad.Add('the startup trigger is ' + $t.Triggers.OuterXml) }}\n" +
        "$null = & schtasks.exe /run /tn '\\cw2022\\password'\n" +
        "$file = 'C:\\cw-task-2022\\who.txt'\n" +
        "for ($i = 0; $i -lt 60 -and -not ((Test-Path $file) -and (Get-Item $file).Length -gt 0); $i++) {{ Start-Sleep -Milliseconds 500 }}\n" +
        "if (-not (Test-Path $file)) {{ $bad.Add('the task password wrote nothing') }} elseif ([IO.File]::ReadAllText($file).Trim() -ne ($env:COMPUTERNAME + '\\cwtask22')) {{ $bad.Add('the task ran as ' + [IO.File]::ReadAllText($file)) }}\n" +
        "$service = New-Object -ComObject Schedule.Service\n" +
        "$service.Connect()\n" +
        "$root = $service.GetFolder('\\')\n" +
        "if (@($root.GetTasks(1) | Where-Object {{ $_.Name -eq 'cw2022-gone' }}).Count) {{ $bad.Add('cw2022-gone still exists') }}\n" +
        "if (-not @($root.GetFolders(0) | Where-Object {{ $_.Name -eq 'cw2022-folder' }}).Count) {{ $bad.Add('the folder is missing') }}\n" +
        "$bad -join '; '\n", Value::Null)?
    if !out.success { return Err("verify failed: " + out.stderr.trim()) }
    let problems = out.stdout.trim()
    if problems != "" { return Err(problems) }
    Ok(true)
}
