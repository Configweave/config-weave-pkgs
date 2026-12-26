use value
use shell
fn verify(facts: Value) -> Result[bool, string] {
    let out = shell::powershell("whoami; 'session ' + (Get-Process -Id $PID).SessionId; [Environment]::UserInteractive; quser 2>&1 | Out-String; (Get-Process explorer,LogonUI -ErrorAction SilentlyContinue | ForEach-Object {{ $_.Name + $_.SessionId }}) -join ','; whoami /priv | Out-String; $k = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SYSTEM\\CurrentControlSet\\Control\\Session Manager\\Environment'); $k.GetValueKind('Path'); $k.GetValue('Path', $null, 'DoNotExpandEnvironmentNames'); [Microsoft.Win32.Registry]::Users.GetSubKeyNames() -join ','; $k = [Microsoft.Win32.Registry]::Users.OpenSubKey('S-1-5-20\\Environment'); $k.GetValueNames() -join ','", Value::Null)?
    Err(out.stdout + out.stderr)
}
