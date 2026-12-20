---
name: agy-mode
description: >-
  Use when switching the Antigravity CLI (agy) between subscription quota and a
  personal Gemini API key (BYOK, modelProvider=gemini + GEMINI_API_KEY) — e.g.
  "订阅额度快用完了切到 API Key", "额度刷新了切回订阅", "替换/轮换 Gemini API Key",
  "领取 AI Studio 每月 Cloud 额度后让 agy 用它", or troubleshooting agy failing
  to start because GEMINI_API_KEY is missing.
---

# agy-mode：订阅 ⇄ Gemini API Key 切换

所有可以固定下来的逻辑都在 `tools/agy-mode/`（使用说明见 [`tools/agy-mode/README.md`](../../../tools/agy-mode/README.md)）。本 Skill 只规定 Agent 的操作流程和红线。

## 红线

1. **绝不在对话、日志、命令行参数或仓库文件里出现 Key 明文。** 写入 Key 只能由用户本人在终端运行 `agy-mode set-key`（输入不回显）或用管道传入。Agent 不要代替用户粘贴 Key，也不要 `cat` Key 文件或执行 `security ... -w` / `secret-tool lookup` 把 Key 打出来。
2. **不要手改 `~/.gemini/antigravity-cli/settings.json` 里的 `modelProvider`**，一律通过 `agy-mode api|sub`，否则 `state.json` 记录的原值会对不上，`sub` 还原时可能出错。
3. 本地 config、Key、状态、备份只能放在 `~/.config/agy-mode/`，禁止复制进仓库。脚本会拒绝把 Key 文件放在 git 工作区里。
4. Workspace / Team / Enterprise 账号不支持 BYOK，遇到这类账号直接告知，不要尝试。
5. 不要修改 agy 二进制、内部文件或其登录凭据。只能使用官方开关：`modelProvider`、`GEMINI_API_KEY`、`GOOGLE_GEMINI_BASE_URL`。

## 操作路由

| 用户意图 | 执行 |
| :--- | :--- |
| 新机首次配置 | `./tools/agy-mode/install.sh`，然后**请用户自己**运行 `agy-mode set-key --verify`，最后 `agy-mode doctor` |
| 订阅快用完，切到 API | `agy-mode status` 确认当前是 sub → `agy-mode api`（有进行中的对话时默认会等它们结束）→ 提醒用户退出并重开 agy 会话 |
| 订阅刷新，切回 | `agy-mode usage` 看额度 → `agy-mode sub` → 重开会话 |
| 换 Key / Key 泄露 | 先请用户在 AI Studio 删除旧 Key、生成新 Key → 用户运行 `agy-mode set-key --verify` |
| agy 启动报缺少 `GEMINI_API_KEY` | `agy-mode status`：如果是 api 模式但 Key 未设置，就 `set-key`，或者 `agy-mode sub` |
| settings.json 被改坏 | `agy-mode restore`（用最近一次备份恢复），再 `agy-mode status` |
| 判断 Key 有效还是被限流 | `agy-mode doctor`：200 表示正常，401/403 表示 Key 无效或被限制，429 表示被限流 |

## 切换后要提醒用户

- 已经打开的 agy 会话仍是旧模式，要退出后重开（可以用 `agy -c` 接续原对话）。
- API 模式只能用 Gemini 系列模型；为控制成本，执行类任务用 Hydrogen，并保持 `--effort medium`。
- 用量在 AI Studio 的 Usage 页面查看（链接见 config 里的 `BILLING_URL`）。
