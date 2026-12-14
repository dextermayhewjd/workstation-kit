#!/usr/bin/env bash
set -euo pipefail

# 让 Mac 的复制粘贴与 Linux（GNOME Terminal + VS Code 默认）一致，HHKB 经 Deskflow 一套手法通用：
#
#   场景                     复制        粘贴        中断
#   普通 App                 ⌃C          ⌃V          -
#   Terminal / iTerm2        ⌃⇧C         ⌃⇧V         ⌃C
#   VS Code / Cursor 编辑器  ⌃C          ⌃V          -
#   VS Code / Cursor 终端    ⌃⇧C         ⌃⇧V         ⌃C
#
# 原理：
#   - 普通 App / 终端：macOS「App 快捷键」(NSUserKeyEquivalents) 改菜单项快捷键，
#     对 Deskflow 注入的按键同样生效（Karabiner 收不到 Deskflow 的软件注入事件）。
#   - VS Code/Cursor：菜单快捷键会抢在内置终端前面，若用全局 ⌃C 会让终端里 ⌃C 无法中断。
#     所以把它们的菜单还原为 ⌘C/⌘V，改用 keybindings.json 按焦点区分编辑器与终端。
#
# 用法：./mac-linux-style-shortcuts.sh          应用（可重复执行）
#       ./mac-linux-style-shortcuts.sh --undo   撤销
# 生效：⌘Q 完全退出并重开相关 App。

# 菜单标题必须与系统语言一致；中英文都写，不存在的标题会被忽略。
COPY_TITLES=("Copy" "拷贝" "复制")
PASTE_TITLES=("Paste" "粘贴")
CUT_TITLES=("Cut" "剪切")

TERMINAL_DOMAINS=("com.apple.Terminal" "com.googlecode.iterm2")
# VS Code 系：菜单还原为 ⌘，由 keybindings.json 接管
EDITOR_DOMAINS=("com.microsoft.VSCode" "com.todesktop.230313mzl4w4u92")   # VS Code, Cursor
EDITOR_KEYBINDINGS=(
  "$HOME/Library/Application Support/Code/User/keybindings.json"
  "$HOME/Library/Application Support/Cursor/User/keybindings.json"
)

# ^ = Control, $ = Shift, @ = Command
set_titles() {  # domain key titles...
  local domain="$1" key="$2"; shift 2
  for t in "$@"; do defaults write "$domain" NSUserKeyEquivalents -dict-add "$t" "$key"; done
}

# 与 Linux VS Code 默认一致的绑定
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
    txt = re.sub(r"^\s*//.*$", "", raw, flags=re.M)        # 去掉整行注释
    txt = re.sub(r",(\s*[\]}])", r"\1", txt)                # 去掉尾随逗号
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

apply() {
  echo "==> 普通 App：⌃C / ⌃V / ⌃X"
  set_titles -g '^c' "${COPY_TITLES[@]}"
  set_titles -g '^v' "${PASTE_TITLES[@]}"
  set_titles -g '^x' "${CUT_TITLES[@]}"

  echo "==> 终端（Terminal / iTerm2）：⌃⇧C / ⌃⇧V，⌃C 保持中断"
  for d in "${TERMINAL_DOMAINS[@]}"; do
    set_titles "$d" '^$c' "${COPY_TITLES[@]}"
    set_titles "$d" '^$v' "${PASTE_TITLES[@]}"
  done

  echo "==> VS Code / Cursor：菜单还原 ⌘，keybindings.json 按焦点区分编辑器/终端"
  for d in "${EDITOR_DOMAINS[@]}"; do
    set_titles "$d" '@c' "${COPY_TITLES[@]}"
    set_titles "$d" '@v' "${PASTE_TITLES[@]}"
    set_titles "$d" '@x' "${CUT_TITLES[@]}"
  done
  for kb in "${EDITOR_KEYBINDINGS[@]}"; do
    [[ -d "$(dirname "$(dirname "$kb")")" ]] && python3 -c "$KB_PY" "$kb" apply
  done

  # 其他终端不走 macOS 菜单，需在各自配置里设置
  for app in Ghostty WezTerm kitty Alacritty Warp; do
    [[ -d "/Applications/$app.app" ]] && echo "    ⚠️ 检测到 $app：它不受本脚本影响，请在其配置中把 copy/paste 设为 ctrl+shift+c / ctrl+shift+v"
  done

  echo
  echo "完成。请 ⌘Q 完全退出并重开 Terminal、VS Code 等 App 后生效。"
}

delete_key() {
  /usr/libexec/PlistBuddy -c "Delete :NSUserKeyEquivalents:$2" "$1" 2>/dev/null || true
}

undo() {
  local global="$HOME/Library/Preferences/.GlobalPreferences.plist"
  for t in "${COPY_TITLES[@]}" "${PASTE_TITLES[@]}" "${CUT_TITLES[@]}"; do
    delete_key "$global" "$t"
    for d in "${TERMINAL_DOMAINS[@]}" "${EDITOR_DOMAINS[@]}"; do
      delete_key "$HOME/Library/Preferences/$d.plist" "$t"
    done
  done
  for kb in "${EDITOR_KEYBINDINGS[@]}"; do
    [[ -f "$kb" ]] && python3 -c "$KB_PY" "$kb" undo
  done
  killall cfprefsd 2>/dev/null || true
  echo "已撤销，请重开 App。"
}

case "${1:-}" in
  --undo) undo ;;
  "")     apply ;;
  *)      echo "用法: $0 [--undo]" >&2; exit 1 ;;
esac
