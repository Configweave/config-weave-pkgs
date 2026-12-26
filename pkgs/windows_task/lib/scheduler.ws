// The PowerShell that reads and writes Task Scheduler, through the scripting
// objects of the Schedule.Service COM class. The host `com` module could
// call them too, but it drops the text of an error, and a wrong password
// would then read only "Exception occurred".

// The connection, and the folders of the task tree. Get-CwFolder gives $null
// only for a folder that does not exist: every other failure throws.
fn tree() -> string {
    "$service = New-Object -ComObject Schedule.Service\n" +
    "$service.Connect()\n" +
    "function Test-CwNotFound($e) {{ @(-2147024894, -2147024893) -contains $e.Exception.GetBaseException().HResult }}\n" +
    "function Get-CwFolder([string]$path) {{\n" +
    "  try {{ return $service.GetFolder($path) }} catch {{ if (Test-CwNotFound $_) {{ return $null }}; throw }}\n" +
    "}}\n" +
    "function New-CwFolder([string]$path) {{\n" +
    "  $folder = $service.GetFolder('\\')\n" +
    "  $at = ''\n" +
    "  foreach ($name in $path.Split('\\')) {{\n" +
    "    if ($name -eq '') {{ continue }}\n" +
    "    $at += '\\' + $name\n" +
    "    $next = Get-CwFolder $at\n" +
    "    if ($null -eq $next) {{\n" +
    "      try {{ [void]$folder.CreateFolder($name, $null) }} catch {{ if ($null -eq (Get-CwFolder $at)) {{ throw }} }}\n" +
    "      $next = $service.GetFolder($at)\n" +
    "    }}\n" +
    "    $folder = $next\n" +
    "  }}\n" +
    "  return $folder\n" +
    "}}\n"
}

// An account as its SID, so that two spellings of one account are equal. An
// account that does not exist gives ''.
fn accounts() -> string {
    "function CwSid([string]$a) {{\n" +
    "  if ($a -eq '') {{ return '' }}\n" +
    "  if ($a -match '^S-1-[0-9-]+$') {{ return $a.ToUpper() }}\n" +
    "  if ($a -ieq 'LocalSystem' -or $a -ieq '.\\LocalSystem') {{ return 'S-1-5-18' }}\n" +
    "  if ($a.StartsWith('.\\')) {{ $a = $env:COMPUTERNAME + $a.Substring(1) }}\n" +
    "  try {{ return (New-Object System.Security.Principal.NTAccount($a)).Translate([System.Security.Principal.SecurityIdentifier]).Value }}\n" +
    "  catch [System.Security.Principal.IdentityNotMappedException] {{ return '' }}\n" +
    "}}\n" +
    "function CwName([string]$sid) {{\n" +
    "  return (New-Object System.Security.Principal.SecurityIdentifier($sid)).Translate([System.Security.Principal.NTAccount]).Value\n" +
    "}}\n"
}

// LsaEnumerateAccountRights / LsaAddAccountRights, for SeBatchLogonRight.
// Task Scheduler registers a task whose account lacks the right, and the
// task then fails to start.
fn lsa_type() -> string {
    "if (-not ('CwLsa' -as [type])) {{ Add-Type -TypeDefinition @'\n" +
    "using System;\n" +
    "using System.Runtime.InteropServices;\n" +
    "using System.Security.Principal;\n" +
    "public static class CwLsa {{\n" +
    "  [StructLayout(LayoutKind.Sequential)] struct LSA_UNICODE_STRING {{ public ushort Length; public ushort MaximumLength; public IntPtr Buffer; }}\n" +
    "  [StructLayout(LayoutKind.Sequential)] struct LSA_OBJECT_ATTRIBUTES {{ public int Length; public IntPtr RootDirectory; public IntPtr ObjectName; public int Attributes; public IntPtr SecurityDescriptor; public IntPtr SecurityQualityOfService; }}\n" +
    "  [DllImport(\"advapi32.dll\")] static extern uint LsaOpenPolicy(IntPtr system, ref LSA_OBJECT_ATTRIBUTES attrs, int access, out IntPtr handle);\n" +
    "  [DllImport(\"advapi32.dll\")] static extern uint LsaAddAccountRights(IntPtr handle, byte[] sid, LSA_UNICODE_STRING[] rights, int count);\n" +
    "  [DllImport(\"advapi32.dll\")] static extern uint LsaEnumerateAccountRights(IntPtr handle, byte[] sid, out IntPtr rights, out int count);\n" +
    "  [DllImport(\"advapi32.dll\")] static extern uint LsaFreeMemory(IntPtr p);\n" +
    "  [DllImport(\"advapi32.dll\")] static extern uint LsaClose(IntPtr h);\n" +
    "  [DllImport(\"advapi32.dll\")] static extern int LsaNtStatusToWinError(uint status);\n" +
    "  static IntPtr Open() {{\n" +
    "    LSA_OBJECT_ATTRIBUTES a = new LSA_OBJECT_ATTRIBUTES();\n" +
    "    IntPtr h; uint st = LsaOpenPolicy(IntPtr.Zero, ref a, 0x00000800 | 0x00000010, out h);\n" +
    "    if (st != 0) throw new System.ComponentModel.Win32Exception(LsaNtStatusToWinError(st));\n" +
    "    return h;\n" +
    "  }}\n" +
    "  static byte[] Sid(string sid) {{ SecurityIdentifier s = new SecurityIdentifier(sid); byte[] b = new byte[s.BinaryLength]; s.GetBinaryForm(b, 0); return b; }}\n" +
    "  public static bool Has(string sid, string right) {{\n" +
    "    IntPtr h = Open();\n" +
    "    try {{\n" +
    "      IntPtr p; int n; uint st = LsaEnumerateAccountRights(h, Sid(sid), out p, out n);\n" +
    "      if (st == 0xC0000034) return false;\n" +
    "      if (st != 0) throw new System.ComponentModel.Win32Exception(LsaNtStatusToWinError(st));\n" +
    "      try {{\n" +
    "        int size = Marshal.SizeOf(typeof(LSA_UNICODE_STRING));\n" +
    "        for (int i = 0; i < n; i++) {{\n" +
    "          LSA_UNICODE_STRING u = (LSA_UNICODE_STRING)Marshal.PtrToStructure(new IntPtr(p.ToInt64() + i * size), typeof(LSA_UNICODE_STRING));\n" +
    "          if (Marshal.PtrToStringUni(u.Buffer, u.Length / 2) == right) return true;\n" +
    "        }}\n" +
    "        return false;\n" +
    "      }} finally {{ LsaFreeMemory(p); }}\n" +
    "    }} finally {{ LsaClose(h); }}\n" +
    "  }}\n" +
    "  public static void Add(string sid, string right) {{\n" +
    "    IntPtr h = Open();\n" +
    "    try {{\n" +
    "      LSA_UNICODE_STRING u = new LSA_UNICODE_STRING();\n" +
    "      u.Buffer = Marshal.StringToHGlobalUni(right); u.Length = (ushort)(right.Length * 2); u.MaximumLength = (ushort)(u.Length + 2);\n" +
    "      try {{\n" +
    "        uint st = LsaAddAccountRights(h, Sid(sid), new LSA_UNICODE_STRING[] {{ u }}, 1);\n" +
    "        if (st != 0) throw new System.ComponentModel.Win32Exception(LsaNtStatusToWinError(st));\n" +
    "      }} finally {{ Marshal.FreeHGlobal(u.Buffer); }}\n" +
    "    }} finally {{ LsaClose(h); }}\n" +
    "  }}\n" +
    "}}\n" +
    "'@ }}\n"
}

// Set-CwWanted writes what the step names into a task definition and leaves
// the rest as it is. CwTriggers and CwActions describe a definition as text.
// The wanted side goes through a scratch definition and the same two
// functions, so the defaults of Windows are equal on both sides. A time in UTC
// reads back as local time with an offset, so CwText compares the instant.
// Triggers are a set, and actions run in their order.
//
// Setting DaysOfMonth or WeeksOfMonth clears RunOnLast..., so that comes last.
// A lost value would be lost on both sides and look equal, so Set-CwWanted
// reads the numbers and flags back.
fn definition() -> string {
    "$drift = New-Object System.Collections.Generic.List[string]\n" +
    "$unknown = New-Object System.Collections.Generic.List[string]\n" +
    "function Set-CwWanted($d) {{\n" +
    "  if ($spec.description -ne '') {{ $d.RegistrationInfo.Description = $spec.description }}\n" +
    "  foreach ($p in $spec.settings.PSObject.Properties) {{\n" +
    "    if ($p.Value -is [string] -and $p.Value -eq '') {{ $d.Settings.($p.Name) = $null }} else {{ $d.Settings.($p.Name) = $p.Value }}\n" +
    "  }}\n" +
    "  foreach ($p in $spec.idle_settings.PSObject.Properties) {{ $d.Settings.IdleSettings.($p.Name) = $p.Value }}\n" +
    "  if ($null -ne $spec.triggers) {{\n" +
    "    $d.Triggers.Clear()\n" +
    "    foreach ($w in $spec.triggers) {{\n" +
    "      $t = $d.Triggers.Create($w.type)\n" +
    "      foreach ($p in @($w.props.PSObject.Properties | Sort-Object {{ $_.Name -like 'RunOnLast*' }})) {{ $t.($p.Name) = $p.Value }}\n" +
    "      foreach ($p in $w.props.PSObject.Properties) {{\n" +
    "        $got = $t.($p.Name)\n" +
    "        if ($p.Value -is [bool]) {{ $kept = [bool]$got -eq $p.Value }} elseif ($p.Value -is [string]) {{ $kept = $true }} else {{ $kept = ($got -band $p.Value) -eq $p.Value }}\n" +
    "        if (-not $kept) {{ throw ('Task Scheduler took ' + $p.Name + ' = ' + $p.Value + ' as ' + $got) }}\n" +
    "      }}\n" +
    "      if ($w.repeat_every -ne '') {{ $t.Repetition.Interval = $w.repeat_every }}\n" +
    "      if ($w.repeat_for -ne '') {{ $t.Repetition.Duration = $w.repeat_for }}\n" +
    "      if ($w.user -ne '') {{\n" +
    "        $sid = CwSid $w.user\n" +
    "        if ($sid -eq '') {{ $unknown.Add($w.user) }} else {{ $t.UserId = CwName $sid }}\n" +
    "      }}\n" +
    "    }}\n" +
    "  }}\n" +
    "  if ($null -ne $spec.actions) {{\n" +
    "    $d.Actions.Clear()\n" +
    "    foreach ($w in $spec.actions) {{\n" +
    "      $a = $d.Actions.Create(0)\n" +
    "      $a.Path = $w.path\n" +
    "      if ($w.arguments -ne '') {{ $a.Arguments = $w.arguments }}\n" +
    "      if ($w.working_directory -ne '') {{ $a.WorkingDirectory = $w.working_directory }}\n" +
    "    }}\n" +
    "  }}\n" +
    "}}\n" +
    "function CwText($v) {{\n" +
    "  if ($v -is [string] -and $v -match '^P[0-9T]') {{ return 'sec ' + [Xml.XmlConvert]::ToTimeSpan($v).TotalSeconds }}\n" +
    "  if ($v -is [string] -and $v -match '^\\d{{4}}-\\d\\d-\\d\\dT.*(Z|[+-]\\d\\d:\\d\\d)$') {{ return [DateTimeOffset]::Parse($v, [Globalization.CultureInfo]::InvariantCulture).UtcDateTime.ToString('s') + 'Z' }}\n" +
    "  return [string]$v\n" +
    "}}\n" +
    "function CwTriggers($d) {{\n" +
    "  $names = @{{\n" +
    "    0 = 'Subscription', 'Delay'; 1 = @('RandomDelay'); 2 = 'DaysInterval', 'RandomDelay'; 3 = 'DaysOfWeek', 'WeeksInterval', 'RandomDelay'\n" +
    "    4 = 'MonthsOfYear', 'RandomDelay'; 5 = 'DaysOfWeek', 'MonthsOfYear', 'RandomDelay'; 8 = @('Delay'); 9 = @('Delay')\n" +
    "  }}\n" +
    "  $all = foreach ($t in $d.Triggers) {{\n" +
    "    $type = [int]$t.Type\n" +
    "    $f = @([string]$type)\n" +
    "    foreach ($n in 'Enabled', 'StartBoundary', 'EndBoundary', 'ExecutionTimeLimit') {{ $f += CwText $t.$n }}\n" +
    "    $f += CwText $t.Repetition.Interval\n" +
    "    $f += CwText $t.Repetition.Duration\n" +
    "    if ($t.Repetition.Interval) {{ $f += CwText $t.Repetition.StopAtDurationEnd }}\n" +
    "    foreach ($n in $names[$type]) {{ $f += CwText $t.$n }}\n" +
    "    if ($type -eq 4) {{ $f += [string]($t.DaysOfMonth -band 0x7fffffff); $f += [string]($t.RunOnLastDayOfMonth -or $t.DaysOfMonth -lt 0) }}\n" +
    "    if ($type -eq 5) {{ $f += [string]($t.WeeksOfMonth -band 15); $f += [string]($t.RunOnLastWeekOfMonth -or ($t.WeeksOfMonth -band 16) -ne 0) }}\n" +
    "    if ($type -eq 9) {{ $f += CwSid $t.UserId }}\n" +
    "    ConvertTo-Json -Compress $f\n" +
    "  }}\n" +
    "  return (@($all) | Sort-Object) -join \"`n\"\n" +
    "}}\n" +
    "function CwActions($d) {{\n" +
    "  $all = foreach ($a in $d.Actions) {{\n" +
    "    if ([int]$a.Type -ne 0) {{ 'type ' + $a.Type; continue }}\n" +
    "    ConvertTo-Json -Compress @(([string]$a.Path).ToLowerInvariant(), [string]$a.Arguments, ([string]$a.WorkingDirectory).ToLowerInvariant())\n" +
    "  }}\n" +
    "  return @($all) -join \"`n\"\n" +
    "}}\n"
}

// Finds the task and lists in $drift what differs from the step. $logon is
// TASK_LOGON_PASSWORD (1), _S4U (2), _INTERACTIVE_TOKEN (3) or
// _SERVICE_ACCOUNT (5).
fn plan() -> string {
    "$path = $spec.folder.TrimEnd('\\') + '\\' + $spec.name\n" +
    "$task = $null\n" +
    "$folder = Get-CwFolder $spec.folder\n" +
    "if ($null -ne $folder) {{ try {{ $task = $folder.GetTask($spec.name) }} catch {{ if (-not (Test-CwNotFound $_)) {{ throw }} }} }}\n" +
    "if ($null -eq $task -and $null -eq $spec.actions) {{ throw ('the task ' + $path + ' does not exist, and no actions were given to create it') }}\n" +
    "if ($null -eq $task -and $spec.user -eq '') {{ $spec.user = 'S-1-5-18' }}\n" +
    "$sid = ''\n" +
    "$logon = 0\n" +
    "$builtin = $false\n" +
    "if ($spec.user -ne '') {{\n" +
    "  $sid = CwSid $spec.user\n" +
    "  if ($sid -eq '') {{ $unknown.Add($spec.user) }} else {{\n" +
    "    $builtin = @('S-1-5-18', 'S-1-5-19', 'S-1-5-20') -contains $sid\n" +
    "    if ($spec.logon_type -eq 'password') {{ $logon = 1 }}\n" +
    "    elseif ($spec.logon_type -eq 's4u') {{ $logon = 2 }}\n" +
    "    elseif ($spec.logon_type -eq 'interactive') {{ $logon = 3 }}\n" +
    "    elseif ($builtin) {{ $logon = 5 }}\n" +
    "    elseif ($spec.user.EndsWith('$') -or $env:CW_PASSWORD) {{ $logon = 1 }}\n" +
    "    else {{ throw ('the account ' + $spec.user + ' needs a password, or logon_type = :s4u or :interactive') }}\n" +
    "    if ($builtin -and $logon -ne 5) {{ throw ('the built-in account ' + $spec.user + ' takes no logon_type') }}\n" +
    "    if ($builtin -and $env:CW_PASSWORD) {{ throw ('the built-in account ' + $spec.user + ' takes no password') }}\n" +
    "  }}\n" +
    "}}\n" +
    "$want = $service.NewTask(0)\n" +
    "Set-CwWanted $want\n" +
    "if ($null -ne $task) {{\n" +
    "  $have = $task.Definition\n" +
    "  if ($spec.description -ne '' -and ([string]$have.RegistrationInfo.Description).Replace(\"`r`n\", \"`n\") -cne $spec.description) {{ $drift.Add('description') }}\n" +
    "  foreach ($p in $spec.settings.PSObject.Properties) {{ if ((CwText $have.Settings.($p.Name)) -cne (CwText $want.Settings.($p.Name))) {{ $drift.Add($p.Name) }} }}\n" +
    "  foreach ($p in $spec.idle_settings.PSObject.Properties) {{ if ($have.Settings.IdleSettings.($p.Name) -ne $p.Value) {{ $drift.Add($p.Name) }} }}\n" +
    "  if ($null -ne $spec.triggers -and (CwTriggers $have) -cne (CwTriggers $want)) {{ $drift.Add('triggers') }}\n" +
    "  if ($null -ne $spec.actions -and (CwActions $have) -cne (CwActions $want)) {{ $drift.Add('actions') }}\n" +
    "  if ($sid -ne '') {{\n" +
    "    if ((CwSid $have.Principal.UserId) -ne $sid) {{ $drift.Add('user') }}\n" +
    "    if ([int]$have.Principal.LogonType -ne $logon) {{ $drift.Add('logon_type') }}\n" +
    "    if ($logon -eq 1 -and $spec.revision_stale) {{ $drift.Add('password_revision') }}\n" +
    "  }}\n" +
    "  if ($spec.run_level -ge 0 -and [int]$have.Principal.RunLevel -ne $spec.run_level) {{ $drift.Add('run_level') }}\n" +
    "}}\n" +
    "$right = $logon -eq 1 -or $logon -eq 2\n" +
    "if ($right -and -not [CwLsa]::Has($sid, 'SeBatchLogonRight')) {{ $drift.Add('batch logon right') }}\n"
}

// Brings the task to the plan. A task that needs only `enabled` is switched
// without registering it again, which would need its password.
fn register() -> string {
    "if ($unknown.Count -gt 0) {{ throw ('cannot resolve the account ' + ($unknown -join ', ')) }}\n" +
    "if ($drift.Contains('batch logon right')) {{ [CwLsa]::Add($sid, 'SeBatchLogonRight') }}\n" +
    "if ($null -ne $task) {{\n" +
    "  $rest = @($drift | Where-Object {{ $_ -ne 'batch logon right' }})\n" +
    "  if ($rest.Count -eq 0) {{ exit 0 }}\n" +
    "  if ($rest.Count -eq 1 -and $rest[0] -eq 'Enabled') {{ $task.Enabled = $spec.settings.Enabled; exit 0 }}\n" +
    "  $def = $task.Definition\n" +
    "}} else {{\n" +
    "  $folder = New-CwFolder $spec.folder\n" +
    "  $def = $service.NewTask(0)\n" +
    "}}\n" +
    "Set-CwWanted $def\n" +
    "$user = $null\n" +
    "if ($sid -ne '') {{\n" +
    "  $user = CwName $sid\n" +
    "  if ($def.Principal.GroupId) {{ $def.Principal.GroupId = $null }}\n" +
    "  $def.Principal.UserId = $user\n" +
    "  $def.Principal.LogonType = $logon\n" +
    "}} else {{\n" +
    "  $logon = [int]$def.Principal.LogonType\n" +
    "  if ($logon -eq 1) {{\n" +
    "    $user = CwName (CwSid $def.Principal.UserId)\n" +
    "    if (-not $user.EndsWith('$')) {{ throw ('the task ' + $path + ' runs with a stored password, which Windows needs again for this change: give user and password') }}\n" +
    "  }}\n" +
    "}}\n" +
    "if ($spec.run_level -ge 0) {{ $def.Principal.RunLevel = $spec.run_level }}\n" +
    "$secret = $null\n" +
    "if (($logon -eq 1 -or $logon -eq 2) -and $env:CW_PASSWORD) {{ $secret = $env:CW_PASSWORD }}\n" +
    "try {{ [void]$folder.RegisterTaskDefinition($spec.name, $def, 6, $user, $secret, $logon, $null) }} catch {{\n" +
    "  if ($logon -eq 2 -and $null -eq $secret -and $_.Exception.GetBaseException().HResult -eq -2147024891) {{ throw 'Windows refused to register the :s4u task without a password: give user and password, which it checks and does not store' }}\n" +
    "  throw\n" +
    "}}\n"
}
