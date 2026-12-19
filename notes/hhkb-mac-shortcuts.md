# HHKB + Deskflow 跨端快捷键与手感要点

## 0. 推荐：一套键盘手法通用 Linux 与 Mac

目标：HHKB 经 Deskflow 操作两台机器时，复制粘贴按 **Linux 习惯**统一：

| 场景 | Linux（`fred`） | Mac（应用脚本后） |
| :--- | :--- | :--- |
| 普通 App 复制 / 粘贴 / 剪切 | `Ctrl+C / V / X` | `⌃C / ⌃V / ⌃X` |
| 终端 复制 / 粘贴 | GNOME Terminal `Ctrl+Shift+C / V` | Terminal、iTerm2 `⌃⇧C / ⌃⇧V` |
| 终端 中断 | `Ctrl+C` | `⌃C` |
| VS Code 编辑器 | `Ctrl+C / V`（默认） | `⌃C / ⌃V`（keybindings.json） |
| VS Code 内置终端 | `Ctrl+Shift+C / V`，`Ctrl+C` 中断（默认） | 同左（keybindings.json） |
| shell 行编辑 `Ctrl+A/E/R/W` 等 | 原样 | 原样（不做修饰键互换） |
| 窗口总览（活动概览 / F3 调度中心） | 单按 `Super_L`（触发 GNOME 活动概览的键） | 单按同一键（Mac `⌘`，实测 `type=12 code=55 flags={cmd=true}`，≤0.35s 松开）→ `open -a "Mission Control"` (`F3`) |
| 豆包输入法 | `Ctrl+Shift+K` | `⌃⇧K` |

在 Mac 上运行（`bootstrap/mac.sh` 已包含）：
```bash
~/workstation-kit/tools/kvm-deskflow-solaar/scripts/mac-linux-style-shortcuts.sh        # 应用（可重复执行）
~/workstation-kit/tools/kvm-deskflow-solaar/scripts/mac-linux-style-shortcuts.sh --undo # 撤销
```
然后 ⌘Q 重开相关 App。

实现要点与坑：
- **为什么用 Hammerspoon（`CGEventTap`），而不用 Karabiner 或 `NSUserKeyEquivalents`**：
  - **Karabiner**：只拦截物理 HID 键盘，收不到 Deskflow 软件注入的按键。
  - **macOS 菜单快捷键（`NSUserKeyEquivalents`）**：在 Terminal / Chrome / Electron 中常被截胡或失效，且会顶掉原生 `⌘C/⌘V`。
  - **Hammerspoon (`hs.eventtap`)**：工作在 Quartz `CGEventTap` 层，能拦截 Deskflow 注入的事件，通吃浏览器/微信/备忘录/所有主流终端（Terminal/iTerm2/Ghostty/WezTerm/kitty/Alacritty/Warp），**且原生 `⌘C/⌘V` 完好保留**（单用 Mac 键盘不受影响）。脚本会自动清理旧版 `NSUserKeyEquivalents` 防止冲突。
- **首次授权**：需在 **系统设置 → 隐私与安全性 → 辅助功能** 中允许 **Hammerspoon**，然后点菜单栏锤子图标 **Reload Config**；同时确认 Mac Terminal 菜单「终端 → 安全键盘输入」未勾选（勾选后系统会拦截所有 eventtap）。
- **VS Code / Cursor**：Hammerspoon 放行，由脚本写入 `keybindings.json`（按 `terminalFocus` 区分编辑器与内置终端）。改写前自动备份为 `keybindings.json.bak`（原文件中的注释会丢失）。

## 1. ⛔ 已废弃：Deskflow 互换 `Ctrl` 与 `Super`（禁止使用）
早期（2026-12-12）曾在 Linux 端 Deskflow 给 Mac 屏幕设 `modifierCtrl=super` / `modifierSuper=ctrl`。现已被第 0 节 Hammerspoon 方案取代，**两者叠加会双重映射**：

- HHKB `Ctrl+C` 在 Mac 上变成 `⌘C`，终端 `Ctrl+C` 中断失效；
- HHKB `Ctrl+Shift+K` 在 Mac 上变成 `⌘⇧K`，与豆包的 `⌃⇧K` 对不上 → **豆包快捷键「突然失效」**；
- 公司 `fred` 已改回默认，而家里 `fredkeira-workstation` 的旧配置残留 → 表现为「公司正常、回家失效」。

自动检测与修复（`bootstrap/linux.sh` 已内置，每次运行都会校正）：
```bash
./tools/kvm-deskflow-solaar/scripts/deskflow-config-guard.sh --check   # 只检查
./tools/kvm-deskflow-solaar/scripts/deskflow-config-guard.sh           # 修复（会短暂重启 Deskflow）
```

## 2. 在 Mac 上使用 `Ctrl + Shift + K`（豆包输入法）
- Linux 端 Deskflow 修饰键保持默认 → Deskflow 原样透传 `Ctrl` 与 `Shift`；Hammerspoon 只改写 `Ctrl+C/V/X`，**不碰 `K`**。
- 因此 Mac 端豆包输入法快捷键必须设为 **`⌃ Control + ⇧ Shift + K`**（若早年按旧笔记设成了 `⌘⇧K`，请改回）。
- 失效时按顺序排查：
  1. Linux：`deskflow-config-guard.sh --check` 无修饰键告警；
  2. Mac Hammerspoon Console 运行 `_G.wkProbe(15)` 后按 `Ctrl+Shift+K`，应看到 `type=10 code=40 flags={ ctrl = true, shift = true }`；若出现 `cmd = true` 即 Deskflow 互换残留；若完全无输出，看 `_G.wkCheck()` 的 `secureInputEnabled`；
  3. 豆包设置中的快捷键是否为 `⌃⇧K`、豆包是否为当前输入法且在运行。

## 3. 跨屏指针速度手感（不动鼠标 DPI）
- 在 Deskflow Server 设置中开启 **`Use relative mouse moves`**（`relativeMouseMoves=true`）。
- 开启后 Mac 自身的 **系统设置 → 鼠标 → 跟踪速度** 与加速度曲线会生效，直接在 Mac 系统设置里调到顺手即可，无需修改鼠标硬件 DPI。

## 4. TLS 与剪贴板统一策略
- 家里和公司**统一开启 TLS 加密**（现代 CPU 开销 `< 0.05ms`，可防公司局域网按键与剪贴板明文泄露）。
- 剪贴板：**X11** 开启 Deskflow 剪贴板（`enableClipboard=true`，默认单次上限 `3MB`）；**Wayland** 关闭并交给 `wayland-clip-bridge`。`bootstrap/linux.sh` 按会话自动设置。
