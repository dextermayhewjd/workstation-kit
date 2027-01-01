# voice-handy-wayland — Linux GNOME Wayland 纯 CPU 本地离线语音输入

面向 **Linux（Ubuntu GNOME Wayland）且无独立 GPU / 老旧显卡无法走 Vulkan** 的机器，基于开源离线语音转文字工具 [Handy](https://github.com/cjpais/Handy) 组装一套**零云端、零焦点抢夺、快捷键与跨端习惯统一（默认 `Ctrl+Shift+K`）**的语音输入方案。

> [!IMPORTANT]
> 仓库里**只存脚本、systemd 模板与配置示例**。Handy 安装包（`.deb`）、2.2 GB 离线模型权重、录音 `.wav`、历史数据库 `history.db` 与个人 `settings_store.json` 全部留在本机，严禁提交到仓库。

---

## 为什么这套方案适合无 GPU 的 Linux 机器

| 维度 | 实测表现（i7-12700 纯 CPU + GT 730 禁用 Vulkan） |
| :--- | :--- |
| 离线模型 | `handy-computer/cohere-transcribe-2.0-gguf/cohere-transcribe-2.0-Q8_0.gguf`（~2.2 GB，支持中英混合） |
| 推理速度 | 约 **0.25s–0.40s** 出字（**6x–11x 实时速度**），无需独显与 GPU 显存 |
| 零焦点浮窗 | `handy-overlay.js`（XWayland GTK3 `POPUP`，`accept_focus=false` + 鼠标穿透 + 多屏居中），替代 GNOME 下会抢输入框焦点的 Handy 原生窗口 |
| 触发方式 | GNOME 自定义快捷键 `<Control><Shift>k` → `handy --toggle-transcription`（与 `fred` / Mac 豆包输入法保持一致） |
| 自动上屏 | `wl-copy` + `ydotool`（`Shift+Insert`），兼容终端、浏览器、VS Code 与 Electron 应用 |

---

## 文件清单

| 文件 | 作用 | 进仓库 |
| :--- | :--- | :--- |
| `handy-overlay.js` | XWayland 零焦点多屏悬浮条（监听 `handy.log` 的状态变化，不抢输入框光标） | ✅ |
| `systemd/handy-overlay.service` | 浮窗用户级 systemd 服务模板 | ✅ |
| `scripts/setup.sh` | 幂等初始化与护栏修复：依赖/权限检查、GNOME 快捷键、Handy Wayland 关键配置、启动浮窗 | ✅ |
| `scripts/check.sh` | 只读体检（接入 `wk doctor`；未安装 Handy 的主机自动跳过，不误报 ❌） | ✅ |
| `scripts/restart.sh` | 重启 Handy 与零焦点浮窗，并校验 DBus `SingleInstance` | ✅ |
| `scripts/logs.sh` | 查看过滤后的 Handy 核心日志（剔除 PulseAudio 心跳刷屏）与浮窗日志 | ✅ |
| `settings.overrides.json.example` | 推荐写入的 Wayland + CPU 关键配置字段示例 | ✅ |
| `~/.local/share/com.pais.handy/` | 本机 Handy 设置、历史库、录音、日志 | ❌ 仅本机 |
| `~/.cache/huggingface/hub/` | 本机下载的 GGUF 离线模型权重 | ❌ 仅本机 |

---

## 一次性初始化（Ubuntu GNOME Wayland）

### 1. 安装基础依赖与 Handy
```bash
sudo apt-get update && sudo apt-get install -y ydotool wl-clipboard gjs
sudo usermod -aG input "$USER"   # 让 ydotoold 有权访问 /dev/uinput（需注销重登生效）
```
从 [Handy Releases](https://github.com/cjpais/Handy/releases) 下载对应 `.deb` 安装（实测版本 `0.10.3`）：
```bash
sudo apt-get install -y ./Handy_*_amd64.deb
```

### 2. 首次启动 Handy 并下载模型
启动一次 Handy，在界面中下载离线模型（推荐 **Cohere Transcribe 2**，`cohere-transcribe-2.0-Q8_0.gguf`），让 Handy 生成初始 `~/.local/share/com.pais.handy/settings_store.json`。

### 3. 一键应用 Wayland 零焦点与快捷键配置
```bash
# 推荐通过 wk（默认绑定 Ctrl+Shift+K，锁定 CPU 推理，关闭原生浮窗改由零焦点浮窗接管）
wk run voice.setup

# 可选参数示例：
./tools/voice-handy-wayland/scripts/setup.sh \
  --binding '<Control><Alt>space' \   # 若作为 Deskflow Client 且避免与 Server 豆包 Ctrl+Shift+K 冲突
  --clipboard dont_modify \           # 避免与 clip-bridge 混用时把每次语音广播到其他机器剪贴板
  --accelerator cpu                   # cpu | auto | keep
```

### 4. 自检
```bash
wk doctor                 # 包含 voice.check（只读）
wk run voice.check        # 单独查看详细状态
```

---

## 日常运维命令（via `wk`）

| 命令 | 场景 |
| :--- | :--- |
| `wk run voice.check` | 检查 Handy / DBus / `ydotool` / 零焦点浮窗 / 快捷键与防抢焦点配置 |
| `wk run voice.guard-fix` | 在 Handy UI 里改过设置导致快捷键失灵或转换时光标跳出输入框：一键修正并重启 |
| `wk run voice.restart` | 语音识别完不粘贴或卡死：重启 Handy 与浮窗 |
| `wk run voice.logs` | 查看去掉 PulseAudio 心跳噪音后的近期日志 |
| `wk run voice.uninstall` | 卸载零焦点浮窗服务与 GNOME 语音快捷键（保留 Handy 本体与历史） |

---

## 关键护栏与排障

完整踩坑与根因见 [`notes/handy-wayland-voice.md`](../../notes/handy-wayland-voice.md)，核心记住四条：

1. **改快捷键不要只在 Handy 界面里改**：Wayland 下 `keyboard_implementation` 为 `"none"`，真正触发的是 GNOME 自定义快捷键；请用 `setup.sh --binding '<Control>...'`（且不要写 `<Primary>`，Mutter 不识别）。
2. **必须保持 `overlay_style: "none"`**：GNOME 不支持 `wlr-layer-shell`，开启 Handy 原生浮窗会退化成普通窗口，在进入录音/转写时直接抢走输入框焦点。
3. **老旧 GPU 锁定 `transcribe_accelerator: "cpu"`**：避免低算力或老驱动显卡走 Vulkan 报 `vk::Device::createComputePipeline: ErrorUnknown` 后反复重启 worker。
4. **与 `clip-bridge` / Deskflow 共存**：若同时开着剪贴板桥且不想把语音文本同步到其他主机，给 `setup.sh` 传 `--clipboard dont_modify`；若在多机共用 `Ctrl+Shift+K` 时发现被 Server 端先拦截，可给副机换 `--binding '<Control><Alt>space'`。
