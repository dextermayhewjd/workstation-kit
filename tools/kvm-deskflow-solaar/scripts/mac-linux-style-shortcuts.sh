#!/usr/bin/env bash
set -euo pipefail

# 在 Mac 上实现与 Linux 一致的复制粘贴（兼容 Deskflow 键鼠注入，通吃所有 App）：
#
#   场景                     复制        粘贴        中断        说明
#   普通 App（浏览器/微信等） ⌃C          ⌃V          -           Hammerspoon CGEventTap -> ⌘C/⌘V
#   Terminal / iTerm2 等终端 ⌃⇧C         ⌃⇧V         ⌃C          Hammerspoon CGEventTap -> ⌘C/⌘V
#   VS Code / Cursor 编辑器  ⌃C          ⌃V          -           keybindings.json
#   VS Code / Cursor 终端    ⌃⇧C         ⌃⇧V         ⌃C          keybindings.json
#
# 特点：
#   - 原生 ⌘C / ⌘V / ⌘X 完全保留，单用 Mac 键盘不受影响
#   - 走 Quartz CGEventTap（Hammerspoon），能拦截 Deskflow 软件注入的按键（Karabiner 收不到）
#   - 不依赖 macOS 菜单快捷键（旧版 NSUserKeyEquivalents 在 Terminal/Chrome/Electron 下易失效）
#
# 用法：./mac-linux-style-shortcuts.sh          应用（可重复执行）
#       ./mac-linux-style-shortcuts.sh --undo   撤销

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KIT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
LUA_SRC="$KIT_DIR/macos/hammerspoon-linux-shortcuts.lua"

HS_DIR="$HOME/.hammerspoon"
HS_MOD="$HS_DIR/workstation_linux_shortcuts.lua"
HS_INIT="$HS_DIR/init.lua"
HS_MARKER='-- workstation-kit: linux-style copy/paste'

# 旧版 NSUserKeyEquivalents 清理列表（防止旧菜单覆盖和 Hammerspoon 发出的 ⌘C/⌘V 冲突）
OLD_TITLES=("Copy" "拷贝" "复制" "Paste" "粘贴" "Cut" "剪切")
OLD_DOMAINS=(
  "com.apple.Terminal"
  "com.googlecode.iterm2"
  "com.microsoft.VSCode"
  "com.todesktop.230313mzl4w4u92"
)

EDITOR_KEYBINDINGS=(
  "$HOME/Library/Application Support/Code/User/keybindings.json"
  "$HOME/Library/Application Support/Cursor/User/keybindings.json"
)

KB_PY='
import json, os, re, shutil, sys
path, mode = sys.argv[1], sys.argv[2]
WANT = [
  {"key": "ctrl+c", "command": "editor.action.clipboardCopyAction",  "when": "textInputFocus && !terminalFocus"},
  {"key": "ctrl+v", "command": "editor.action.clipboardPasteAction", "when": "textInputFocus && !terminalFocus"},
  {"key": "ctrl+x", "command": "editor.action.clipboardCutAction",   "when": "textInputFocus && !terminalFocus"},
  {"key": "ctrl+shift+c", "command": "workbench.action.terminal.copySelection", "when": "terminalFocus && terminalTextSelected"},
  {"key": "ctrl+shift+v", "command": "workbench.action.terminal.paste",         "when": "terminalFocus"},
]
sig = lambda e: (e.get("key"), e.get("command"))
data = []
if os.path.exists(path):
    raw = open(path, encoding="utf-8").read()
    txt = re.sub(r"^\s*//.*$", "", raw, flags=re.M)
    txt = re.sub(r",(\s*[\]}])", r"\1", txt)
    try:
        data = json.loads(txt) if txt.strip() else []
    except Exception as e:
        print(f"    ⚠️ 无法解析 {path}（{e}），未修改；请手动添加绑定"); sys.exit(0)
    shutil.copy2(path, path + ".bak")
mine = {sig(e) for e in WANT}
data = [e for e in data if sig(e) not in mine]
if mode == "apply":
    data += WANT
os.makedirs(os.path.dirname(path), exist_ok=True)
with open(path, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=4, ensure_ascii=False); f.write("\n")
print(f"    {mode}: {path}")
'

delete_key() {
  /usr/libexec/PlistBuddy -c "Delete :NSUserKeyEquivalents:$2" "$1" 2>/dev/null || true
}

cleanup_legacy_menu_shortcuts() {
  local global="$HOME/Library/Preferences/.GlobalPreferences.plist"
  for t in "${OLD_TITLES[@]}"; do
    delete_key "$global" "$t"
    for d in "${OLD_DOMAINS[@]}"; do
      delete_key "$HOME/Library/Preferences/$d.plist" "$t"
    done
  done
  killall cfprefsd 2>/dev/null || true
}

apply() {
  echo "==> 1. 清理旧版菜单快捷键（恢复原生 ⌘C/⌘V，避免与 Hammerspoon 冲突）"
  cleanup_legacy_menu_shortcuts

  echo "==> 2. 安装/检查 Hammerspoon"
  if [[ ! -d /Applications/Hammerspoon.app ]]; then
    if command -v brew >/dev/null 2>&1; then
      brew install --cask hammerspoon
    else
      echo "    未找到 Homebrew，请手动安装 Hammerspoon（https://www.hammerspoon.org）后重跑" >&2
      exit 1
    fi
  else
    echo "    已安装 /Applications/Hammerspoon.app"
  fi

  echo "==> 3. 写入 Hammerspoon 快捷键模块 ($HS_MOD)"
  mkdir -p "$HS_DIR"
  cp -f "$LUA_SRC" "$HS_MOD"
  touch "$HS_INIT"
  if ! grep -qF 'require("workstation_linux_shortcuts")' "$HS_INIT"; then
    printf '\n%s\nrequire("workstation_linux_shortcuts")\n' "$HS_MARKER" >> "$HS_INIT"
    echo "    已在 $HS_INIT 追加 require(\"workstation_linux_shortcuts\")"
  else
    echo "    $HS_INIT 已包含引用"
  fi

  # 加入登录项（可选，失败仅提示）
  if ! osascript -e 'tell application "System Events" to get the name of every login item' 2>/dev/null | grep -q Hammerspoon; then
    osascript -e 'tell application "System Events" to make login item at end with properties {path:"/Applications/Hammerspoon.app", hidden:true}' >/dev/null 2>&1 \
      && echo "    已将 Hammerspoon 加入登录项" \
      || echo "    ⚠️ 请在 Hammerspoon 偏好设置里手动勾选 Launch Hammerspoon at login"
  fi

  echo "==> 4. 配置 VS Code / Cursor keybindings.json"
  for kb in "${EDITOR_KEYBINDINGS[@]}"; do
    [[ -d "$(dirname "$(dirname "$kb")")" ]] && python3 -c "$KB_PY" "$kb" apply
  done

  echo "==> 5. 重启 Hammerspoon 以确保加载最新脚本"
  # Hammerspoon 默认不带 hammerspoon://reload，直接重启进程最可靠
  if pgrep -x Hammerspoon >/dev/null 2>&1; then
    killall Hammerspoon 2>/dev/null || true
    sleep 1
  fi
  open -a Hammerspoon 2>/dev/null || true
  sleep 1
  if pgrep -x Hammerspoon >/dev/null 2>&1; then
    echo "    Hammerspoon 已运行（屏幕应短暂弹出 Workstation Kit active 提示）"
  else
    echo "    ⚠️ Hammerspoon 未能自动启动，请手动打开 Applications/Hammerspoon"
  fi

  cat <<'EOF'

完成！首次使用必须做 1 次权限授权（约 15 秒）：
  1. 系统设置 → 隐私与安全性 → 辅助功能：勾选开启【Hammerspoon】
  2. 点击顶部菜单栏 Hammerspoon 锤子图标 → 【Reload Config】
  3. 确认 Terminal 顶部菜单「终端 → 安全键盘输入」未勾选（勾选会拦截所有快捷键）
  4. 若之前跑过旧版脚本，请 ⌘Q 重开 Terminal 和浏览器以清除旧菜单缓存

生效后：
  - 普通 App（浏览器/备忘录/微信等）：Ctrl+C / Ctrl+V / Ctrl+X 直接复制/粘贴/剪切（⌘C/⌘V 仍保留）
  - Terminal / iTerm2：Ctrl+Shift+C / Ctrl+Shift+V 复制/粘贴，Ctrl+C 仍是中断
  - VS Code：编辑器 Ctrl+C/V，内置终端 Ctrl+Shift+C/V、Ctrl+C 中断
  - 窗口总览（等同 Mac F3 调度中心）：单按 Linux 触发活动概览的那颗键（Super_L → Mac ⌘，code=55，≤0.35s 松开）触发 Mission Control（⌘+Tab/⌘+Space/⌘+点击不受影响）
EOF
}

undo() {
  echo "==> 1. 移除 Hammerspoon 模块与引用"
  rm -f "$HS_MOD"
  if [[ -f "$HS_INIT" ]]; then
    python3 - "$HS_INIT" "$HS_MARKER" <<'PY'
import sys
p, marker = sys.argv[1], sys.argv[2]
lines = open(p, encoding="utf-8").read().splitlines()
out = [l for l in lines if l.strip() != marker and 'require("workstation_linux_shortcuts")' not in l]
open(p, "w", encoding="utf-8").write("\n".join(out).strip() + ("\n" if out else ""))
PY
    open -g "hammerspoon://reload" 2>/dev/null || true
  fi

  echo "==> 2. 清理菜单快捷键与 VS Code 绑定"
  cleanup_legacy_menu_shortcuts
  for kb in "${EDITOR_KEYBINDINGS[@]}"; do
    [[ -f "$kb" ]] && python3 -c "$KB_PY" "$kb" undo
  done
  echo "已撤销。请重开 Terminal / VS Code。"
}

case "${1:-}" in
  --undo) undo ;;
  "")     apply ;;
  *)      echo "用法: $0 [--undo]" >&2; exit 1 ;;
esac
