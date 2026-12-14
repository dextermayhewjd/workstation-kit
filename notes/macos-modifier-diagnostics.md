# 报错指纹库与 macOS Alt / Command 修饰键异常诊断方案

沉淀 2026-12 在 `fred`（Ubuntu 24.04 GNOME 46 Wayland + RTX 4090）+ macOS 联调中采集到的**真实错误原文**，以及未来当 **macOS 上的 Alt（Option）或 Command 键行为异常**时的快速自动化检测方法。

---

## 一、macOS Alt / Command / Ctrl 异常一键检测

当未来在 Mac 上按 `Alt` / `Command` / `Ctrl+C/V` / 单按调度中心（F3）失效或错乱时，直接运行仓库自带诊断脚本：

```bash
# 静态体检 + 打开 Hammerspoon Console 健康报告（查权限、Secure Input、错键计数）
~/workstation-kit/tools/kvm-deskflow-solaar/scripts/mac-diagnose-shortcuts.sh

# 启动 15 秒实时按键抓包（按目标 Alt/Command 键，自动标出 [OK] 或 [MISMATCH]）
~/workstation-kit/tools/kvm-deskflow-solaar/scripts/mac-diagnose-shortcuts.sh --probe
```

也可直接在 Hammerspoon Console 底部输入框运行内置函数：
- `_G.wkCheck()`：打印权限状态（`tapEnabled`）、`secureInputEnabled`、以及**是否收到了与当前配置相反的修饰键**（例如配置监听 `cmd`，但用户反复单按发出的是 `alt`）。
- `_G.wkProbe(15)`：抓包 15 秒并自动停止，打印真实收到的 `type`、`code`、`flags`。

### 正常基线抓包指纹（已实测验证）
HHKB 经 Deskflow 传到 Mac，单按 Linux 上触发 GNOME 活动概览的那颗键，Mac 收到的真实事件为：
```text
[wk-probe] type=12 code=55 flags={ cmd = true }  [OK: matches MC_TAP_MOD='cmd']
[wk-probe] type=12 code=55 flags={}
```
*(其中 `type=10`=`keyDown`，`type=11`=`keyUp`，`type=12`=`flagsChanged`；`code=55/54` 为左/右 `Command`，`code=58/61` 为左/右 `Option/Alt`，`code=59/62` 为左/右 `Control`。)*

### Alt / Command 错乱诊断对照表

| 探针现象 / 症状 | 精确根因 | 一步修复 |
| :--- | :--- | :--- |
| 出现 `[MISMATCH: got 'alt', script expects 'cmd'!]`（`code=58/61 flags={alt=true}`） | HHKB Keymap 改了 `Alt`/`◇` 顺序，或切换了键盘/DIP 开关，导致发到 Mac 的是 `Option` 而不是 `Command` | 要么用 HHKB Keymap 调回，要么把 `hammerspoon-linux-shortcuts.lua` 中 `MC_TAP_MOD` 改为 `"alt"` 并重跑 `mac-linux-style-shortcuts.sh` |
| 按 `Ctrl` 却收到 `flags={cmd=true}`，或按 `◇/Super` 却收到 `flags={ctrl=true}` | **Linux 端 Deskflow 开了 `Ctrl ↔ Super` 互换**（尤其是回家切到 `fredkeira-workstation` 时旧配置残留），与 Mac Hammerspoon 双重冲突 | 打开 Linux Deskflow → Configure → 双击 Mac 屏幕 → **Modifier keys 全部改回默认**（`Ctrl=Ctrl`、`Super=Super`） |
| 按字母 `a` 有 `[wk-probe] type=10/11 code=0`，但按目标键 **0 输出** | 该键被 Linux GNOME 合成器拦截（没经 Deskflow 发给 Mac），或目标键未绑定 HID 键码 | 确认鼠标焦点确实在 Mac 屏幕；检查 Linux `gsettings get org.gnome.mutter overlay-key` 及 HHKB 映射 |
| `wkCheck()` 报 `tapEnabled : false` | macOS 未授予或缓存失效了 Hammerspoon 的「辅助功能」权限 | 系统设置 → 隐私与安全性 → 辅助功能：移除重加（或关再开）**Hammerspoon**，再重跑 `mac-linux-style-shortcuts.sh` |
| `wkCheck()` 报 `secureInputEnabled : true` | Terminal 开启了「安全键盘输入」或密码管理器锁住了全局输入 | 取消勾选 Mac Terminal 菜单「终端 → 安全键盘输入」，或退出触发安全输入的密码框 |
| 改完脚本但按键无变化，Console 没有 `-- Loading extension: task` | 仅靠 `open -g hammerspoon://reload` 在未绑定时静默无效，旧脚本仍在内存；或私有 API `hs.spaces.toggleMissionControl()` 静默失效 | 重跑 `mac-linux-style-shortcuts.sh`（现已自动重启 Hammerspoon 并改用公开 `/usr/bin/open -a "Mission Control"`） |
| 浏览器/Terminal 按 `Ctrl+C/V` 仍失效或 `⌘C/⌘V` 异常 | 系统中残留旧版 `NSUserKeyEquivalents` 菜单快捷键覆盖 | 运行 `mac-diagnose-shortcuts.sh` 检测残留，重跑 `mac-linux-style-shortcuts.sh` 自动清理后 `⌘Q` 重开对应 App |

---

## 二、2026-12-14 真实报错原文指纹库（按日志关键字速查）

> 未来排查日志时，直接用下表中的**报错原文关键字**对照即可定位根因与标准解法（完整时间线见 [failure-log-2026-12-fred.md](failure-log-2026-12-fred.md)）。

### 1. Deskflow / Wayland Portal 报错
- **`ei: Disconnected by EIS`** + **`ERROR: portal input capture session was closed, exiting`**
  - 根因：GNOME Wayland 主动关闭了输入捕获 portal 会话，导致 `deskflow-core` 退出。
  - 解法：已由 `deskflow-watchdog.service` 每 15s 巡检、连续 3 次异常自动重启 `deskflow.service`（约 45s 自愈）。
- **`WARNING: no input capture pointer barriers found`**
  - 根因：Deskflow Server 布局中 `fred` 与 Mac 屏幕未紧挨着（`deskflow-server.conf` 的 `section: links` 为空）。
  - 解法：Configure 网格中把 Mac 拖到与 `fred` 相邻的格子并重启 Server。
- **`deskflow.service: Main process exited, code=exited, status=5/NOTINSTALLED`**（反复重启循环）
  - 根因：`flatpak run` 把应用放入独立 systemd scope，`systemctl restart` 杀不掉旧实例，新实例触发单实例保护退出。
  - 解法：`deskflow.service` 增加 `ExecStartPre=-/usr/bin/flatpak kill org.deskflow.deskflow` 与 `ExecStop=-/usr/bin/flatpak kill org.deskflow.deskflow`。
- **`WARNING: failed to create global shortcuts session, hotkeys will not be forwarded: ... No such interface "org.freedesktop.portal.GlobalShortcuts"`**
  - 根因：Ubuntu 24.04（GNOME 46）未实现 GlobalShortcuts portal。
  - 解法：无害告警；普通组合键（如 `Ctrl+Shift+K`、`Ctrl+C/V`）照常透传，仅 Deskflow 内置全局热键不可用。
- **`WARNING: version check server error: Error transferring https://api.deskflow.org/version - server replied with status code 500`**
  - 根因：Deskflow 官网版本检查接口临时 500。
  - 解法：无害告警；可在 Deskflow 设置里关掉更新检查（`enableUpdateCheck=false`）。
- **`ERROR: openssl error: error:0A0000C7:SSL routines::peer did not return a certificate`**
  - 根因：使用无客户端证书的 `openssl s_client` 探活 `24800` 端口触发。
  - 解法：无害，非 Mac 连接故障。

### 2. NVIDIA + GDM / Xorg 致命报错
- **`Gdm: GdmDisplay: Session never registered, failing`** & 修改 `/etc/gdm3/custom.conf` 为 `WaylandEnable=false` 后**重启卡死**
  - 根因：`fred`（RTX 4090 + NVIDIA `595.58.03` + Kernel `7.0.0-44-generic`）下 Xorg 不可用。
  - 解法：**严禁关闭 Wayland**；若误改导致卡死，进 TTY/恢复模式改回 `# WaylandEnable=false` 重启。

### 3. Wayland 剪贴板桥与覆盖冲突报错
- **`Object does not exist at path "/org/workstationkit/ClipBridge"`** + **`gsettings get org.gnome.shell disable-user-extensions` 返回 `true`**
  - 根因：第一版剪贴板桥做成 GNOME 扩展，但 `fred` 禁用了所有用户扩展，导致扩展永远处于 `INITIALIZED` 不加载。
  - 解法：改用 Xwayland + GTK3 后端（利用 mutter 自动双向同步 Wayland↔Xwayland 剪贴板），彻底移除扩展依赖。
- **`clip-bridge` 日志出现：`Linux -> bridge` 后约 1 秒紧跟一条旧长度的 `Remote -> Linux`**（复制内容约 1 秒后被旧内容覆盖）
  - 根因：Deskflow 的 `Clipboard sharing`（`enableClipboard=true`）缓存了旧 Mac 剪贴板，鼠标切入 Mac 时写回 Mac 并被桥同步回 Linux。
  - 解法：在 Deskflow 界面取消勾选 **Clipboard sharing**（`enableClipboard=false`）并 Restart。

### 4. 键盘卡死（Stuck Shift：按 `/` 输出 `?`）
- **内核日志 `usb 1-4: USB disconnect` 1 秒内连断重连两次** + **`open-whispr`: `Paste successful { tool: 'ydotool' }`** + Deskflow Wayland Server 上游 Bug（`#9011` / `#10278`）
  - 根因：跨屏或按 `Ctrl+Shift+C/V` 时丢失 `Shift Up`，叠加 HHKB USB 瞬断与 `ydotool` 虚拟键盘修饰键状态合并。
  - 解法：左右 Shift 各按一次松开秒解；无效则 `systemctl --user restart deskflow`；若频繁发生改用「2 进 1 出硬件 USB 切换器 + 保留 `wayland-clip-bridge`」。
