#!/usr/bin/env bash
set -euo pipefail

# macOS 端 clip-bridge 客户端开机自启（LaunchAgent）
# 用法：./install-mac.sh            安装并立即启动
#       ./install-mac.sh --uninstall 卸载
# 前提：仓库内 mac-config.json（或 ~/.config/clip-bridge/mac.json）已有 server 与 token。

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOL_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
LABEL="com.workstationkit.clip-bridge"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/clip-bridge-mac.log"

if [[ "${1:-}" == "--uninstall" ]]; then
  launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
  rm -f "$PLIST"
  echo "已卸载 $LABEL"
  exit 0
fi

PY="$(command -v python3 || true)"
if [[ -z "$PY" ]]; then
  echo "未找到 python3，请先安装 Xcode Command Line Tools：xcode-select --install" >&2
  exit 1
fi

# 先停掉手动在终端里跑的客户端，避免两个实例同时推送
pkill -f "clip_bridge_mac.py" 2>/dev/null || true

mkdir -p "$HOME/Library/LaunchAgents" "$(dirname "$LOG")"
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>$PY</string>
    <string>$TOOL_DIR/clip_bridge_mac.py</string>
  </array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ThrottleInterval</key><integer>5</integer>
  <key>StandardOutPath</key><string>$LOG</string>
  <key>StandardErrorPath</key><string>$LOG</string>
</dict>
</plist>
EOF

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"
sleep 2
launchctl print "gui/$(id -u)/$LABEL" | grep -E "state =|pid =" || true
echo
echo "已安装并启动。日志：tail -f $LOG"
