# Workstation Kit — Agent 入口指南

本仓库是个人私有的跨设备工作站配置库，用于统一 **Linux 主力机（公司 `fred` / 家里 `fredkeira-workstation`）+ macOS 副机** 的键鼠共享、双向剪贴板与一致快捷键。

当用户要求**初始化新机、配置或排查 Deskflow / 剪贴板桥 / HHKB & Mac 快捷键 / 两地切换**时，请先读取本仓库专属 Skill：
- [`.agents/skills/workstation-setup/SKILL.md`](.agents/skills/workstation-setup/SKILL.md)

当用户要求**在 Antigravity CLI（agy）的订阅额度与自带 Gemini API Key 之间切换、替换 Key**时，读取：
- [`.agents/skills/agy-mode/SKILL.md`](.agents/skills/agy-mode/SKILL.md)（Key 只存本机，严禁明文出现在对话/仓库）

---

## 核心入口

- **统一入口 `wk`（优先使用）**：所有工具的操作都登记在各自的 `wk.actions` 里。Agent 先运行 `bin/wk list [关键词]` 找到操作 id，再用 `bin/wk run <id> [参数]` 执行；排障先跑 `bin/wk doctor`。类型为 `danger` 的操作必须先征得用户同意。
- Linux 一键初始化（Ubuntu 24.04 GNOME Wayland）：`./bootstrap/linux.sh`
- Mac 一键初始化（家里与公司通用）：`./bootstrap/mac.sh`
- 人类阅读总索引：[`README.md`](README.md)
- 排障与踩坑记录：[`notes/README.md`](notes/README.md)（完整排障时间线见 [`notes/failure-log-2026-12-fred.md`](notes/failure-log-2026-12-fred.md)，报错原文指纹与 macOS Alt/Command 一键诊断见 [`notes/macos-modifier-diagnostics.md`](notes/macos-modifier-diagnostics.md)）

---

## 硬性红线（严禁触碰）

1. **禁止在 `fred`（RTX 4090 + NVIDIA 595 + Kernel 7.0）上关闭 Wayland**：绝不要修改 `/etc/gdm3/custom.conf` 取消注释 `WaylandEnable=false`，否则重启直接卡死（见 [`notes/nvidia-wayland-and-clipboard.md`](notes/nvidia-wayland-and-clipboard.md)）。
2. **Deskflow 的 `Modifier keys` 必须全部保持默认**：无论公司还是家里，Linux 端 Deskflow 中 Mac 屏幕的 `Ctrl` / `Super` **不可互换**；跨端快捷键统一由 Mac 端 Hammerspoon（`CGEventTap`）+ VS Code `keybindings.json` 处理，避免双重映射冲突。
3. **Wayland 下使用 `wayland-clip-bridge` 时，必须关闭 Deskflow `Clipboard sharing`**：即 `enableClipboard=false`，否则 Deskflow 缓存的旧剪贴板会在鼠标进入 Mac 时写回并被桥同步回 Linux，造成“复制后约 1 秒被旧内容覆盖”。
4. **Mac 端快捷键坚持使用 Hammerspoon（`CGEventTap`）**：不要退回 Karabiner（收不到 Deskflow 软件注入事件）或 `NSUserKeyEquivalents`（在 Terminal / Chrome / Electron 中失效且顶掉原生 `⌘C/⌘V`）。
5. **不碰 `org.gnome.shell disable-user-extensions`**：`fred` 本机该开关为 `true`，因此剪贴板桥采用 Xwayland + GTK3 后端，不依赖 GNOME Shell 扩展。

---

## 主机区分与安全原则

| 主机 | 关键硬件/环境差异 |
| :--- | :--- |
| **`fred`（公司）** | Ubuntu 24.04 GNOME 46 **Wayland**、RTX 4090、有线网（`enp5s0`）、**无蓝牙**、Logi Bolt（鼠标通道 1）、Deskflow 键鼠 + `wayland-clip-bridge` 剪贴板 |
| **`fredkeira-workstation`（家里）** | 有蓝牙（鼠标通道 3）、原方案为 **X11**（X11 下直接用 Deskflow 原生剪贴板，无需 `clip-bridge`） |

- **安全红线**：严禁向仓库提交 TLS 私钥、证书、密码、个人环境变量或大体积源码包；仅 `tools/wayland-clip-bridge/mac-config.json` 因仓库为私有而内置局域网同步 Token，若仓库改为公开必须先轮换。
- **维护习惯**：新增工具用 `bin/wk new <工具名>` 生成骨架（放在 `tools/<工具名>/`），**必须**在其 `wk.actions` 里登记操作：标题写成「遇到什么情况：做什么」，只读检查的类型标为 `check`，破坏性操作标为 `danger`。脚本保持幂等；密钥和个人配置只放本机 `~/.config/<工具>/`，仓库里只放 `*.example` 模板；耗时超过 5 分钟定位的新坑沉淀到 `notes/` 并在 `README.md` 补索引。
