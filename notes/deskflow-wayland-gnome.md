# Deskflow 在 Ubuntu 24.04 GNOME Wayland 下的踩坑记录（`fred`，2026-12）

## 最终可用组合（已验证）
| 层 | 方案 |
| :--- | :--- |
| 会话 | Ubuntu（**Wayland**，不要切 Xorg，见 [nvidia-wayland-and-clipboard.md](nvidia-wayland-and-clipboard.md)） |
| 键鼠 | Deskflow 1.27.0（Flatpak）Server，Mac 为 Client，TLS 开启 |
| 剪贴板 | [`tools/wayland-clip-bridge/`](../tools/wayland-clip-bridge/README.md)（Deskflow 原生剪贴板在 GNOME 46 不可用） |
| 网络 | Linux 有线 `192.168.130.88`，Mac Wi-Fi `192.168.130.11`，延迟约 2.7ms |

Server 布局（`~/.var/app/org.deskflow.deskflow/config/Deskflow/deskflow-server.conf`，Mac 在右）：
```text
section: links
	fred:
		right = dextermayhewdeMacBook-Pro.local
	dextermayhewdeMacBook-Pro.local:
		left = fred
end
```

## 坑与对策
1. **装完 Flatpak 后菜单里找不到 Deskflow**：首次安装 flatpak 后 `XDG_DATA_DIRS` 不含 flatpak 导出目录，需注销重登；临时用 `flatpak run org.deskflow.deskflow`。
2. **窗口"打不开"**：`closeToTray=true`，窗口关到托盘里了。从终端再运行一次 `flatpak run org.deskflow.deskflow` 把窗口叫出来。
3. **连上了但鼠标过不去**：日志 `no input capture pointer barriers found`，原因是 Configure 里两台屏幕没有**紧挨着**（`links` 为空）。在网格中把 Mac 拖到 `fred` 相邻格子即可。
4. **用一阵后突然断开**：日志 `ei: Disconnected by EIS` + `portal input capture session was closed, exiting`。GNOME 关闭了输入捕获 portal 会话，core 退出。已由 `deskflow-watchdog` 自动处理（约 45s 内重启 Deskflow，Mac 自动重连）。
5. **无害告警**：`can't open xkb display`、`failed to prevent system from going to sleep`、`GlobalShortcuts` 缺失（Deskflow 热键不转发，但普通组合键如 `Ctrl+Shift+K` 照常透传）、`AtSpiAdaptor ...`。
6. **`peer did not return a certificate`**：用 `openssl s_client` 测试 24800 时产生，是测试客户端没带证书，与 Mac 无关。
7. **GDM 齿轮里没有 "Ubuntu on Xorg"**，且容易误选 "GNOME Classic"（界面变成老式样子）。选 **Ubuntu** 即恢复。

## 主机区分
- `fred`：RTX 4090，**无蓝牙**，只有 Logi Bolt 接收器（鼠标通道 1），有线网，Wayland。
- `fredkeira-workstation`（家里）：有蓝牙（鼠标通道 3），文档原方案在 X11 下验证。
