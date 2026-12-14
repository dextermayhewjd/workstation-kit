# Linux 主力机 + Mac 统一键鼠切换方案（Deskflow + Solaar）

这是一份可直接放入个人私有仓库的轻量环境复刻包（**不含任何 TLS 私钥、Wi-Fi 密码或源码整包**），用于在家中与公司两套对称桌面环境中实现 **HHKB Hybrid + Logitech MX Master 3S 单一体验、免切蓝牙、剪贴板双向互通**。

---

## 一、设备与拓扑约定

| 场景 | 桌面主力机（Deskflow Server） | 键盘（HHKB Hybrid） | 鼠标（MX Master 3S） | 便携副机（Deskflow Client） |
| :--- | :--- | :--- | :--- | :--- |
| **公司** | 公司 Linux | 有线直连公司 Linux（`Fn+Ctrl+0`） | **通道 1**：Bolt 接收器 | Mac（`dextermayhewdeMacBook-Pro.local`） |
| **家里** | 家里 Linux（`fredkeira-workstation`） | 有线直连家里 Linux（`Fn+Ctrl+0`） | **通道 3**：蓝牙直连家里 Linux | Mac（`dextermayhewdeMacBook-Pro.local`） |
| **外出 / 单用 Mac** | 无 | 蓝牙通道（备胎） | **通道 2**：蓝牙直连 Mac（备胎） | Mac |

> **核心原则**：无论在公司还是家里，键鼠都固定连接在当下的 Linux 主力机上，不再反复切蓝牙；由 Deskflow 通过局域网把键鼠和剪贴板实时共享给 Mac，两边统一开启 TLS 加密。

---

## 二、公司 Linux 5 分钟复刻步骤

> **极简原则**：只要公司内网能跑 **Deskflow**，公司电脑**完全不需要下载或安装 Solaar**（Linux 内核自带罗技 Bolt 接收器驱动，插上就能直接用）。只需从云端私有仓库 `git clone` 本目录，跑一条脚本即可。

### 第 0 步：先测公司内网互通（最关键！）
在公司 Linux 终端测试能否 ping 通 Mac（替换成 Mac 局域网 IP 或 `.local` 名称）：
```bash
ping -c 5 dextermayhewdeMacBook-Pro.local
```
- **能通且延迟低（有线 `< 1ms` / 5GHz Wi-Fi `< 5ms`）** → 继续下方 Deskflow 安装。
- **被公司网段隔离完全不通** → 走硬件 Plan B：在公司桌边放一个 **2 进 1 出 USB 切换器**，把 HHKB 线 + Bolt 接收器同时插进切换器，一按桌面按钮同步硬切公司 Linux ↔ Mac。

### 第 1 步：一键安装 Deskflow（可选同时装 Solaar 与开机自启）
```bash
chmod +x scripts/setup-linux.sh

# 有线网环境（推荐）：
./scripts/setup-linux.sh --autostart

# 若公司也走 5GHz Wi-Fi 且需要同时安装 Solaar：
./scripts/setup-linux.sh --wifi "<你的5GHz-WiFi名称>" --autostart --with-solaar
```

### 第 2 步：Deskflow 界面 3 项必选配置
打开 Deskflow（`flatpak run org.deskflow.deskflow`）：
1. 模式选 **Use this computer's keyboard and mouse (Server)**。
2. 点击 **Configure**，按实际桌面摆放把 `dextermayhewdeMacBook-Pro.local` 拖到左/右侧。
3. 开启以下选项并点击 **Start**：
   - **Use relative mouse moves**：勾选（让 Mac 端系统鼠标跟踪速度/加速度生效，不必改鼠标 DPI）
   - **Enable TLS encryption**：保持开启（家里与公司配置统一，防止公司局域网按键与剪贴板明文传输）
   - **Clipboard sharing**：默认已开启（双向共享，默认上限 3MB，可按需调大）

### 第 3 步：Mac 端连接（只需装一次）
```bash
brew tap deskflow/tap
brew install deskflow
```
*(若从 GitHub Releases 下载 `.dmg` 提示“已损坏”，执行 `xattr -c /Applications/Deskflow.app`。)*

- 首次运行按提示在 **系统设置 → 隐私与安全性 → 辅助功能** 中允许 Deskflow。
- 模式选 **Client**，填入当前 Linux 的局域网 IP（或 `<Linux主机名>.local`），两边核对一次 TLS 指纹点 **Accept**。
- 在公司与家里切换时，只需在 Mac 端切换 Server 地址即可。

---

> [!IMPORTANT]
> **GNOME Wayland（Ubuntu 24.04 / GNOME 46）下 Deskflow 原生剪贴板不可用**，只负责键鼠；剪贴板请配合 [`../wayland-clip-bridge/`](../wayland-clip-bridge/README.md)。Wayland 下的其他坑（屏幕需相邻、portal 会话断开等）见 [`../../notes/deskflow-wayland-gnome.md`](../../notes/deskflow-wayland-gnome.md)。上面的剪贴板说明仅适用于 X11 会话。

## 三、延迟优化与排障速查

详细排查与实测命令已拆分为独立备忘卡：
- **GNOME Wayland 下 Deskflow 踩坑（布局、断连、托盘、告警）**：[`../../notes/deskflow-wayland-gnome.md`](../../notes/deskflow-wayland-gnome.md)
- **Wi-Fi 省电 / 2.4GHz 卡顿尖峰优化**：[`../../notes/linux-wifi-latency.md`](../../notes/linux-wifi-latency.md)
- **HHKB 透传 `Ctrl+Shift+K`（豆包输入法）与 Mac 指针手感**：[`../../notes/hhkb-mac-shortcuts.md`](../../notes/hhkb-mac-shortcuts.md)
- **Solaar udev 权限、1.1.20 中文主机名补丁与通道编号**：[`../../notes/solaar-bluetooth-and-utf8.md`](../../notes/solaar-bluetooth-and-utf8.md)

*(备用蓝牙切换规则模板见 `solaar/rules-home.yaml` 与 `solaar/rules-office.yaml`，中文补丁脚本见 `solaar/patch-hidpp20-utf8.py`。)*

---

## 四、仓库同步说明

本目录已作为独立模块集成在私有仓库 `dextermayhewjd/workstation-kit` 中（路径：`tools/kvm-deskflow-solaar/`）。在任意新电脑上只需：

```bash
git clone https://github.com/dextermayhewjd/workstation-kit.git
cd workstation-kit/tools/kvm-deskflow-solaar
./scripts/setup-linux.sh --autostart
```
