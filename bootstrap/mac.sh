#!/usr/bin/env bash
set -euo pipefail
# Mac 一键配置（Deskflow 客户端侧）。可重复执行。
# 用法：./bootstrap/mac.sh
#   - 安装 Deskflow（brew）并加入登录项
#   - Linux 风格复制粘贴快捷键（⌃C/⌃V，终端 ⌃⇧C/⌃⇧V）
#   - 剪贴板桥客户端 LaunchAgent（登录自启、崩溃自动拉起）
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

echo "==> 1. Deskflow"
if [[ ! -d /Applications/Deskflow.app ]]; then
  if command -v brew >/dev/null; then
    brew tap deskflow/tap && brew install deskflow
  else
    echo "    未安装 Homebrew，请先安装 Deskflow 后重跑" >&2; exit 1
  fi
fi
xattr -c /Applications/Deskflow.app 2>/dev/null || true
if ! osascript -e 'tell application "System Events" to get the name of every login item' 2>/dev/null | grep -q Deskflow; then
  osascript -e 'tell application "System Events" to make login item at end with properties {path:"/Applications/Deskflow.app", hidden:true}' >/dev/null \
    && echo "    已加入登录项" || echo "    ⚠️ 加入登录项失败（需在 系统设置→隐私与安全性→自动化 允许终端控制 System Events）"
else
  echo "    已在登录项中"
fi

echo "==> 2. Linux 风格复制粘贴快捷键"
"$ROOT/tools/kvm-deskflow-solaar/scripts/mac-linux-style-shortcuts.sh"

echo "==> 3. 剪贴板桥客户端（LaunchAgent）"
"$ROOT/tools/wayland-clip-bridge/scripts/install-mac.sh"

echo "==> 4. 统一入口 wk（之后只需记住 wk / wk doctor）"
"$ROOT/bin/wk" install || true

cat <<'EOF'

首次需手动一次：
  - 系统设置 → 隐私与安全性 → 辅助功能：同时允许【Deskflow】与【Hammerspoon】
  - 点击顶部菜单栏 Hammerspoon 锤子图标 → Reload Config
  - Deskflow 选 Client，Server 填 Linux IP（如 192.168.130.88），核对 TLS 指纹点 Accept
  - 若之前跑过旧版脚本，⌘Q 重开 Terminal / 浏览器以清除旧菜单缓存
EOF
