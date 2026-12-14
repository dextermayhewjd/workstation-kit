# NVIDIA 595 + Ubuntu 24.04 Wayland：禁止强切 Xorg 与 Deskflow 剪贴板补救

## 1. 千万不要在这类环境里强行关闭 Wayland（`WaylandEnable=false`）
- **已踩坑环境**：`fred` 主机，Ubuntu 24.04 + Kernel `7.0.0-44-generic` + NVIDIA `595.58.03`（RTX 4090）。
- **现象**：GDM 登录界面右下角齿轮默认不提供 `Ubuntu on Xorg`；若强行在 `/etc/gdm3/custom.conf` 中取消注释 `WaylandEnable=false` 并重启，系统会直接卡死无法进入桌面。
- **急救恢复**：切 TTY 或恢复模式把 `/etc/gdm3/custom.conf` 改回 `# WaylandEnable=false`（或还原 `custom.conf.bak`）再重启。
- **结论**：RTX 4090 + 新版 NVIDIA 驱动的机器**保持默认 Wayland 会话**，不要折腾 Xorg。

## 2. 为什么 Ubuntu 24.04（GNOME 46）Wayland 下 Deskflow 剪贴板不共享
- Deskflow 1.27 在 Wayland Server 端依赖 `org.freedesktop.portal.InputCapture` 挂载剪贴板通道。
- Ubuntu 24.04 自带的 `gnome-shell 46.0` / `xdg-desktop-portal-gnome 46.2` 仅提供 **`InputCapture v1`**，不支持在输入捕获会话中同步剪贴板；Deskflow 启动时会自动放弃剪贴板，只保留键鼠共享。

## 3. 解法：Deskflow（键鼠） + `wayland-clip-bridge`（剪贴板）
保留 Wayland 会话与 Deskflow 键鼠共享，单独运行本仓库内置的 [`tools/wayland-clip-bridge/`](../tools/wayland-clip-bridge/README.md)：
- Ubuntu 端利用 mutter 的 Wayland↔Xwayland 剪贴板自动同步，用 GTK3（X11 后端）读写剪贴板并监听变化（无扩展、无注销、无授权弹窗），`systemd --user` 服务监听 `24801/tcp`（Bearer Token 鉴权）。
- 踩坑：最初做成 GNOME 扩展，但本机 `disable-user-extensions=true` 导致扩展永远不加载，改走 Xwayland 后解决。
- Mac 端运行零依赖 Python 脚本（`pbcopy`/`pbpaste`/`osascript`）实时双向同步文本，并支持把 Linux 截图（PNG）同步到 Mac 剪贴板。

> 注：不要再顺手把 `gnome-shell-extension-appindicator` 等额外组件与 `WaylandEnable=false` 混着折腾；Ubuntu 24.04 默认已内置 `ubuntu-appindicators@ubuntu.com` 扩展。

## 4. 何时可以去掉 clip-bridge（升级后复测 Deskflow 原生剪贴板）
Deskflow 原生剪贴板需要 portal 的 `InputCapture` 达到 v2（资料称需要 GNOME 51+、libportal 0.10+，未逐条核实）。以后升级 Ubuntu / GNOME 后，先看版本：
```bash
busctl --user get-property org.freedesktop.portal.Desktop /org/freedesktop/portal/desktop org.freedesktop.portal.InputCapture version
# 输出 u 1 → 仍不支持，继续用 clip-bridge；输出 u 2 或更高 → 在两端互相复制粘贴测试 Deskflow 原生剪贴板
```
原生能用后，停掉桥：`systemctl --user disable --now clip-bridge.service`，Mac 端停掉 `clip_bridge_mac.py`。
