$ErrorActionPreference = 'SilentlyContinue'
$ROOT = Split-Path -Parent $MyInvocation.MyCommand.Path
$LOG  = Join-Path $ROOT 'fix-log.txt'
$BE   = 'D:\SteamLibrary\steamapps\common\Grand Theft Auto V Enhanced\GTA5_Enhanced_BE.exe'
$RULE = 'BE-Update-Block'

function Log([string]$s) {
    $line = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $s
    Write-Host $line
    Add-Content -Path $LOG -Value $line -Encoding UTF8
}

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$admin = (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { Log '需要管理员（bat 会自动提权）。'; exit 1 }
if (Get-Process -Name GTA5_Enhanced -ErrorAction SilentlyContinue) { Log '游戏已在运行，不做操作。'; exit 0 }

Log '=== 跳过 BE 更新：阻断更新流量，让失败弹窗立即出现 ==='

# 1) 删旧规则
& netsh advfirewall firewall delete rule name="$RULE" | Out-Null

# 2) 阻断 BE 启动器出站（只挡更新，不影响本地启动游戏）
if (Test-Path $BE) {
    & netsh advfirewall firewall add rule name="$RULE" dir=out action=block program="$BE" enable=yes profile=any | Out-Null
    Log ('已阻断出站：{0}' -f $BE)
} else { Log '找不到 GTA5_Enhanced_BE.exe，跳过防火墙规则。' }

# 3) 证书吊销检查（保住 TLS 不挂死）
$key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\WinTrust\Trust Providers\Software Publishing'
Set-ItemProperty -Path $key -Name State -Value 146432 -Type DWord
Log '证书吊销检查已关闭。'

# 4) 清卡死进程（保留游戏主进程判断）
foreach ($n in @('GTA5_Enhanced_BE','Launcher','LauncherPatcher','RockstarSteamHelper','RockstarErrorHandler','PlayGTAV')) {
    Get-Process -Name $n -ErrorAction SilentlyContinue | ForEach-Object {
        Log ('结束 {0} (pid {1})' -f $n, $_.Id)
        Stop-Process -Id $_.Id -Force
    }
}
Start-Sleep -Seconds 2

# 5) 启动并盯弹窗
Start-Process 'steam://run/3240220'
Log '已启动，等待失败弹窗（目标 5-20 秒）…'
$ws = New-Object -ComObject WScript.Shell
$deadline = (Get-Date).AddSeconds(90)
$clicked = $false
while ((Get-Date) -lt $deadline) {
    Start-Sleep -Seconds 1
    $game = Get-Process -Name GTA5_Enhanced -ErrorAction SilentlyContinue
    if ($game -and $game.MainWindowTitle -notmatch 'ERR_NO_LAUNCHER') {
        Log ('游戏已进入：{0}' -f $game.MainWindowTitle)
        exit 0
    }
    $w = Get-Process -ErrorAction SilentlyContinue |
        Where-Object { $_.MainWindowTitle -like '*BattlEye*' } |
        Select-Object -First 1
    if ($w) {
        $ws.AppActivate($w.Id) | Out-Null
        Start-Sleep -Milliseconds 250
        $ws.SendKeys('{ENTER}')
        if (-not $clicked) { Log ('检测到 BattlEye 窗口，已按「是」跳过更新（{0}）' -f (Get-Date -Format HH:mm:ss)); $clicked = $true }
    }
}
Log '90 秒内未进入游戏。'

# 6) 自动撤销阻断，避免影响日后正常更新
& netsh advfirewall firewall delete rule name="$RULE" | Out-Null
Log '已撤销 BE 联网阻断规则（下次更新恢复正常）。'
