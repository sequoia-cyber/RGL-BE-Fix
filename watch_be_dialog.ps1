# 常驻：检测到 BattlEye「无法更新，是否仍要启动」弹窗就自动点「是」
# 不结束任何进程，不修文件，只按确认。
$ErrorActionPreference = 'SilentlyContinue'
$LOG = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'fix-log.txt'

function Log([string]$s) {
    $line = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $s
    Write-Host $line
    Add-Content -Path $LOG -Value $line -Encoding UTF8
}

Log 'BE 弹窗自动确认已启动（每 2 秒检查一次）。关闭窗口即停止。'
$ws = New-Object -ComObject WScript.Shell

while ($true) {
    $w = Get-Process -ErrorAction SilentlyContinue |
        Where-Object { $_.MainWindowTitle -eq 'BattlEye Launcher' } |
        Select-Object -First 1
    if ($w) {
        $ws.AppActivate($w.Id) | Out-Null
        Start-Sleep -Milliseconds 300
        $ws.SendKeys('{ENTER}')
        Log ('已自动确认弹窗（pid {0}），允许跳过更新进游戏。' -f $w.Id)
    }
    Start-Sleep -Seconds 2
}
