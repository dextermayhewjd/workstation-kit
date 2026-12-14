# Workstation Kit

个人私有的跨设备工作站工具与配置集成仓库，沉淀在 **Linux（家里 / 公司）+ macOS** 之间复用的工具方案、装机清单与实战排障备忘。

> **维护原则**：小而可执行；只存轻量纯文本、幂等脚本与模板；严禁提交任何私钥、证书、密码、Token 或大体积源码包。

---

## 目录导航

| 目录 / 模块 | 适用平台 | 内容说明 |
| :--- | :--- | :--- |
| [`tools/kvm-deskflow-solaar/`](tools/kvm-deskflow-solaar/README.md) | Linux (Ubuntu X11/Wayland) + macOS | **Deskflow 软 KVM + Solaar**：一套 HHKB Hybrid + MX Master 3S 统一控制 Linux 主力机与 Mac，免切蓝牙、一键脚本与补丁 |
| [`tools/wayland-clip-bridge/`](tools/wayland-clip-bridge/README.md) | Ubuntu 24.04 (GNOME 46 Wayland) + macOS | **GNOME Wayland 双向剪贴板桥**：补齐 GNOME 46 `InputCapture v1` 下 Deskflow 无法同步剪贴板的限制（走 Xwayland、无扩展无注销、Token 鉴权、支持文本与 Linux→Mac PNG 截图） |
| [`bootstrap/`](bootstrap/README.md) | Ubuntu / macOS | 新机初始化清单模板（含 macOS `Brewfile` 起步模板与导出命令） |
| [`notes/`](notes/README.md) | Linux / macOS | 实战踩坑速查卡（Wi-Fi 省电高延迟、Solaar udev 与中文主机名崩溃、HHKB 跨端快捷键透传） |

---

## 新机一次性配置清单（之后全部自动）

**Linux（Ubuntu 24.04 GNOME Wayland）**
```bash
cd ~/projects/workstation-kit
./tools/kvm-deskflow-solaar/scripts/setup-linux.sh --autostart   # Deskflow + 登录自启（需 sudo）
./tools/wayland-clip-bridge/scripts/install-linux.sh             # 剪贴板桥 systemd 服务（登录自启）
```
然后在 Deskflow 界面里手动一次：选 Server → Configure 把 Mac 放到**相邻**格子 → 取消勾选 **Clipboard sharing** → Start。

**Mac**
```bash
brew tap deskflow/tap && brew install deskflow                    # Deskflow 客户端（设置里勾选开机启动）
cd ~/workstation-kit && git pull
./tools/kvm-deskflow-solaar/scripts/mac-linux-style-shortcuts.sh  # Ctrl+C/V，终端 Ctrl+Shift+C/V
./tools/wayland-clip-bridge/scripts/install-mac.sh                # 剪贴板桥 LaunchAgent（登录自启）
```

| 组件 | 自动方式 | 检查命令 |
| :--- | :--- | :--- |
| Linux Deskflow | `~/.config/autostart/deskflow.desktop` + `startCoreWithGui=true` | `pgrep -a deskflow` |
| Linux 剪贴板桥 | `systemctl --user` 服务 `clip-bridge` | `curl -s localhost:24801/health` |
| Mac Deskflow | Deskflow 设置 / 登录项 | — |
| Mac 剪贴板桥 | LaunchAgent `com.workstationkit.clip-bridge` | `tail ~/Library/Logs/clip-bridge-mac.log` |
| Mac 快捷键 | 系统偏好，一次设置永久生效 | `defaults read -g NSUserKeyEquivalents` |

---

## 高频场景速查

### 1. 公司 Linux 新机 3 分钟复刻（不碰 Solaar 源码）
```bash
git clone https://github.com/dextermayhewjd/workstation-kit.git ~/workstation-kit
cd ~/workstation-kit/tools/kvm-deskflow-solaar

# 先测能否连通 Mac（能通直接用 Deskflow；内网隔离则用物理 USB 切换器）
ping -c 5 dextermayhewdeMacBook-Pro.local

# 有线网：
./scripts/setup-linux.sh --autostart

# 仅当 Linux 自己走 Wi-Fi 时（顺便关闭 Wi-Fi 省电；有线网不需要）：
./scripts/setup-linux.sh --wifi "<公司5GHz-WiFi名称>" --autostart
```

### 2. Mac 同步软件清单到本仓库（推荐在 Mac 上跑一次）
```bash
git clone https://github.com/dextermayhewjd/workstation-kit.git ~/workstation-kit
cd ~/workstation-kit
brew bundle dump --force --file=bootstrap/Brewfile
git add bootstrap/Brewfile && git commit -m "Update macOS Brewfile" && git push
```

---

## 当前环境备注（`fred` 工作站：RTX 4090 / 有线网 / Wayland）
- Linux 主力机（`fred`）：**有线网**（`enp5s0`），**无蓝牙**，使用 Logi Bolt 接收器（鼠标通道 1）。
- **保持 Wayland，勿切 Xorg**：Kernel 7.0 + NVIDIA 595 驱动下强制 `WaylandEnable=false` 会导致卡死，详见 [`notes/nvidia-wayland-and-clipboard.md`](notes/nvidia-wayland-and-clipboard.md)。
- **剪贴板共享**：GNOME 46 Wayland 下 Deskflow 仅负责键鼠，剪贴板由 [`tools/wayland-clip-bridge/`](tools/wayland-clip-bridge/README.md) 补齐。
- Mac 走 Wi-Fi 时的延迟尖峰排查见 [`notes/linux-wifi-latency.md`](notes/linux-wifi-latency.md)。

---

## 仓库结构与扩充规范

```text
workstation-kit/
├── README.md                        # 总索引（每加一个模块在这里补一行）
├── .gitignore                       # 防敏感文件提交（.pem/.key/.env/token 等）
├── tools/                           # 独立工具方案：1 个工具 = 1 个独立子目录
│   ├── kvm-deskflow-solaar/         # Deskflow + Solaar 跨设备键鼠共享
│   └── wayland-clip-bridge/         # GNOME 46 Wayland ↔ macOS 双向剪贴板桥
├── bootstrap/                       # 新机装机清单（Brewfile / 系统基础包）
│   ├── README.md
│   └── Brewfile
└── notes/                           # 短平快的踩坑备忘卡（只记不想踩第二次的坑）
    ├── README.md
    ├── linux-wifi-latency.md
    ├── nvidia-wayland-and-clipboard.md
    ├── deskflow-wayland-gnome.md
    ├── solaar-bluetooth-and-utf8.md
    └── hhkb-mac-shortcuts.md
```

**新增内容规则**：
1. 新工具放进 `tools/<工具名>/`，自带一份简短 `README.md` + 可重复执行的脚本/模板。
2. 家里和公司有差异的值（IP、Wi-Fi 名、主机通道）一律通过参数或分环境模板隔离，绝不硬编码提交。
3. 新踩的坑超过 5 分钟才定位出来的，花 1 分钟在 `notes/` 记一张卡片，避免下次重复排查。
