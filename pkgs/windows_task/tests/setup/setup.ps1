# Seeds the tests of windows_task. Runs once for each test.
$ErrorActionPreference = 'Stop'
$dir = 'C:\cw task'
[void](New-Item -ItemType Directory -Force $dir)
# The task accounts write their output here
& icacls.exe $dir /grant '*S-1-5-32-545:(OI)(CI)M' | Out-Null

# who.cmd <name> writes the account that runs it to <name>.txt
[IO.File]::WriteAllText("$dir\who.cmd", "@whoami > `"C:\cw task\%~1.txt`"`r`n")

function Account($name, $password) {
    $secure = ConvertTo-SecureString $password -AsPlainText -Force
    if (Get-LocalUser -Name $name -ErrorAction SilentlyContinue) { Set-LocalUser -Name $name -Password $secure }
    else { [void](New-LocalUser -Name $name -Password $secure) }
}
Account 'cwtask' 'Wv-Pa55w0rd1'
Account 'cwrotate' 'Wv-Old-Pa55w1'

$service = New-Object -ComObject Schedule.Service
$service.Connect()
$root = $service.GetFolder('\')
foreach ($f in 'cwseed', 'cwempty', 'cwfull') { try { [void]$root.CreateFolder($f, $null) } catch { [void]$service.GetFolder("\$f") } }
$seed = $service.GetFolder('\cwseed')

function Seed($folder, $name, $program, $arguments, $change, $user, $password, $logon) {
    $d = $service.NewTask(0)
    $a = $d.Actions.Create(0)
    $a.Path = $program
    $a.Arguments = $arguments
    if ($change) { & $change $d }
    [void]$folder.RegisterTaskDefinition($name, $d, 6, $user, $password, $logon, $null)
}

# drift: another program, trigger, account and limit. The step does not name
# its priority, its author and its access list, so they must stay.
Seed $seed 'drift' 'C:\old.exe' 'old' {
    param($d)
    $d.RegistrationInfo.Author = 'seed'
    $d.RegistrationInfo.Description = 'old'
    $d.Settings.Priority = 4
    $d.Settings.ExecutionTimeLimit = 'PT5M'
    $d.Settings.Enabled = $false
    $t = $d.Triggers.Create(2)
    $t.StartBoundary = '2001-02-03T04:05:06'
} 'LOCAL SERVICE' $null 5
$seed.GetTask('drift').SetSecurityDescriptor('D:P(A;;FA;;;BA)(A;;FA;;;SY)(A;;FR;;;S-1-5-32-546)', 0)

# same: what the step asks for, in another spelling
Seed $seed 'same' 'C:\WINDOWS\System32\cmd.exe' '/c rem' {
    param($d)
    $d.Settings.ExecutionTimeLimit = 'PT120M'
    $t = $d.Triggers.Create(8)
    $t.Delay = 'PT300S'
    $t = $d.Triggers.Create(2)
    $t.StartBoundary = '2000-01-01T03:00:00'
} 'SYSTEM' $null 5

# toggle: a task with a stored password that only needs to be disabled
Seed $seed 'toggle' 'cmd.exe' '/c rem' $null 'cwtask' 'Wv-Pa55w0rd1' 1

# Each monthly task has one extra occurrence beside the requested last one.
Seed $seed 'lastday' 'cmd.exe' '/c rem' {
    param($d)
    $t = $d.Triggers.Create(4)
    $t.StartBoundary = '2000-01-01T03:00:00'
    $t.MonthsOfYear = 4095
    $t.DaysOfMonth = 1
    $t.RunOnLastDayOfMonth = $true
} 'SYSTEM' $null 5
Seed $seed 'lastweek' 'cmd.exe' '/c rem' {
    param($d)
    $t = $d.Triggers.Create(5)
    $t.StartBoundary = '2000-01-01T03:00:00'
    $t.MonthsOfYear = 4095
    $t.DaysOfWeek = 2
    $t.WeeksOfMonth = 1
    $t.RunOnLastWeekOfMonth = $true
} 'SYSTEM' $null 5

Seed $seed 'restart' 'cmd.exe' '/c rem' {
    param($d)
    $d.Settings.RestartInterval = 'PT10M'
    $d.Settings.RestartCount = 3
} 'SYSTEM' $null 5
Seed $seed 'keepsystem' "$dir\who.cmd" 'keepsystem' $null 'SYSTEM' $null 5

# group: runs for a group, and gets another description
Seed $seed 'group' 'cmd.exe' '/c rem' { param($d) $d.Principal.GroupId = 'S-1-5-32-545'; $d.Principal.LogonType = 4 } $null $null 4

# rotate: registered with a password that the account no longer has
Seed $seed 'rotate' 'C:\cw task\who.cmd' 'rotate' $null 'cwrotate' 'Wv-Old-Pa55w1' 1
$key = 'HKLM:\SOFTWARE\ConfigWeave\windows_task'
if (-not (Test-Path $key)) { [void](New-Item -Force $key) }
[void](New-ItemProperty -Force -Path $key -Name '\cwseed\rotate' -Value '1')
Account 'cwrotate' 'Wv-New-Pa55w2'

# gone: running while the step removes it
Seed $seed 'gone' 'ping.exe' '-n 3600 127.0.0.99' $null 'SYSTEM' $null 5
[void](New-ItemProperty -Force -Path $key -Name '\cwseed\gone' -Value '1')
[void]$seed.GetTask('gone').Run($null)
for ($i = 0; $i -lt 60 -and -not (Get-Process ping -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Milliseconds 500 }
if (-not (Get-Process ping -ErrorAction SilentlyContinue)) { throw 'the task gone did not start' }

# The folder cwfull holds one hidden task
Seed $service.GetFolder('\cwfull') 'inside' 'cmd.exe' '/c rem' { param($d) $d.Settings.Hidden = $true } 'SYSTEM' $null 5
