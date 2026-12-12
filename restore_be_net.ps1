$ErrorActionPreference = 'SilentlyContinue'
$LOG = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'fix-log.txt'
function Log([string]$s) {
    $line = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $s
    Write-Host $line
    Add-Content -Path $LOG -Value $line -Encoding UTF8
}
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$admin = (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { Log '需要管理员（bat 会自动提权）。'; exit 1 }
& netsh advfirewall firewall delete rule name="BE-Update-Block" | Out-Null
Log '已删除 BE-Update-Block 防火墙规则，BE 可正常联网更新。'
