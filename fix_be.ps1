$ErrorActionPreference = 'SilentlyContinue'
$ROOT = Split-Path -Parent $MyInvocation.MyCommand.Path
$LOG  = Join-Path $ROOT 'fix-log.txt'
$APP  = '3240220'
$BECACHE = Join-Path $env:LOCALAPPDATA 'BattlEye\paradiseenhanced'

function Log([string]$s) {
    $line = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $s
    Write-Host $line
    Add-Content -Path $LOG -Value $line -Encoding UTF8
}

function Stop-Stuck {
    foreach ($n in @('GTA5_Enhanced_BE','Launcher','LauncherPatcher','RockstarSteamHelper','RockstarErrorHandler','PlayGTAV')) {
        Get-Process -Name $n -ErrorAction SilentlyContinue | ForEach-Object {
            Log ('结束 {0} (pid {1})' -f $n, $_.Id)
            Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue
        }
    }
    Start-Sleep -Seconds 2
}

function Clear-BECache {
    if (Test-Path $BECACHE) {
        $bak = Join-Path (Split-Path -Parent $BECACHE) ('paradiseenhanced_bak_' + (Get-Date -Format yyyyMMdd-HHmmss))
        Move-Item $BECACHE $bak -Force
        Log ('BE 缓存已移走：{0}' -f $bak)
    }
}

function Enable-NoRevocation {
    $key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\WinTrust\Trust Providers\Software Publishing'
    $old = (Get-ItemProperty $key -Name State -ErrorAction SilentlyContinue).State
    if ($old -ne 146432) {
        Set-ItemProperty -Path $key -Name State -Value 146432 -Type DWord
        Log ('已关闭证书吊销检查（原值 {0}），BE 的 TLS 不再挂死' -f $old)
    }
}

function Accept-UpdateDialog {
    $ws = New-Object -ComObject WScript.Shell -ErrorAction SilentlyContinue
    if (-not $ws) { return $false }
    $w = Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -eq 'BattlEye Launcher' } | Select-Object -First 1
    if ($w) {
        $ws.AppActivate($w.Id) | Out-Null
        Start-Sleep -Milliseconds 400
        $ws.SendKeys('{ENTER}')
        Log '检测到「BattlEye 无法更新，是否仍要启动」弹窗，已自动选择「是」。'
        return $true
    }
    return $false
}

function Test-Passed {
    $listen = Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | Where-Object { $_.LocalPort -in 61475,61478 }
    $game = Get-Process -Name GTA5_Enhanced -ErrorAction SilentlyContinue
    return [bool]($listen -or $game)
}

function Watch([int]$seconds) {
    Log ('监控 {0} 秒，每 20 秒报一次进度…' -f $seconds)
    $start = Get-Date
    $last = 0
    while (((Get-Date) - $start).TotalSeconds -lt $seconds) {
        Start-Sleep -Seconds 10
        $null = Accept-UpdateDialog
        if (Test-Passed) { Log '通过：BE 已监听 61475 或游戏主进程已启动。'; return $true }
        $elapsed = [int]((Get-Date) - $start).TotalSeconds
        if ($elapsed -ge $last + 20) {
            $last = $elapsed
            $be = Get-Process -Name GTA5_Enhanced_BE -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($be) { $io = (Get-Counter '\Process(GTA5_Enhanced_BE)\IO Data Bytes/sec' -ErrorAction SilentlyContinue).CounterSamples[0].CookedValue } else { $io = 0 }
            $state = if ($be) { 'BE更新中 IO={0}B/s' -f [int]$io } else { '等待游戏启动' }
            Log ('  {0}s: {1}' -f $elapsed, $state)
        }
    }
    return $false
}

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$admin = (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { Log '需要管理员权限（bat 会自动提权）。'; exit 1 }
if (Get-Process -Name GTA5_Enhanced -ErrorAction SilentlyContinue) { Log 'GTA5_Enhanced 正在运行，不打断游戏。'; exit 0 }

$script:mutex = New-Object System.Threading.Mutex($false, 'Local\RGLBE_FixBE')
if (-not $script:mutex.WaitOne(0)) { Write-Host '已有实例在运行，本次退出。'; exit 0 }

Log '=== BE 快速修复（不动游戏文件，目标 <3 分钟）==='
Enable-NoRevocation
Stop-Stuck
Clear-BECache
Start-Process ('steam://run/' + $APP)
Log '已启动游戏，开始监控。'
if (Watch 100) { Log '快速修复成功。'; exit 0 }

Log '快速修复未过，重启启动器再试一次。'
Stop-Stuck
Clear-BECache
Start-Process ('steam://run/' + $APP)
if (Watch 100) { Log '第二次尝试成功。'; exit 0 }

Log '快修两次未过。需要完整重置请运行主工具菜单 7，或开加速器 TUN 模式。'
