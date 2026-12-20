#!/usr/bin/env bash
# agy-mode 安装器（幂等，Linux / macOS 通用）
#   ./tools/agy-mode/install.sh            安装：链接命令、生成本地 config、挂 shell hook
#   ./tools/agy-mode/install.sh --uninstall 卸载：移除命令链接与 hook（保留 ~/.config/agy-mode 里的 Key/config）
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
CONF_DIR="${AGY_MODE_HOME:-$HOME/.config/agy-mode}"
BIN_DIR="${AGY_MODE_BIN_DIR:-$HOME/.local/bin}"
BEGIN="# >>> agy-mode >>>"
END="# <<< agy-mode <<<"

rc_files() {
  local f
  for f in "$HOME/.bashrc" "$HOME/.zshrc"; do
    if [ -f "$f" ]; then echo "$f"
    elif [ "$f" = "$HOME/.zshrc" ] && [ "$(basename "${SHELL:-}")" = zsh ]; then echo "$f"
    fi
  done
}

strip_block() {  # 删掉旧的 hook 块（保持 rc 文件 inode/权限不变）
  local f="$1" tmp
  [ -f "$f" ] || return 0
  grep -qF "$BEGIN" "$f" || return 0
  tmp=$(mktemp)
  awk -v b="$BEGIN" -v e="$END" '$0==b{skip=1;next} $0==e{skip=0;next} !skip' "$f" >"$tmp"
  cat "$tmp" >"$f"; rm -f "$tmp"
}

if [ "${1:-}" = "--uninstall" ]; then
  [ -L "$BIN_DIR/agy-mode" ] && rm -f "$BIN_DIR/agy-mode"
  for f in $(rc_files); do strip_block "$f"; echo "removed hook: $f"; done
  echo "已卸载。Key 与本地 config 仍在 $CONF_DIR（如需彻底清除：agy-mode forget-key 后删除该目录）"
  echo "提醒：若当前处于 api 模式，先运行 agy-mode sub 再卸载，否则 agy 会因缺少 GEMINI_API_KEY 无法启动"
  exit 0
fi

command -v python3 >/dev/null 2>&1 || { echo "需要 python3" >&2; exit 1; }

chmod +x "$HERE/bin/agy-mode"
mkdir -p "$BIN_DIR"
ln -sfn "$HERE/bin/agy-mode" "$BIN_DIR/agy-mode"
echo "linked: $BIN_DIR/agy-mode -> $HERE/bin/agy-mode"

( umask 077; mkdir -p "$CONF_DIR/backups" )
chmod 700 "$CONF_DIR"
if [ ! -f "$CONF_DIR/config" ]; then
  cp "$HERE/agy-mode.conf.example" "$CONF_DIR/config"
  chmod 600 "$CONF_DIR/config"
  echo "created: $CONF_DIR/config（按需编辑 GCP_PROJECT_ID 等）"
else
  echo "kept:    $CONF_DIR/config（已存在，不覆盖）"
fi

for f in $(rc_files); do
  strip_block "$f"
  {
    echo "$BEGIN"
    echo "[ -f \"$HERE/shell/agy-mode.sh\" ] && . \"$HERE/shell/agy-mode.sh\""
    echo "$END"
  } >>"$f"
  echo "hooked:  $f"
done

case ":$PATH:" in *":$BIN_DIR:"*) ;; *) echo "WARN: $BIN_DIR 不在 PATH 中，请加入后重开终端" ;; esac
cat <<EOF

下一步：
  1. 重开终端（或 source ~/.bashrc）
  2. agy-mode set-key --verify     # 粘贴 AI Studio 生成的 Key，只存本机
  3. agy-mode doctor
  切换：agy-mode api   切回：agy-mode sub   查看：agy-mode status
EOF
