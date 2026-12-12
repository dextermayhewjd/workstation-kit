# HHKB + Deskflow 跨端快捷键与手感要点

## 1. 在 Mac 上直接使用 `Ctrl + Shift + K`（豆包输入法）
- Deskflow 默认给 Mac 屏的配置为 `modifierCtrl=ctrl`、`modifierShift=shift`（原样透传）。
- 只要在 Mac 端豆包输入法中将快捷键设为 **`⌃ Control + ⇧ Shift + K`**（注意区分 `⌃ Control` 和 `⌘ Command`）：
  - 焦点在 Linux 时按 `Ctrl + Shift + K` → 触发 Linux 本机映射；
  - 焦点在 Mac 时按 `Ctrl + Shift + K` → 直接唤起 Mac 豆包输入法。
- 若焦点切到 Mac 后按键无反应，检查 Linux 端是否有系统级全局 X11 热键抢占了 `Ctrl + Shift + K`。

## 2. Mac 上 `Command` 键位习惯适配
- 无需拨动 HHKB 背面 DIP 开关。
- 在 Linux 端 Deskflow → **Configure → 双击 Mac 屏幕** 中，可单独配置 Mac 屏幕的 `Super` / `Alt` 映射，不影响 Linux 本机键位。

## 3. 跨屏指针速度手感（不动鼠标 DPI）
- 在 Deskflow Server 设置中开启 **`Use relative mouse moves`**（`relativeMouseMoves=true`）。
- 开启后 Mac 自身的 **系统设置 → 鼠标 → 跟踪速度** 与加速度曲线会生效，直接在 Mac 系统设置里调到顺手即可，无需修改鼠标硬件 DPI。

## 4. TLS 与剪贴板统一策略
- 家里和公司**统一开启 TLS 加密**（现代 CPU 开销 `< 0.05ms`，可防公司局域网按键与剪贴板明文泄露）。
- 剪贴板共享默认开启（`enableClipboard=true`，默认单次上限 `3MB`，传更大截图可在 Server 设置里调高）。
