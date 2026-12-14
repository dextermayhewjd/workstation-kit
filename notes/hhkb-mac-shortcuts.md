# HHKB + Deskflow 跨端快捷键与手感要点

## 0. 推荐：Linux 风格复制粘贴（Ctrl+C/V，终端 Ctrl+Shift+C/V）
在 Mac 上运行（仓库已 `git pull`）：
```bash
~/workstation-kit/tools/kvm-deskflow-solaar/scripts/mac-linux-style-shortcuts.sh        # 应用
~/workstation-kit/tools/kvm-deskflow-solaar/scripts/mac-linux-style-shortcuts.sh --undo # 撤销
```
- 所有 App：`⌃C / ⌃V / ⌃X` = 拷贝 / 粘贴 / 剪切；Terminal、iTerm2：`⌃⇧C / ⌃⇧V`，`⌃C` 仍为中断。
- 原理是 macOS「App 快捷键」（`NSUserKeyEquivalents`），改的是菜单项，所以 Deskflow 注入的按键同样生效；**Karabiner 收不到 Deskflow 的软件注入事件，不要用它**。
- 不改 Deskflow 修饰键（保持默认，不做下方第 1 节的互换），终端里 `Ctrl+A/E/R` 等 shell 快捷键不受影响，豆包仍为 `⌃⇧K`。
- 限制：只对有「拷贝/粘贴」菜单项的 App 生效；个别自绘菜单的 App（部分 Electron/游戏）可能无效，仍可用 ⌘C/⌘V。应用后需 ⌘Q 重开 App。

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
