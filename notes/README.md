# 排障与调优备忘卡（Notes）

只记录“实测踩过、不想再花时间查第二次”的高频问题与直接解法。

| 备忘卡 | 解决的问题 |
| :--- | :--- |
| [linux-wifi-latency.md](linux-wifi-latency.md) | Ubuntu Wi-Fi 省电 + 2.4GHz 导致局域网延迟飙到 58ms 尖峰（优化后压至 4ms / 抖动 0.24ms）；含 Linux 有线 + Mac Wi-Fi 场景的尖峰消除 |
| [nvidia-wayland-and-clipboard.md](nvidia-wayland-and-clipboard.md) | RTX 4090 + NVIDIA 595 禁止 `WaylandEnable=false` 防卡死；GNOME 46 `InputCapture v1` 下用 `wayland-clip-bridge` 补齐剪贴板 |
| [solaar-bluetooth-and-utf8.md](solaar-bluetooth-and-utf8.md) | Solaar 识别不到蓝牙鼠标（udev 权限）+ Solaar 1.1.20 中文主机名 `UnicodeDecodeError` |
| [hhkb-mac-shortcuts.md](hhkb-mac-shortcuts.md) | HHKB 通过 Deskflow 透传 `Ctrl+Shift+K`（豆包输入法）；**家里旧 `Ctrl↔Super` 互换残留导致 `⌃⇧K` 失效**的根因与 `deskflow-config-guard.sh` 自动修复 |
| [deskflow-wayland-gnome.md](deskflow-wayland-gnome.md) | GNOME Wayland 下 Deskflow 最终可用组合、屏幕布局、断连/托盘/卡 Shift 等坑与兜底方案 |
| [failure-log-2026-12-fred.md](failure-log-2026-12-fred.md) | 2026-12 在 `fred` 上配置 Deskflow + 剪贴板的 20 次失败（含 Stuck Shift 与 Mac 快捷键）、根因与后续办法 |
| [macos-modifier-diagnostics.md](macos-modifier-diagnostics.md) | 真实报错原文指纹库 + macOS Alt / Command 修饰键异常一键自检与实时抓包方案（`wkCheck` / `wkProbe`） |
| [handy-wayland-voice.md](handy-wayland-voice.md) | GNOME Wayland 纯 CPU 本地离线语音（Handy）：`keyboard_implementation=none` 与 `<Primary>`/`<Control>` 快捷键失效、`overlay_style=live` 抢输入框焦点、`wl-copy` 焦点闪烁、旧卡 Vulkan 失败锁 CPU 与 `ydotoold` 权限 |
