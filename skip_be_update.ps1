$ErrorActionPreference = 'SilentlyContinue'
$ROOT = Split-Path -Parent $MyInvocation.MyCommand.Path
$LOG  = Join-Path $ROOT 'fix-log.txt'
$HOSTS = 'C:\Windows\System32\drivers\etc\hosts'
$DOMAINS = @('cdn.battleye.com','battleye.b-cdn.net')

function Log([string]$s) {
    $line = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $s
    Write-Host $line
    Add-Content -Path $LOG -Value $line -Encoding UTF8
}

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$admin = (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { Log '需要管理员（bat 会自动提权）。'; exit 1 }
if (Get-Process -Name GTA5_Enhanced -ErrorAction SilentlyContinue) { Log '游戏已在运行，不做操作。'; exit 0 }

$script:mutex = New-Object System.Threading.Mutex($false, 'Local\RGLBE_Skip')
if (-not $script:mutex.WaitOne(0)) { Write-Host '已有实例在运行，本次退出。'; exit 0 }

Add-Type -Namespace Native -Name U -MemberDefinition @'
[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string w);
[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, System.Text.StringBuilder s, int m);
[DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr p, EnumProc cb, IntPtr l);
[DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
public delegate bool EnumProc(IntPtr h, IntPtr p);
'@

function Get-Text([IntPtr]$h) {
    $sb = New-Object System.Text.StringBuilder 256
    [void][Native.U]::GetWindowText($h, $sb, 256)
    return $sb.ToString()
}

$script:yes = New-Object System.Collections.ArrayList
function Click-Yes {
    foreach ($title in @('BattlEye Launcher','BattlEye')) {
        $dlg = [Native.U]::FindWindow('#32770', $title)
        if ($dlg -eq [IntPtr]::Zero) { continue }
        $script:yes.Clear()
        $cb = [Native.U+EnumProc]{ param($h,$p); $t = Get-Text $h; if ($t -match '^是') { [void]$script:yes.Add($h) }; return $true }
        [void][Native.U]::EnumChildWindows($dlg, $cb, [IntPtr]::Zero)
        if ($script:yes.Count -gt 0) {
            [void][Native.U]::SendMessage($script:yes[0], 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)
            Log '已自动点「是」，跳过更新进游戏。'
            return $true
        }
    }
    return $false
}

function Set-Block([bool]$on) {
    Copy-Item $HOSTS ($HOSTS + '.bak.' + (Get-Date -Format yyyyMMddHHmmss)) -Force
    $lines = Get-Content $HOSTS | Where-Object { $_ -notmatch 'battleye' }
    if ($on) { foreach ($d in $DOMAINS) { $lines += ('127.0.0.1 ' + $d) } }
    [IO.File]::WriteAllText($HOSTS, (($lines -join "`r`n") + "`r`n"), [Text.Encoding]::ASCII)
    & ipconfig /flushdns | Out-Null
    if ($on) { Log 'BE 更新域名已指向 127.0.0.1，更新会立即失败。' } else { Log '已恢复 BE 域名解析。' }
}

Log '=== 跳过 BE 更新（目标 5 秒内弹失败框）==='
Set-Block $true

foreach ($n in @('GTA5_Enhanced_BE','Launcher','LauncherPatcher','RockstarSteamHelper','RockstarErrorHandler','PlayGTAV')) {
    Get-Process -Name $n -ErrorAction SilentlyContinue | ForEach-Object { Log ('结束 {0} (pid {1})' -f $n, $_.Id); Stop-Process -Id $_.Id -Force }
}
Start-Sleep -Seconds 2
Start-Process 'steam://run/3240220'
Log '已启动，等待失败弹窗…'

$deadline = (Get-Date).AddSeconds(75)
$ok = $false
while ((Get-Date) -lt $deadline) {
    Start-Sleep -Milliseconds 500
    $null = Click-Yes
    $game = Get-Process -Name GTA5_Enhanced -ErrorAction SilentlyContinue
    if ($game -and $game.MainWindowTitle -and $game.MainWindowTitle -notmatch 'ERR_NO_LAUNCHER') { Log ('游戏已进入：{0}' -f $game.MainWindowTitle); $ok = $true; break }
}

Set-Block $false
if ($ok) { Log '完成，BE 更新被跳过。' } else { Log '75 秒内未进入游戏，请重试或手动点「是」。' }
