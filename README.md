# Workstation Kit

个人私有的跨设备工作站工具与配置集成仓库，沉淀在 **Linux（家里 / 公司）+ macOS** 之间复用的工具方案、装机清单与实战排障备忘。

> **维护原则**：小而可执行；只存轻量纯文本、幂等脚本与模板；严禁提交任何私钥、证书、密码或大体积源码包（本仓库为私有仓库，仅 `wayland-clip-bridge/mac-config.json` 含局域网同步 Token；若改为公开务必先轮换）。

---

## 只需记住一个命令：`wk`

```bash
wk              # 菜单：只列出本机适用的操作，输入编号或关键词（如「剪贴板」「api」「快捷键」）
wk 剪贴板        # 直接搜索并执行
wk doctor       # 一键体检：所有工具的只读检查，❌ 项附带修复入口
wk new <工具名>  # 新增一类工具：生成骨架，在 wk.actions 里登记后自动出现在菜单
```

新机器上跑完 `bootstrap/*.sh` 会自动安装 `wk`；也可以在仓库里手动运行 `./bin/wk install`。每个工具的操作都登记在各自的 `tools/<工具>/wk.actions` 里，格式说明见 [`tools/_template/wk.actions`](tools/_template/wk.actions)。

---

## 目录导航

| 目录 / 模块 | 适用平台 | 内容说明 |
| :--- | :--- | :--- |
| [`AGENTS.md`](AGENTS.md) + [`.agents/skills/workstation-setup/`](.agents/skills/workstation-setup/SKILL.md) | AI Agent 入口 | **Agent 自动加载的仓库规则与初始化/排障 Skill**（含硬性红线、初始化流程与故障决策表） |
| [`bootstrap/`](bootstrap/README.md) | Ubuntu / macOS | **新机一键初始化入口**（`linux.sh`、`mac.sh` 与 macOS `Brewfile`） |
| [`tools/kvm-deskflow-solaar/`](tools/kvm-deskflow-solaar/README.md) | Linux (Ubuntu Wayland/X11) + macOS | **Deskflow 软 KVM + 看门狗 + Hammerspoon 快捷键 + Solaar**：一套 HHKB Hybrid + MX Master 3S 统一控制 Linux 与 Mac |
| [`tools/wayland-clip-bridge/`](tools/wayland-clip-bridge/README.md) | Ubuntu 24.04 (GNOME 46 Wayland) + macOS | **GNOME Wayland 双向剪贴板桥**：走 Xwayland GTK3、无扩展无注销，补齐 GNOME 46 `InputCapture v1` 下 Deskflow 无法同步剪贴板的限制（支持文本与 Linux→Mac PNG 截图） |
| [`tools/agy-mode/`](tools/agy-mode/README.md) + [`.agents/skills/agy-mode/`](.agents/skills/agy-mode/SKILL.md) | Linux + macOS | **Antigravity CLI 订阅 ⇄ Gemini API Key（BYOK）一键切换**：`agy-mode api` / `sub` / `set-key`；仓库只存脚本与模板，Key/config 只在本机 `~/.config/agy-mode` |
| [`tools/voice-handy-wayland/`](tools/voice-handy-wayland/README.md) | Linux (GNOME Wayland · 纯 CPU) | **无 GPU 本地离线语音输入（Handy + 零焦点浮窗 + ydotool）**：Cohere Transcribe 2 纯 CPU 离线转写（~0.3s）、XWayland 零焦点悬浮条防抢输入框光标、GNOME `Ctrl+Shift+K` 快捷键与一键体检 |
| [`notes/`](notes/README.md) | Linux / macOS | 实战踩坑与排障备忘卡（20 条排障记录、Wayland 剪贴板/卡键/语音防抢焦点、NVIDIA 避坑、Wi-Fi 延迟、HHKB 快捷键） |

---

## 新机标准初始化（固化方案，之后全自动）

### 1. Linux 主力机初始化（Ubuntu 24.04）
```bash
git clone git@github.com:dextermayhewjd/workstation-kit.git ~/projects/workstation-kit
cd ~/projects/workstation-kit

# 先测能否连通 Mac（能通直接用 Deskflow；内网隔离则用物理 USB 切换器）
ping -c 5 dextermayhewdeMacBook-Pro.local

# 一键初始化：自动识别 X11/Wayland；安装 Deskflow + systemd 自启与看门狗，校正修饰键为默认；仅 Wayland 装剪贴板桥
# （--check 只检测不改动；可加 --wifi "<5GHz-SSID>" / --with-solaar / --skip-ufw）
./bootstrap/linux.sh
```

> 脚本按会话自动决策：**X11** 开 Deskflow 原生剪贴板、不装 `clip-bridge`；**Wayland** 关 Deskflow 剪贴板、装 `clip-bridge`（portal `InputCapture` ≥ v2 时提示可退役）。每次运行都会把 Deskflow 的 Modifier keys 校正回默认（清除旧版 `Ctrl↔Super` 互换残留，否则 Mac 上 `⌃⇧K` 豆包等快捷键会错位）。

Linux 端首次需在 Deskflow 界面手动确认 1 次：
1. 模式选 **Server**；点 **Configure** 把 `dextermayhewdeMacBook-Pro.local` 拖到本机**紧挨着的格子**（不可隔空）。
2. 双击 Mac 屏幕 → **Modifier keys**：**全部保持默认**（`Ctrl=Ctrl`、`Super=Super`，**不要互换**，统一交由 Mac 端 Hammerspoon 转换）。
3. 勾选 **Use relative mouse moves**，保持 **TLS** 开启；**Wayland 下取消勾选 Clipboard sharing**（改由 `clip-bridge` 接管，防旧缓存覆盖），X11 下保持勾选 → 点 **Start**。

### 2. Mac 副机初始化（一次固化，家里与公司通用）
```bash
git clone git@github.com:dextermayhewjd/workstation-kit.git ~/workstation-kit
cd ~/workstation-kit

# 一键初始化：安装 Deskflow & 加入登录项 + Hammerspoon 统一快捷键 + VS Code 终端绑定 + clip-bridge LaunchAgent
./bootstrap/mac.sh
```

Mac 端首次需手动确认 1 次：
1. **系统设置 → 隐私与安全性 → 辅助功能**：同时勾选允许 **Deskflow** 与 **Hammerspoon**。
2. Deskflow 选 **Client**，填当前 Linux 的局域网 IP（或 `<主机名>.local`），核对一次 TLS 指纹点 **Accept**。
3. 确认 Terminal 顶部菜单「终端 → 安全键盘输入」**未勾选**。

---

## 双端统一键盘逻辑（已固化到 Mac Hammerspoon + VS Code）

无论焦点在 Linux 还是 Mac，HHKB 使用同一套手法（且 Mac 原生 `⌘C/⌘V` 完整保留）：

| 操作 | Linux | Mac（经 Deskflow + Hammerspoon） |
| :--- | :--- | :--- |
| 普通 App 复制 / 粘贴 / 剪切 | `Ctrl+C / V / X` | `Ctrl+C / V / X`（转 `⌘C / ⌘V / ⌘X`） |
| 终端 复制 / 粘贴 | GNOME Terminal `Ctrl+Shift+C / V` | Terminal / iTerm2 等 `Ctrl+Shift+C / V` |
| 终端 中断命令 / shell 行编辑 | `Ctrl+C` / `Ctrl+A/E/R/W` | 原样透传（`Ctrl+C` 仍为 SIGINT） |
| VS Code 编辑器 / 内置终端 | 编辑器 `Ctrl+C/V`，终端 `Ctrl+Shift+C/V` | 与 Linux 一致（由 `keybindings.json` 按焦点区分） |
| 窗口总览（活动概览 / F3 调度中心） | 单按 `Super_L` | 单按同一键（`⌘`, `code=55`, ≤0.35s 松开）→ Mission Control (`F3`) |
| 豆包输入法 | `Ctrl+Shift+K` | `⌃⇧K` |

---

## 自动托管与自检

| 组件 | 自动方式 | 检查命令 |
| :--- | :--- | :--- |
| Linux Deskflow | `systemd --user`：`deskflow`（崩溃重启）+ `deskflow-watchdog`（core 掉线自动重启） | `systemctl --user is-active deskflow deskflow-watchdog` |
| Linux 剪贴板桥 | `systemd --user` 服务 `clip-bridge`（监听 `24801`） | `curl -s http://127.0.0.1:24801/health` |
| Mac Deskflow | 登录项（`bootstrap/mac.sh` 自动添加） | `ss -tn \| grep ':24800 '`（Linux 端查） |
| Mac 剪贴板桥 | LaunchAgent `com.workstationkit.clip-bridge` | `tail -n 10 ~/Library/Logs/clip-bridge-mac.log` |
| Mac 快捷键 | Hammerspoon `CGEventTap`（`workstation_linux_shortcuts.lua`）+ VS Code `keybindings.json` | `./tools/kvm-deskflow-solaar/scripts/mac-diagnose-shortcuts.sh`（加 `--probe` 抓包查 Alt/Cmd） |

---

## 公司（`fred`）↔ 家里（`fredkeira-workstation`）环境对照与切换

| 维度 | 公司主力机（`fred`） | 家里主力机（`fredkeira-workstation`） |
| :--- | :--- | :--- |
| 硬件与外设 | RTX 4090、有线网（`enp5s0`）、**无蓝牙**、Logi Bolt（鼠标通道 1） | 有蓝牙（鼠标通道 3）、有线/5GHz Wi-Fi |
| 显示会话 | **保持 Wayland**（Kernel 7.0 + NVIDIA 595 禁止 `WaylandEnable=false`，否则卡死） | **X11**（同样跑 `bootstrap/linux.sh`，自动走原生剪贴板分支） |
| 剪贴板通道 | 关闭 Deskflow Clipboard sharing → 走 `wayland-clip-bridge` | X11 下走 Deskflow 原生剪贴板（Mac 后台 `clip-bridge` 连不上公司 IP 不冲突） |
| Deskflow 修饰键 | **保持默认（不互换）** | **必须保持默认（不互换）**，避免与 Mac 端 Hammerspoon 双重冲突 |
| 切换时 Mac 操作 | Deskflow Client 填公司 IP（`192.168.130.88`） | Deskflow Client 切 `fredkeira-workstation.local`；快捷键无需任何改动 |

---

## Mac 同步软件清单（Brewfile）

```bash
cd ~/workstation-kit
brew bundle dump --force --file=bootstrap/Brewfile
git add bootstrap/Brewfile && git commit -m "Update macOS Brewfile" && git push
```

---

## 仓库结构与扩充规范

```text
workstation-kit/
├── README.md                        # 总索引与标准初始化入口
├── AGENTS.md                        # AI Agent 入口规则与硬性红线（agy / Codex 等自动加载）
├── .agents/
│   └── skills/
│       └── workstation-setup/
│           └── SKILL.md             # 跨设备初始化与排障 Skill（自动发现）
├── .gitignore                       # 防敏感文件提交（.pem/.key/.env/token 等）
├── bootstrap/                       # 新机一键初始化脚本与装机清单
│   ├── README.md
│   ├── linux.sh                     # Ubuntu 一键初始化（Deskflow + 看门狗 + clip-bridge）
│   ├── mac.sh                       # macOS 一键初始化（Deskflow + Hammerspoon + clip-bridge）
│   └── Brewfile                     # macOS Homebrew 清单
├── tools/                           # 独立工具方案：1 个工具 = 1 个独立子目录
│   ├── agy-mode/                    # Antigravity CLI 订阅 ⇄ Gemini API Key 切换
│   ├── kvm-deskflow-solaar/         # Deskflow + 看门狗 + Hammerspoon 快捷键 + Solaar
│   ├── voice-handy-wayland/         # GNOME Wayland 纯 CPU 离线语音输入（Handy + 零焦点浮窗）
│   └── wayland-clip-bridge/         # GNOME 46 Wayland ↔ macOS 双向剪贴板桥
└── notes/                           # 短平快的踩坑备忘卡（只记不想踩第二次的坑）
    ├── README.md
    ├── linux-wifi-latency.md
    ├── nvidia-wayland-and-clipboard.md
    ├── deskflow-wayland-gnome.md
    ├── failure-log-2026-12-fred.md
    ├── handy-wayland-voice.md
    ├── macos-modifier-diagnostics.md
    ├── solaar-bluetooth-and-utf8.md
    └── hhkb-mac-shortcuts.md
```

**新增内容规则**：
1. 新工具放进 `tools/<工具名>/`，自带一份简短 `README.md` + 可重复执行的脚本/模板。
2. 家里和公司有差异的值（IP、Wi-Fi 名、主机通道）尽量通过参数或分环境模板隔离。
3. 新踩的坑超过 5 分钟才定位出来的，花 1 分钟在 `notes/` 记一张卡片，避免下次重复排查。
