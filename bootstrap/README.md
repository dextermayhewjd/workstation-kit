# 新机一键初始化（Bootstrap）

用于在新 Ubuntu 工作站或新 Mac 上直接一键套用本仓库固化好的跨设备键鼠、剪贴板与统一快捷键方案。

---

## 1. Ubuntu 工作站（主力机）

```bash
# 完整初始化（Ubuntu 24.04，自动识别 X11 / Wayland，可重复执行）：
#   - 安装 Deskflow（Flatpak）并托管为 systemd --user（含崩溃自启与看门狗）
#   - 校正 Deskflow 配置：Modifier keys 全部恢复默认（清除旧版 Ctrl↔Super 互换残留）
#   - X11：开启 Deskflow 原生剪贴板，不装 clip-bridge（已装则停用）
#   - Wayland：关闭 Deskflow 剪贴板，安装 wayland-clip-bridge；portal InputCapture ≥ v2 时提示可退役
./bootstrap/linux.sh

./bootstrap/linux.sh --check                  # 只检测环境与配置，不改动
./bootstrap/linux.sh --session wayland        # 手动指定会话（ssh 远程运行检测不到时）
./bootstrap/linux.sh --no-clip-bridge         # Wayland 下不装桥（InputCapture ≥ v2 验证后）
./bootstrap/linux.sh --wifi "<5GHz-WiFi名称>" --with-solaar --skip-ufw   # 透传给 setup-linux.sh
```

| 会话 | Deskflow 剪贴板 | clip-bridge | 典型主机 |
| :--- | :--- | :--- | :--- |
| `x11` | 开（`enableClipboard=true`） | 不装 / 停用 | 家里 `fredkeira-workstation` |
| `wayland` + InputCapture v1 | 关 | 安装 | 公司 `fred`（GNOME 46） |
| `wayland` + InputCapture ≥ v2 | 验证后可开 | `--no-clip-bridge` 退役 | 未来 GNOME 升级后 |

脚本跑完后在 Deskflow 界面手动确认 1 次：
1. 选 **Server**；Configure 中把 Mac 放到本机**紧挨着的格子**。
2. Mac 屏幕的 **Modifier keys 保持默认**（不要互换 `Ctrl ↔ Super`，由 Mac 端 Hammerspoon 统一处理）。
3. 勾选 **Use relative mouse moves**，保持 **TLS** 开启；**Clipboard sharing** 由脚本按会话设置（X11 勾选 / Wayland 取消）→ 点 **Start**。

---

## 2. macOS（便携副机）

```bash
# 一键初始化（家里与公司通用）：
#   - 通过 Homebrew 安装 Deskflow 并加入登录项
#   - 安装并配置 Hammerspoon CGEventTap（普通 App Ctrl+C/V/X、终端 Ctrl+Shift+C/V、单按 Super_L/⌘ 触发 F3 Mission Control）+ VS Code keybindings.json
#   - 安装 clip-bridge LaunchAgent（登录自启、崩溃自动拉起）
./bootstrap/mac.sh
```

首次需手动确认 1 次：
1. **系统设置 → 隐私与安全性 → 辅助功能**：同时勾选允许 **Deskflow** 与 **Hammerspoon**。
2. Deskflow 选 **Client**，填 Linux 主机 IP（或 `<主机名>.local`），核对 TLS 指纹点 **Accept**。
3. 确认 Terminal 顶部菜单「终端 → 安全键盘输入」**未勾选**。

---

## 3. macOS Homebrew 软件清单（Brewfile）

### 导出当前 Mac 的全量软件清单
```bash
brew bundle dump --force --file=bootstrap/Brewfile
```

### 在新 Mac 上一键恢复
```bash
brew bundle --file=bootstrap/Brewfile
```

> 注：如果从 GitHub Releases 手动下载的 `.dmg`（如 Deskflow）提示“已损坏”，执行 `xattr -c /Applications/<AppName>.app` 即可解除隔离属性。
