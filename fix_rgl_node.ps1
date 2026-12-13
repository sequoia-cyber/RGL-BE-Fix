$ErrorActionPreference = 'SilentlyContinue'
$ROOT = Split-Path -Parent $MyInvocation.MyCommand.Path
$LOG  = Join-Path $ROOT 'fix-log.txt'
$HOSTNAME = 'gamedownloads-rockstargames-com.akamaized.net'
$GOOD = @('23.216.153.88', '23.216.153.70')

function Log([string]$s) {
    $line = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $s
    Write-Host $line
    Add-Content -Path $LOG -Value $line -Encoding UTF8
}

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$admin = (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { Log '未获得管理员权限，未做任何修改。'; exit 1 }


$script:mutex = New-Object System.Threading.Mutex($false, 'Local\RGLBE_RGLNode')
if (-not $script:mutex.WaitOne(0)) { Write-Host '已有实例在运行，本次退出。'; exit 0 }
Log '=== 修复 RGL 下载节点（管理员）==='

$hosts = 'C:\Windows\System32\drivers\etc\hosts'
$backup = $hosts + '.bak.' + (Get-Date -Format yyyyMMddHHmmss)
Copy-Item $hosts $backup -Force
Log ('hosts 已备份：{0}' -f $backup)

$lines = Get-Content $hosts | Where-Object { $_ -notmatch [regex]::Escape($HOSTNAME) }
$lines += ''
foreach ($ip in $GOOD) { $lines += ($ip + ' ' + $HOSTNAME) }
[IO.File]::WriteAllText($hosts, ($lines -join "`r`n") + "`r`n", [Text.Encoding]::ASCII)
Log ('已写入节点：{0}' -f ($GOOD -join ', '))

& ipconfig /flushdns | Out-Null
Log 'DNS 缓存已刷新。'

$game = Get-Process -Name 'GTA5_Enhanced' -ErrorAction SilentlyContinue
if ($game) {
    Log '检测到游戏正在运行：只改 hosts，不重启 RGL。下次启动游戏即生效。'
} else {
    foreach ($n in @('Launcher','LauncherPatcher','RockstarSteamHelper','RockstarErrorHandler','PlayGTAV')) {
        Get-Process -Name $n -ErrorAction SilentlyContinue | ForEach-Object {
            Log ('结束 {0} (pid {1})' -f $n, $_.Id)
            Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue
        }
    }
    Start-Sleep -Seconds 3
    $rgl = $null
    foreach ($p in @('E:\rockstars games','C:\Program Files\Rockstar Games\Launcher','C:\Program Files (x86)\Rockstar Games\Launcher')) {
        if (Test-Path (Join-Path $p 'Launcher.exe')) { $rgl = Join-Path $p 'Launcher.exe'; break }
    }
    if ($rgl) { Start-Process $rgl; Log ('RGL 已重启：{0}' -f $rgl) }
    else { Log '未找到 Launcher.exe，请手动启动。' }
}

Log '完成。恢复方法：删除 hosts 中上述两行，或用 .bak 备份还原。'
