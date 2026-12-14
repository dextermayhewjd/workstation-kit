# GNOME Wayland ↔ macOS 双向剪贴板桥（wayland-clip-bridge）

专为 **Ubuntu 24.04（GNOME 46 Wayland）+ macOS** 打造的无感、轻量剪贴板同步方案，与 Deskflow 互补：
- **Deskflow**：负责键鼠跨屏切换（在 GNOME 46 Wayland 的 `InputCapture v1` 下原生剪贴板不可用）
- **wayland-clip-bridge**：通过轻量 GNOME Shell 扩展原生读写 Wayland 剪贴板，零弹窗、零闪烁、不抢焦点、无需 sudo，搭配纯 Python 标准库服务与 Mac 客户端实现实时双向同步。

---

## 能力与安全特性

- **双向实时文本同步**：Ubuntu ↔ Mac 毫秒级长轮询推送，带 `sha256` 双重防回环。
- **Linux 截图 → Mac 同步**：在 Ubuntu 上复制 PNG 截图时自动同步到 Mac 剪贴板。
- **零外部依赖**：Linux 端使用系统自带 `python3-gi`；Mac 端仅用 Python 3 标准库 + `pbcopy`/`pbpaste`/`osascript`。
- **Token 鉴权**：Bearer Token 存于 `~/.config/clip-bridge/token`（权限 `600`）；私有仓库内置于 `mac-config.json` 方便多机复用，公开前务必轮换。
- **锁屏保护**：GNOME 扩展仅在 `user` 会话模式运行，锁屏自动暂停，解锁自动恢复。

---

## Linux 端安装（Ubuntu 24.04 GNOME 46 Wayland，无需 sudo）

```bash
cd ~/projects/workstation-kit/tools/wayland-clip-bridge
chmod +x scripts/install-linux.sh
./scripts/install-linux.sh
```

> **重要**：GNOME Wayland 下新安装的本地扩展需要**安全注销并重新登录一次 Ubuntu**（保持默认 Ubuntu Wayland，不要切 Xorg）才会加载。

重新登录后验证：
```bash
curl -s http://127.0.0.1:24801/health
# 期望输出：{"ok": true, "extension_ready": true, "seq": ...}
```

如果本机启用了 UFW 防火墙，需放行 `24801/tcp`（可只放行 Mac IP）：
```bash
sudo ufw allow from <MAC_IP> to any port 24801 proto tcp
```

---

## Mac 端运行（零依赖）

> 本仓库为**私有仓库**，Token 与服务器地址已内置在 [`mac-config.json`](mac-config.json)。Mac 上 `git pull` 后直接运行即可：
> ```bash
> python3 ~/workstation-kit/tools/wayland-clip-bridge/clip_bridge_mac.py
> ```
> ⚠️ 仓库若改为公开，必须先轮换 Token（删除 `~/.config/clip-bridge/token` 与 `mac-config.json` 后重跑 `install-linux.sh`）。

以下为手动指定参数的方式：

1. 在 Linux 上查看本机生成的 Token：
   ```bash
   cat ~/.config/clip-bridge/token
   ```
2. 在 Mac 上拉取本仓库（或只复制 `clip_bridge_mac.py`），首次运行并保存配置（写入 `~/.config/clip-bridge/mac.json`，权限 `600`）：
   ```bash
   python3 ~/workstation-kit/tools/wayland-clip-bridge/clip_bridge_mac.py \
     --server http://<LINUX_IP>:24801 \
     --token "<刚才查到的TOKEN>" \
     --save-config
   ```
3. 以后只需直接启动：
   ```bash
   python3 ~/workstation-kit/tools/wayland-clip-bridge/clip_bridge_mac.py
   ```

### 可选：Mac 开机自启（LaunchAgent）
```bash
sed "s|__MAC_SCRIPT__|$HOME/workstation-kit/tools/wayland-clip-bridge/clip_bridge_mac.py|g" \
  ~/workstation-kit/tools/wayland-clip-bridge/macos/com.workstationkit.clip-bridge.plist \
  > ~/Library/LaunchAgents/com.workstationkit.clip-bridge.plist
launchctl load -w ~/Library/LaunchAgents/com.workstationkit.clip-bridge.plist
```

---

## 常用排障

- 查看 Linux 服务状态与日志：
  ```bash
  systemctl --user status clip-bridge.service
  journalctl --user -u clip-bridge.service -n 30 --no-pager
  ```
- 查看 GNOME 扩展状态：
  ```bash
  gnome-extensions info clip-bridge@workstation-kit
  ```
- 如果 `extension_ready` 仍为 `false`：确认是否已注销重登过一次，并检查 `journalctl --user -b /usr/bin/gnome-shell | grep -i clip-bridge`。
