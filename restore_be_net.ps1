$ErrorActionPreference = 'SilentlyContinue'
$LOG = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'fix-log.txt'
$HOSTS = 'C:\Windows\System32\drivers\etc\hosts'
function Log([string]$s) {
    $line = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $s
    Write-Host $line
    Add-Content -Path $LOG -Value $line -Encoding UTF8
}
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$admin = (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { Log '需要管理员（bat 会自动提权）。'; exit 1 }
Copy-Item $HOSTS ($HOSTS + '.bak.' + (Get-Date -Format yyyyMMddHHmmss)) -Force

$script:mutex = New-Object System.Threading.Mutex($false, 'Local\RGLBE_Restore')
if (-not $script:mutex.WaitOne(0)) { Write-Host '已有实例在运行，本次退出。'; exit 0 }
$lines = Get-Content $HOSTS | Where-Object { $_ -notmatch 'battleye' }
[IO.File]::WriteAllText($HOSTS, (($lines -join "`r`n") + "`r`n"), [Text.Encoding]::ASCII)
& ipconfig /flushdns | Out-Null
& netsh advfirewall firewall delete rule name="BE-Update-Block" | Out-Null
Log '已恢复 BE 域名解析并清理旧防火墙规则。'
