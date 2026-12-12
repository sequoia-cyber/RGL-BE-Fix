$ErrorActionPreference = 'SilentlyContinue'

# RGL / BattlEye 更新卡住修复工具
# 保护规则：检测到游戏进程正在运行 -> 所有修复菜单只提示，不结束任何进程。

$ROOT     = Split-Path -Parent $MyInvocation.MyCommand.Path
$LOG      = Join-Path $ROOT 'fix-log.txt'
$GAMEAPP  = '3240220'
$BECACHE  = Join-Path $env:LOCALAPPDATA 'BattlEye\paradiseenhanced'
$RGLLOG   = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Rockstar Games\Launcher\launcher.log'
$RGLHOST  = 'gamedownloads-rockstargames-com.akamaized.net'
$BEHOST   = 'cdn.battleye.com'

function Log([string]$s) {
    $line = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $s
    Write-Host $line
    Add-Content -Path $LOG -Value $line -Encoding UTF8
}

function Is-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    return (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-RglDir {
    foreach ($p in @('E:\rockstars games','C:\Program Files\Rockstar Games\Launcher','C:\Program Files (x86)\Rockstar Games\Launcher')) {
        if (Test-Path (Join-Path $p 'Launcher.exe')) { return $p }
    }
    $p = Get-CimInstance Win32_Process -Filter "Name='Launcher.exe'" | Select-Object -First 1 -ExpandProperty ExecutablePath
    if ($p) { return (Split-Path -Parent $p) }
    return $null
}

function Test-GameRunning {
    $names = @('GTA5_Enhanced')
    $p = Get-Process -Name $names -ErrorAction SilentlyContinue
    if ($p) {
        Log ('游戏正在运行（{0}），跳过所有会结束进程的操作。' -f (($p | ForEach-Object Name) -join ', '))
        return $true
    }
    return $false
}

function Stop-Rgl {
    foreach ($n in @('Launcher','LauncherPatcher','RockstarSteamHelper','RockstarErrorHandler','PlayGTAV')) {
        Get-Process -Name $n -ErrorAction SilentlyContinue | ForEach-Object {
            Log ('结束 {0} (pid {1})' -f $n, $_.Id)
            Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue
        }
    }
    Start-Sleep -Seconds 3
}

function Stop-BE {
    Get-Process -Name 'GTA5_Enhanced_BE' -ErrorAction SilentlyContinue | ForEach-Object {
        Log ('结束 BE launcher (pid {0})' -f $_.Id)
        Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue
    }
}

function Start-Rgl {
    $d = Get-RglDir
    if (-not $d) { Log '找不到 Launcher.exe，跳过启动。'; return }
    Start-Process (Join-Path $d 'Launcher.exe')
    Log ('RGL 已启动：{0}' -f $d)
}

function Show-Status {
    Log '--- 状态报告 ---'
    $all = Get-Process -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^(GTA5_Enhanced|GTA5_Enhanced_BE|PlayGTAV|Launcher|LauncherPatcher|RockstarSteamHelper|RockstarErrorHandler|BEService|steam)$' } |
        Select-Object Id,Name,StartTime
    if ($all) { $all | Format-Table -AutoSize | Out-String | ForEach-Object { Log $_ } } else { Log '无相关进程。' }
    if (Test-Path $RGLLOG) {
        $last = Get-Content $RGLLOG -Tail 300
        $errs = ($last | Select-String -Pattern 'Connection timed out|408/3|errored chunk').Count
        Log ('RGL 日志最近 300 行下载错误数：{0}' -f $errs)
        $last | Select-Object -Last 3 | ForEach-Object { Log ('  ' + $_) }
    }
    Log ('RGL 目录：{0}' -f (Get-RglDir))
    Log ('BE 缓存：{0}' -f $BECACHE)
}

function Test-Net {
    Log '--- 网络体检（只读，不影响游戏）---'
    $ips = (Resolve-DnsName $RGLHOST -Type A -DnsOnly -ErrorAction SilentlyContinue).IPAddress
    Log ('RGL CDN 解析：{0}' -f ($ips -join ', '))
    foreach ($h in @($RGLHOST, $BEHOST)) {
        $viaProxy = & curl.exe -sS -o NUL --max-time 10 -w ('{0} tls=%{{time_appconnect}}s total=%{{time_total}}s' -f $h) "https://$h/" 2>&1
        $direct   = & curl.exe --noproxy '*' -sS -o NUL --max-time 10 -w ('{0} tls=%{{time_appconnect}}s total=%{{time_total}}s' -f $h) "https://$h/" 2>&1
        Log ('{0} 代理={1} | 直连={2}' -f $h, ($viaProxy | Out-String).Trim(), ($direct | Out-String).Trim())
    }
    Log '判定：若直连超时（total 显示 10s 以上）=> RGL 下载会卡，用 TUN 加速器或换网络。'
}

function Fix-Rgl {
    if (Test-GameRunning) { return }
    Log '=== RGL 更新卡住：重启启动器 ==='
    Stop-Rgl
    Start-Rgl
    Log '已重启。观察 3 分钟；若日志仍反复 408/3 + timed out，选 6 清失败块，或开 TUN 加速器。'
}

function Fix-RglSwap {
    if (Test-GameRunning) { return }
    Log '=== 清理 RGL 失败下载块并重试 ==='
    $d = Get-RglDir
    $swap = if ($d) { Join-Path $d 'swap' } else { $null }
    if ($swap -and (Test-Path $swap)) {
        $bak = Join-Path $ROOT ('swap-backup-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
        Copy-Item $swap $bak -Recurse -Force -ErrorAction SilentlyContinue
        Log ('swap 已备份到：{0}' -f $bak)
        Get-ChildItem $swap -File -Filter '*.swap' | ForEach-Object {
            Remove-Item $_.FullName -Force -ErrorAction SilentlyContinue
            Log ('删除失败块：{0}' -f $_.Name)
        }
    } else { Log '未找到 swap 目录。' }
    Stop-Rgl
    Start-Rgl
    Log '注意：清 swap 后可能需要重新下载约 184 MB。'
}

function Fix-BE {
    if (Test-GameRunning) { return }
    Log '调用完整 BE 修复流程（会弹 UAC，点「是」）。'
    $script = Join-Path $ROOT 'fix_be.ps1'
    if (Test-Path $script) {
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File', ('"' + $script + '"'))
        Log '已启动管理员版 BE 修复；它会自动校验并盯到进游戏。'
    } else { Log '缺少 fix_be.ps1，无法执行完整修复。' }
}

function Fix-Hosts {
    if (-not (Is-Admin)) { Log '需管理员：右键 bat -> 以管理员身份运行，再选 5。'; return }
    $hosts = 'C:\Windows\System32\drivers\etc\hosts'
    $entries = @(
        '23.216.153.88 ' + $RGLHOST,
        '23.216.153.70 ' + $RGLHOST
    )
    $yes = Read-Host ('写入 hosts 节点（{0}）并刷新 DNS？输入 Y 确认' -f ($entries -join ' / '))
    if ($yes -notmatch '^[Yy]') { Log '已取消。'; return }
    Copy-Item $hosts ($hosts + '.bak.' + (Get-Date -Format yyyyMMddHHmmss)) -Force
    $content = Get-Content $hosts
    foreach ($e in $entries) {
        if ($content -notcontains $e) { Add-Content -Path $hosts -Value "`r`n$e" -Encoding ASCII; Log ('已写入：{0}' -f $e) }
        else { Log ('已存在：{0}' -f $e) }
    }
    & ipconfig /flushdns | Out-Null
    Log 'DNS 已刷新。'
    $r = Read-Host '现在重启 RGL 让新节点生效？输入 Y 确认'
    if ($r -match '^[Yy]') {
        if (-not (Test-GameRunning)) { Stop-Rgl; Start-Rgl; Log 'RGL 已重启，观察进度条。' }
    }
    Log '恢复方法：删除 hosts 中这两行，或用同目录 .bak 备份还原。'
}

function Fix-BE-Full {
    if (Test-GameRunning) { return }
    Log '=== BE 完整重置（慢，约 3-6 分钟）==='
    Stop-BE
    Stop-Rgl
    $stamp = Get-Date -Format yyyyMMdd-HHmmss
    if (Test-Path $BECACHE) {
        $bak = Join-Path (Split-Path -Parent $BECACHE) ('paradiseenhanced_bak_' + $stamp)
        Move-Item $BECACHE $bak -Force
        Log ('BE 缓存已移走：{0}' -f $bak)
    }
    $beDir = Join-Path 'D:\SteamLibrary\steamapps\common\Grand Theft Auto V Enhanced' 'BattlEye'
    if (Test-Path $beDir) {
        $bak2 = Join-Path (Split-Path -Parent $beDir) ('BattlEye_bak_' + $stamp)
        Move-Item $beDir $bak2 -Force
        Log ('游戏 BE 目录已移走：{0}' -f $bak2)
    }
    Start-Process ('steam://validate/' + $GAMEAPP)
    Log '等待 Steam 补回 BEService_x64.exe（最多 4 分钟）…'
    $deadline = (Get-Date).AddMinutes(4)
    $target = Join-Path $beDir 'BEService_x64.exe'
    while ((Get-Date) -lt $deadline -and -not (Test-Path $target)) { Start-Sleep -Seconds 10 }
    if (Test-Path $target) { Log 'BE 文件已补齐。' } else { Log '等待超时，仍尝试启动。' }
    Start-Process ('steam://run/' + $GAMEAPP)
    Log '已请求启动，请观察 61475 端口。'
}

while ($true) {
    Write-Host ''
    Write-Host '==== RGL / BattlEye 更新卡住修复工具 ===='
    Write-Host ' 1  RGL 更新卡住：重启启动器'
    Write-Host ' 2  BE「更新中」卡住：清缓存 + Steam 校验'
    Write-Host ' 3  网络体检（只读）'
    Write-Host ' 4  状态报告（只读）'
    Write-Host ' 5  写入 hosts 兜底（需管理员）'
    Write-Host ' 6  清理 RGL 失败块并重试'
    Write-Host ' 7  BE 完整重置（慢动作，快修无效再用）'
    Write-Host ' 0  退出'
    $c = Read-Host '选择'
    switch ($c) {
        '1' { Fix-Rgl }
        '2' { Fix-BE }
        '3' { Test-Net }
        '4' { Show-Status }
        '5' { Fix-Hosts }
        '6' { Fix-RglSwap }
        '7' { Fix-BE-Full }
        '0' { exit }
        default { Write-Host '无效选择' }
    }
}
