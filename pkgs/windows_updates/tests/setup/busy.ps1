# Makes another installation run at the moment the task of updated installs.
$ErrorActionPreference = 'Stop'
$dir = 'C:\cw-updates'
[void](New-Item -ItemType Directory -Force $dir)

# Only the installer below competes with the step, not automatic updates.
$au = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'
if (-not (Test-Path $au)) { [void](New-Item -Force $au) }
Set-ItemProperty -LiteralPath $au -Name NoAutoUpdate -Value 1 -Type DWord

# It downloads the updates now, and installs them when the task of updated
# writes the first line of its log.
[IO.File]::WriteAllText("$dir\other.ps1", @'
$ErrorActionPreference = 'Stop'
try {
    $session = New-Object -ComObject Microsoft.Update.Session
    $searcher = $session.CreateUpdateSearcher()
    $searcher.ServerSelection = 2
    $updates = New-Object -ComObject Microsoft.Update.UpdateColl
    foreach ($u in $searcher.Search("IsInstalled=0 and IsHidden=0 and Type='Software' and CategoryIDs contains 'e0789628-ce08-4437-be74-2495b842f43b'").Updates) {
        if (-not $u.EulaAccepted) { $u.AcceptEula() }
        [void]$updates.Add($u)
    }
    if ($updates.Count -eq 0) { throw 'no definition update is pending' }
    $downloader = $session.CreateUpdateDownloader()
    $downloader.Updates = $updates
    [void]$downloader.Download()
    $installer = $session.CreateUpdateInstaller()
    $installer.Updates = $updates
    [IO.File]::WriteAllText('C:\cw-updates\ready.txt', 'ready')
    for ($i = 0; $i -lt 12000 -and -not (Test-Path 'C:\Program Files\config-weave\windows-updates\install.log'); $i++) { Start-Sleep -Milliseconds 50 }
    $from = [DateTime]::UtcNow
    $result = $installer.Install()
    $what = for ($i = 0; $i -lt $updates.Count; $i++) { $updates.Item($i).Title + ' HResult ' + $result.GetUpdateResult($i).HResult.ToString('X8') }
    [IO.File]::WriteAllText('C:\cw-updates\other.txt', $from.ToString('T') + ' to ' + [DateTime]::UtcNow.ToString('T') + ': ' + ($what -join ', '))
} catch {
    [IO.File]::WriteAllText('C:\cw-updates\other.txt', $_.Exception.Message)
    [IO.File]::WriteAllText('C:\cw-updates\ready.txt', $_.Exception.Message)
}
'@)
Remove-Item -Force -ErrorAction SilentlyContinue "$dir\ready.txt", 'C:\Program Files\config-weave\windows-updates\install.log'
Start-Process powershell -WindowStyle Hidden -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "$dir\other.ps1"
for ($i = 0; $i -lt 600 -and -not (Test-Path "$dir\ready.txt"); $i++) { Start-Sleep -Seconds 1 }
if (-not (Test-Path "$dir\ready.txt")) { throw 'the other installer did not get ready' }
$state = [IO.File]::ReadAllText("$dir\ready.txt")
if ($state -ne 'ready') { throw $state }
