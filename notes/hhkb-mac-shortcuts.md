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

## 1. 备选：Deskflow 互换 `Ctrl` 与 `Super`（会影响终端 Ctrl 快捷键，不推荐与第 0 节同时用）
在 Linux 端 Deskflow → **Configure → 双击 Mac 屏幕（`dextermayhewdeMacBook-Pro.local`）→ Modifier keys** 中，单独给 Mac 屏幕互换 `Ctrl` 与 `Super`（**完全不影响 Linux 本机按键**）：

| Deskflow 项 | 设为 | 对应 macOS 键 | 实际效果（HHKB 手指动作） |
| :--- | :--- | :--- | :--- |
| **`Ctrl`** | **`Super`** | `⌘ Command` | 按 `A` 左边的 **`Ctrl + C` / `Ctrl + V`** 直接在 Mac 全系统（含 Terminal）复制/粘贴 |
| **`Super`** | **`Ctrl`** | `⌃ Control` | 在 Mac Terminal 里中断命令（`SIGINT`）改按空格旁的 **`Super (◇) + C`** |
| `Shift` / `Alt` / `Meta` | 保持默认 | 原样透传 | 无需改动 |

对应 `Deskflow.conf` 配置项（`[computer_dextermayhewdeMacBook-Pro.local]` 段下）：
```ini
modifierCtrl=super
modifierSuper=ctrl
```

## 2. 在 Mac 上使用 `Ctrl + Shift + K`（豆包输入法）
- **若已启用上面的 `Ctrl ↔ Super` 互换**：按 HHKB 的 `Ctrl + Shift + K` 传到 Mac 会变成 **`⌘ Command + ⇧ Shift + K`**；把 Mac 端豆包输入法快捷键设为 **`⌘ + ⇧ + K`**，两边物理按键位置即完全一致。
- **若未互换（默认配置）**：Deskflow 原样透传 `Ctrl` 和 `Shift`，把 Mac 端豆包输入法快捷键设为 **`⌃ Control + ⇧ Shift + K`** 即可。
- 焦点在 Linux 时触发 Linux 本机映射，焦点在 Mac 时触发 Mac 豆包输入法，互不干扰。若无反应，检查 Linux 端是否有系统级全局 X11 热键抢占了 `Ctrl + Shift + K`。

## 3. 跨屏指针速度手感（不动鼠标 DPI）
- 在 Deskflow Server 设置中开启 **`Use relative mouse moves`**（`relativeMouseMoves=true`）。
- 开启后 Mac 自身的 **系统设置 → 鼠标 → 跟踪速度** 与加速度曲线会生效，直接在 Mac 系统设置里调到顺手即可，无需修改鼠标硬件 DPI。

## 4. TLS 与剪贴板统一策略
- 家里和公司**统一开启 TLS 加密**（现代 CPU 开销 `< 0.05ms`，可防公司局域网按键与剪贴板明文泄露）。
- 剪贴板共享默认开启（`enableClipboard=true`，默认单次上限 `3MB`，传更大截图可在 Server 设置里调高）。
