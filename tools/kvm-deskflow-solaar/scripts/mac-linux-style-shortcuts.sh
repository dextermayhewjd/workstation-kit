#!/usr/bin/env bash
set -euo pipefail

# 在 Mac 上实现 Linux 风格复制粘贴（适配 HHKB 经 Deskflow 控制 Mac）：
#   所有 App：        Ctrl+C / Ctrl+V / Ctrl+X  -> 拷贝 / 粘贴 / 剪切
#   Terminal/iTerm2： Ctrl+Shift+C / Ctrl+Shift+V -> 拷贝 / 粘贴（Ctrl+C 仍是中断）
# 原理：macOS「App 快捷键」(NSUserKeyEquivalents) 改菜单项快捷键，对 Deskflow 注入的按键同样生效
#       （Karabiner 收不到 Deskflow 的软件注入事件，所以不用它）。
# 用法：./mac-linux-style-shortcuts.sh          应用
#       ./mac-linux-style-shortcuts.sh --undo   撤销
# 生效：完全退出并重新打开各 App（Terminal 需 ⌘Q 后重开）。

# 菜单标题必须与系统语言完全一致；中英文都写，不存在的标题会被忽略。
COPY_TITLES=("Copy" "拷贝" "复制")
PASTE_TITLES=("Paste" "粘贴")
CUT_TITLES=("Cut" "剪切")

TERMINAL_DOMAINS=("com.apple.Terminal" "com.googlecode.iterm2")

# ^ = Control, $ = Shift, @ = Command, ~ = Option
apply() {
  for t in "${COPY_TITLES[@]}";  do defaults write -g NSUserKeyEquivalents -dict-add "$t" '^c'; done
  for t in "${PASTE_TITLES[@]}"; do defaults write -g NSUserKeyEquivalents -dict-add "$t" '^v'; done
  for t in "${CUT_TITLES[@]}";   do defaults write -g NSUserKeyEquivalents -dict-add "$t" '^x'; done

  for d in "${TERMINAL_DOMAINS[@]}"; do
    for t in "${COPY_TITLES[@]}";  do defaults write "$d" NSUserKeyEquivalents -dict-add "$t" '^$c'; done
    for t in "${PASTE_TITLES[@]}"; do defaults write "$d" NSUserKeyEquivalents -dict-add "$t" '^$v'; done
  done

  echo "已应用。当前全局设置："
  defaults read -g NSUserKeyEquivalents || true
  echo
  echo "请完全退出（⌘Q）并重新打开 App 后生效。"
}

delete_key() {
  local plist="$1" key="$2"
  /usr/libexec/PlistBuddy -c "Delete :NSUserKeyEquivalents:$key" "$plist" 2>/dev/null || true
}

undo() {
  local global="$HOME/Library/Preferences/.GlobalPreferences.plist"
  for t in "${COPY_TITLES[@]}" "${PASTE_TITLES[@]}" "${CUT_TITLES[@]}"; do delete_key "$global" "$t"; done
  for d in "${TERMINAL_DOMAINS[@]}"; do
    for t in "${COPY_TITLES[@]}" "${PASTE_TITLES[@]}"; do delete_key "$HOME/Library/Preferences/$d.plist" "$t"; done
  done
  killall cfprefsd 2>/dev/null || true
  echo "已撤销，请重新打开 App。"
}

case "${1:-}" in
  --undo) undo ;;
  "")     apply ;;
  *)      echo "用法: $0 [--undo]" >&2; exit 1 ;;
esac
