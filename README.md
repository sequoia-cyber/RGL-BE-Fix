# RGL / BattlEye 更新卡住修复工具

Windows 工具集，处理 Rockstar Games Launcher 更新分块反复 `408/3` 超时，以及 BattlEye Launcher 一直停在「更新中」、最终游戏进不去的问题。

## 直接用法

| 双击 | 作用 |
|---|---|
| `一键跳过BE更新.bat` | **5 秒级**。把 BE 更新域名临时指向 127.0.0.1（只影响 BE，RGL/Steam 不受影响） → 更新立刻失败 → 弹「无法更新/是否仍要启动」→ 自动点「是」。进游戏后自动恢复 hosts。 |
| `BE弹窗自动确认.bat` | **常驻小工具**。只要弹出「BattlEye 无法更新，是否仍要启动」就自动点「是」，不强求更新成功，能进游戏就行。开一次一直有效，关窗口停止。 |
| `一键修复BE.bat` | **最常用**。管理员自动提权 → 关闭证书吊销检查 → 结束卡住的 BE/启动器 → 清 BE 缓存 → 启动游戏；弹「BattlEye 无法更新，是否仍要启动」时自动点「是」。约 2-4 分钟。 |
| `一键修复RGL节点.bat` | RGL 更新卡在 184 MB 分块超时。hosts 指向可用 Akamai 节点 + 刷 DNS + 重启启动器。 |
| `恢复BE联网.bat` | 手动恢复 hosts 解析（正常更新前用）。 |
| `一键修复.bat` | 菜单版：1 重启 RGL / 2 BE 快修 / 3 网络体检 / 4 状态报告 / 5 hosts / 6 清失败块 / 7 BE 完整重置（慢） |

## 根因

- **BE 卡死**：BE launcher 使用 libcurl + Schannel，证书吊销检查（CRL/OCSP）在国内网络会挂死，表现为 TCP 已连接但 IO 为 0、永远停在「更新中」。关掉本机吊销检查（`HKCU\...\WinTrust\Trust Providers\Software Publishing\State = 0x23C00`）后，会弹出「BattlEye 无法更新，是否仍要启动」——选「是」即可进游戏。
- **RGL 卡住**：CDN 域名被解析到不可用节点（如 `23.211.125.110`，TLS 12 秒超时），而 `23.216.153.88` / `23.216.153.70` 实测 0.6 秒可用。

## 安全设计

- 只在 `GTA5_Enhanced.exe` 没运行才动手，不打断正在玩的游戏。
- BE launcher 卡住不算「在玩游戏」，会被正常清理。
- hosts 修改前自动备份到 `hosts.bak.时间戳`。
- 所有操作写入 `fix-log.txt`。

## 恢复

- 证书吊销检查：`HKCU\Software\Microsoft\Windows\CurrentVersion\WinTrust\Trust Providers\Software Publishing\State` 改回原值 `10240`。
- hosts：用同目录 `.bak` 备份还原。
