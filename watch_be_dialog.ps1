# 常驻：找到 BattlEye「无法更新 / 是否仍要启动」对话框，直接点「是」按钮。

$script:mutex = New-Object System.Threading.Mutex($false, 'Local\RGLBE_Watch')
if (-not $script:mutex.WaitOne(0)) { Write-Host '已有实例在运行，本次退出。'; exit 0 }
# 用 Win32 找子按钮，比 SendKeys 可靠（不依赖焦点）。
$ErrorActionPreference = 'SilentlyContinue'
$LOG = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'fix-log.txt'

Add-Type -Namespace Native -Name U -MemberDefinition @'
[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string win);
[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, System.Text.StringBuilder s, int max);
[DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr parent, EnumProc cb, IntPtr p);
[DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
public delegate bool EnumProc(IntPtr h, IntPtr p);
'@

function Log([string]$s) {
    $line = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $s
    Write-Host $line
    Add-Content -Path $LOG -Value $line -Encoding UTF8
}

function Get-Text([IntPtr]$h) {
    $sb = New-Object System.Text.StringBuilder 256
    [void][Native.U]::GetWindowText($h, $sb, 256)
    return $sb.ToString()
}

$script:buttons = New-Object System.Collections.ArrayList

function Click-Yes {
    foreach ($title in @('BattlEye Launcher','BattlEye','BE Launcher')) {
        $dlg = [Native.U]::FindWindow('#32770', $title)
        if ($dlg -eq [IntPtr]::Zero) { continue }
        $script:buttons.Clear()
        $cb = [Native.U+EnumProc]{
            param($h, $p)
            $t = Get-Text $h
            if ($t -match '^是') { [void]$script:buttons.Add($h) }
            return $true
        }
        [void][Native.U]::EnumChildWindows($dlg, $cb, [IntPtr]::Zero)
        if ($script:buttons.Count -gt 0) {
            [void][Native.U]::SendMessage($script:buttons[0], 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)
            Log ('已点「是」跳过更新（{0}）' -f $title)
            return $true
        }
        $ws = New-Object -ComObject WScript.Shell
        $p = Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -eq $title } | Select-Object -First 1
        if ($p) {
            $ws.AppActivate($p.Id) | Out-Null
            Start-Sleep -Milliseconds 200
            $ws.SendKeys('{ENTER}')
            Log ('已用回车确认（{0}）' -f $title)
            return $true
        }
    }
    return $false
}

Log 'BE 弹窗自动确认 v2 已启动（直接点按钮，每 2 秒检查；关窗口停止）。'
while ($true) {
    $null = Click-Yes
    Start-Sleep -Seconds 2
}
