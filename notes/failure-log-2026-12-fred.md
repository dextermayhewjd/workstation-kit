# 失败记录：Deskflow + 剪贴板 在 `fred` 上的排障全过程（2026-12-14）

按时间顺序记录每次失败、根因、当时的处理与以后遇到时怎么办。最终方案见 [deskflow-wayland-gnome.md](deskflow-wayland-gnome.md)。

| # | 失败现象 | 根因 | 处理 / 以后怎么办 |
| :-- | :--- | :--- | :--- |
| 1 | `setup-linux.sh` 卡在 sudo 密码 | 自动化环境无 sudo 密码 | 需要 sudo 的步骤由人在终端执行；脚本其余部分可重复运行 |
| 2 | 装完 Deskflow 在应用菜单里找不到 | 首次装 flatpak，当前会话 `XDG_DATA_DIRS` 不含 flatpak 导出目录 | 注销重登；临时 `flatpak run org.deskflow.deskflow` |
| 3 | "打不开" Deskflow 窗口 | `closeToTray=true`，窗口在托盘里，GNOME 不显示 | 再运行一次 `flatpak run org.deskflow.deskflow` 唤出窗口 |
| 4 | ping Mac 偶发 58~169ms 尖峰 | Mac Wi-Fi 网卡空闲休眠 | 见 [linux-wifi-latency.md](linux-wifi-latency.md)；持续流量时 2.7ms 正常 |
| 5 | 以为本机能用蓝牙鼠标 | `fred` 无蓝牙硬件，只有 Bolt 接收器 | 鼠标走 Bolt 通道 1；与家里 `fredkeira-workstation` 不同 |
| 6 | 连上了但鼠标过不去 Mac（`no input capture pointer barriers found`） | Configure 里两屏不相邻，`links` 为空 | 网格里把 Mac 放到 `fred` 相邻格子 |
| 7 | Deskflow 用一阵后断开（`portal input capture session was closed, exiting`） | GNOME Wayland 关闭了输入捕获 portal 会话，core 退出 | **已自动化**：`deskflow-watchdog` 检测 core/24800，约 45s 内自动重启 |
| 8 | 想切 Xorg 修 #7：GDM 齿轮里没有 "Ubuntu on Xorg" | NVIDIA 595 + Kernel 7.0 环境 GDM 隐藏 Xorg 会话 | 不要切 Xorg |
| 9 | 误进 "GNOME Classic"，界面变样 | 齿轮里选错会话 | 选 "Ubuntu" 恢复，设置不受影响 |
| 10 | 强制 `WaylandEnable=false` 后**系统卡死** | RTX 4090 + NVIDIA 595 下 Xorg 不可用 | 恢复 `# WaylandEnable=false`（或 `custom.conf.bak`）；见 [nvidia-wayland-and-clipboard.md](nvidia-wayland-and-clipboard.md) |
| 11 | Deskflow 剪贴板不共享 | GNOME 46 portal `InputCapture` 仅 v1，不支持剪贴板；Deskflow 已是 Flathub 最新 | 用 `wayland-clip-bridge`；升级后 `InputCapture` ≥ v2 再复测 |
| 12 | clip-bridge 第一版（GNOME 扩展）注销后仍不加载 | `org.gnome.shell disable-user-extensions=true`，用户扩展全部不加载 | **改方案**：走 Xwayland + GTK3（mutter 自动同步 Wayland↔Xwayland 剪贴板），无扩展无注销 |
| 13 | 桥工作了但 Linux 复制后约 1 秒被旧内容覆盖 | Deskflow 自带剪贴板缓存了旧 Mac 剪贴板，鼠标进 Mac 时写回 Mac，再被桥推回 Linux | 关闭 Deskflow **Clipboard sharing**（`enableClipboard=false`），`install-linux.sh` 会自动处理 |
| 14 | `openssl s_client` 测 24800 报 `peer did not return a certificate` | 测试客户端没带证书 | 无害，非故障 |
| 15 | 看门狗触发重启后 Deskflow 起不来（`status=5/NOTINSTALLED` 循环） | `flatpak run` 把应用放进独立 scope，`systemctl restart` 杀不到旧实例，新实例因单实例检测退出 | `deskflow.service` 加 `ExecStartPre/ExecStop=flatpak kill org.deskflow.deskflow` |
| 16 | 测试时 `pkill -f "deskflow-core server"` 把自己的 shell 也杀了 | `-f` 匹配整条命令行，测试命令本身含该字符串 | 用 `pgrep -x deskflow-core` 精确匹配进程名（看门狗已改） |
| 17 | 终端/agy 里按 `/` 变成 `?`（Shift 卡死 / Stuck Shift） | ① Deskflow GNOME Wayland Server 上游 Bug（`#9011` / `#10278`）：跨屏或按 `Ctrl+Shift+C/V` 时丢失 `Shift Up`；② 14:56 HHKB 在 `usb 1-4` 1 秒内连断重连两次；③ OpenWhispr 经 `ydotool` 虚拟键盘注入 `Ctrl+Shift+V` 与物理键盘修饰键叠加 | **应急**：左右 Shift 各按一下松开；无效则 `systemctl --user restart deskflow`。<br>**排查**：检查 HHKB USB 线松动、跨屏前松开修饰键。<br>**若频发**：停用 Deskflow，改用 **2 进 1 出硬件 USB 切换器 + `clip-bridge`**（0 卡键 + 剪贴板照常同步） |
| 18 | Deskflow 日志报 `version check server error: status code 500` / `Server error` | Deskflow 官网更新检查 API 临时故障（`api.deskflow.org/version`） | 无害、不影响本地使用；可在 Deskflow 设置里关闭更新检查（`enableUpdateCheck=false`）消除干扰 |
| 19 | Mac 端按 `Ctrl+C/V`（普通 App）和 `Ctrl+Shift+C/V`（Terminal）不生效，Mac 仍只认 `⌘C/⌘V` | 第一版 `mac-linux-style-shortcuts.sh` 用的 `NSUserKeyEquivalents` 菜单快捷键在 Terminal / Chrome / Electron 下常被截胡或失效，且会顶掉原生 `⌘C/⌘V` | **改方案**：改用 **Hammerspoon（`hs.eventtap` / `CGEventTap`）** 直接把普通 App 的 `⌃C/V/X` 和终端的 `⌃⇧C/V` 转成 `⌘C/V/X`（保留原生 `⌘C/V`、兼容 Deskflow 软件注入）；VS Code 仍由 `keybindings.json` 接管 |
| 20 | Hammerspoon 单按触发 Mac Mission Control 更新后不生效 | ① `open -g hammerspoon://reload` 默认无 handler 导致未重载；② `hs.spaces.toggleMissionControl()` 在新版 macOS 私有 API 易失效；③ 中间误把监听键改成 `alt`，实际抓包该键为 `type=12 code=55 flags={cmd=true}` | ① 安装脚本改用重启 Hammerspoon 确保重载；② 改用公开命令 `open -a "Mission Control"`；③ 监听 `MC_TAP_MOD = "cmd"` |

## 快速自检
```bash
for u in deskflow deskflow-watchdog clip-bridge; do echo "$u: $(systemctl --user is-active $u)"; done
ss -tn | grep ':24800 '                       # Mac 的 Deskflow 连接
ss -tn | grep ':24801 '                       # Mac 的剪贴板桥连接
journalctl --user -u deskflow-watchdog -n 20  # 看门狗动作
journalctl --user -u clip-bridge -n 20        # 剪贴板同步记录
```
