# Seeds both tests and starts a listener that records WM_SETTINGCHANGE.
# CW_LOG names the listener's log, one for each test.
$ErrorActionPreference = 'Stop'
$dir = 'C:\cw-env'
[void](New-Item -ItemType Directory -Force $dir)
$log = Join-Path $dir $env:CW_LOG

$machine = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SYSTEM\CurrentControlSet\Control\Session Manager\Environment', $true)
$network = [Microsoft.Win32.Registry]::Users.CreateSubKey('S-1-5-20\Environment')
$local = [Microsoft.Win32.Registry]::Users.CreateSubKey('S-1-5-19\Environment')

# variable: drift in the data and in the kind, and variables to delete
$machine.SetValue('CW_STALE', 'old', 'String')
$machine.SetValue('CW_KIND', '%SystemRoot%\cw', 'String')
$machine.SetValue('CW_EITHER', 'plain', 'ExpandString')
$machine.SetValue('CW_GONE', 'bye', 'String')
$machine.SetValue('CW_NUMBER', 7, 'DWord')
$network.SetValue('CW_GONE', 'bye', 'String')

# path_entry: the machine PATH keeps what Windows put there. The user PATHs
# hold a quoted ';', an empty entry, and one directory spelled two ways.
$base = Join-Path $dir 'machine-path.txt'
if (-not (Test-Path $base)) {
    [IO.File]::WriteAllText($base, $machine.GetValue('Path', '', 'DoNotExpandEnvironmentNames'))
}
$machine.SetValue('Path', [IO.File]::ReadAllText($base).TrimEnd(';') + ';C:\CwGone;C:\CwKeep\;;c:/cwgone/', 'ExpandString')
$network.SetValue('Path', 'C:\Cw Keep;"C:\cw;semi";;C:/CwDup/;c:\cwdup;C:\CwGoneUser', 'String')
$local.DeleteValue('Path', $false)

# An account that never signed in, so its hive is not loaded
if (-not (Get-LocalUser -Name cwnohive -ErrorAction SilentlyContinue)) {
    [void](New-LocalUser -Name cwnohive -NoPassword)
}

$listener = Join-Path $dir ($env:CW_LOG + '.ps1')
[IO.File]::WriteAllText($listener, @"
Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @'
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;
public class CwListener : NativeWindow {
    readonly string log;
    public CwListener(string path) { log = path; CreateHandle(new CreateParams()); }
    protected override void WndProc(ref Message m) {
        if (m.Msg == 0x1A) File.AppendAllText(log, Marshal.PtrToStringUni(m.LParam) + "\r\n");
        base.WndProc(ref m);
    }
}
'@
`$window = New-Object CwListener '$log'
[IO.File]::WriteAllText('$log', "ready``r``n")
[System.Windows.Forms.Application]::Run()
"@)
Remove-Item -Force -ErrorAction SilentlyContinue $log
Start-Process powershell -WindowStyle Hidden -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $listener
for ($i = 0; $i -lt 120 -and -not (Test-Path $log); $i++) { Start-Sleep -Milliseconds 500 }
if (-not (Test-Path $log)) { throw 'the listener did not start' }
