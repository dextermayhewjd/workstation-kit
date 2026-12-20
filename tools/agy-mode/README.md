# agy-mode — Antigravity CLI 订阅 ⇄ Gemini API Key（BYOK）一键切换

平时用 **订阅额度**；订阅快用完时切到 **自带 Gemini API Key**（扣 AI Studio 里领取的每月 Google Cloud 额度）；订阅刷新后再切回来。对应官方的 BYOK 机制：`settings.json` 里的 `"modelProvider": "gemini"` + 环境变量 `GEMINI_API_KEY`。

> [!IMPORTANT]
> 仓库里**只有脚本和模板**。Key、本地 config、切换状态、settings 备份全部放在本机的 `~/.config/agy-mode/`（目录 700、文件 600），Key 优先存系统钥匙串（macOS Keychain / GNOME Keyring）。BYOK 只支持**个人 Google 账号**，Workspace / Team / Enterprise 账号不支持。

## 文件

| 文件 | 作用 | 进仓库 |
| :--- | :--- | :--- |
| `bin/agy-mode` | 主脚本：`api`（切到 API）/ `sub`（切回订阅）/ `set-key`（写入或替换 Key）/ `status` / `doctor` / `restore` / `exec` | ✅ |
| `install.sh` | 幂等安装：链接 `~/.local/bin/agy-mode`，生成本地 config，在 `~/.bashrc` / `~/.zshrc` 挂 hook；`--uninstall` 卸载 | ✅ |
| `shell/agy-mode.sh` | shell hook：把 `agy` 包一层，**只在 API 模式下给 agy 进程注入 Key**，当前 shell 不留 Key | ✅ |
| `agy-mode.conf.example` | 本地 config 模板，所有可能要改的参数都在这里 | ✅ |
| `~/.config/agy-mode/config` | 本机实际使用的 config（由模板复制） | ❌ 仅本机 |
| `~/.config/agy-mode/state.json` | 切换前的原值，`sub` 时据此还原 | ❌ 仅本机 |
| `~/.config/agy-mode/backups/` | 每次修改 settings.json 前的备份（保留最近 20 份） | ❌ 仅本机 |
| Key | Keychain / GNOME Keyring；都没有时用 `~/.config/agy-mode/gemini_api_key`（600） | ❌ 仅本机 |

## 一次性准备（每台机器）

1. **领取额度、拿到 Key**（浏览器里做，只需一次）：用订阅所在的个人 `@gmail.com` 登录 [Google AI Studio](https://aistudio.google.com/) → 左侧 **Claim monthly credits** → 选择或新建 GCP 项目 → 设置 **Prepay** 账单，确认额度**自动抵扣**（auto-apply 保持勾选）→ **Get API key** 生成 Key。建议同时在 GCP 账单里设预算告警。
2. 安装并写入 Key：
   ```bash
   ./tools/agy-mode/install.sh
   exec $SHELL -l                  # 让 hook 生效
   agy-mode set-key --verify       # 粘贴 Key（不回显），会实际调用一次 Gemini API 验证
   $EDITOR ~/.config/agy-mode/config   # 可选：填 GCP_PROJECT_ID、调整 API_DEFAULT_ARGS 等
   agy-mode doctor
   ```
   也可以从密码管理器管道传入：`pass show gemini | agy-mode set-key`。

## 日常切换

```bash
agy-mode status          # 当前是 sub 还是 api
agy-mode api             # 订阅快用完 → 切到 API Key（先备份 settings.json，再重启共享 server）
agy-mode sub             # 订阅刷新 → 切回订阅（还原切换前的原值；登录状态一直保留，不用重新登录）
agy-mode set-key         # 替换 Key（Key 轮换后、换项目时）
agy-mode usage           # 查看订阅额度（透传 agy usage）
agy-mode restore         # 兜底：用最近一次备份覆盖 settings.json
```

- `api` / `sub` 默认执行 `agy server restart --wait`，会等进行中的对话结束再重启；加 `--force` 立即重启，加 `--no-restart` 不动 server。**已经打开的 agy 会话不会自动换模式，需要退出后重开**（可以用 `agy -c` 接着原对话）。
- 本机没有 Key 时 `agy-mode api` 会直接拒绝，保持在订阅模式。settings.json 不是合法 JSON 时不做任何改动。
- API 模式下每次启动都会显示黄色提示 `API 模式：本会话按 Gemini API Key 计费`，交互或 `-p` 启动时会自动加上 `API_DEFAULT_ARGS`（默认 `--effort medium`）。
- 想绕过 hook 直接调用原始 agy：`command agy ...`。

## 注意事项

- **BYOK 只提供 Gemini 系列模型**，Claude 等第三方模型在 API 模式下不可用。
- **成本主要花在重复读上下文上**：Agent 每一轮都会重新计费长上下文，思考 token 也收费。建议执行类任务用 Hydrogen、规划用 Neon；切换后先 `/compact` 压缩上下文。
- **AI Studio 有速率上限**：低档位容易出现 429，`agy-mode doctor` 能区分"Key 无效"和"被限流"。
- **桌面版 Antigravity App 不受本工具影响**，在 App 里需要到 **Settings › Models › API Keys** 单独设置，然后点 Relaunch。
- **未实测项**：对话历史能否跨 provider 恢复；以及 `agy usage --json` 的字段格式，所以暂时没有做"额度刷新自动提醒"的定时器。
