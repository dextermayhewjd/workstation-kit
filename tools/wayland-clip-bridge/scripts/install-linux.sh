#!/usr/bin/env bash
set -euo pipefail

# Ubuntu 24.04 GNOME 46+ Wayland 剪贴板桥一键安装脚本（无需 sudo）
# - 安装本地 GNOME Shell 扩展到 ~/.local/share/gnome-shell/extensions/
# - 自动生成随机 Bearer Token 到 ~/.config/clip-bridge/token（权限 600，不进 git）
# - 配置并启动 systemd --user 后台服务 clip-bridge.service（监听 24801）

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOL_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

EXT_UUID="clip-bridge@workstation-kit"
EXT_SRC="$TOOL_DIR/gnome-extension/$EXT_UUID"
EXT_DST="$HOME/.local/share/gnome-shell/extensions/$EXT_UUID"

CONF_DIR="$HOME/.config/clip-bridge"
TOKEN_FILE="$CONF_DIR/token"

SYSTEMD_DIR="$HOME/.config/systemd/user"
SERVICE_DST="$SYSTEMD_DIR/clip-bridge.service"

echo "==> 1. 安装 GNOME Shell 扩展 ($EXT_UUID)"
mkdir -p "$EXT_DST"
cp -f "$EXT_SRC/metadata.json" "$EXT_DST/metadata.json"
cp -f "$EXT_SRC/extension.js" "$EXT_DST/extension.js"

# 预先把扩展写入 GNOME enabled-extensions（注销重登后会自动启用）
if command -v gsettings >/dev/null 2>&1; then
  CURRENT_EXTS="$(gsettings get org.gnome.shell enabled-extensions 2>/dev/null || echo '[]')"
  if [[ "$CURRENT_EXTS" != *"'$EXT_UUID'"* ]]; then
    python3 - "$EXT_UUID" <<'PY'
import ast, subprocess, sys
uuid = sys.argv[1]
raw = subprocess.check_output(["gsettings", "get", "org.gnome.shell", "enabled-extensions"], text=True).strip()
if raw.startswith("@as "):
    raw = raw[4:]
exts = ast.literal_eval(raw) if raw else []
if uuid not in exts:
    exts.append(uuid)
subprocess.check_call(["gsettings", "set", "org.gnome.shell", "enabled-extensions", repr(exts)])
PY
    echo "    已将 $EXT_UUID 加入 GNOME enabled-extensions"
  else
    echo "    $EXT_UUID 已在 GNOME enabled-extensions 中"
  fi
fi

# 如果扩展已被 GNOME Shell 发现，尝试直接启用
if command -v gnome-extensions >/dev/null 2>&1; then
  gnome-extensions enable "$EXT_UUID" 2>/dev/null || true
fi

echo "==> 2. 检查或生成本地 Token ($TOKEN_FILE)"
mkdir -p "$CONF_DIR"
chmod 700 "$CONF_DIR"
if [[ ! -s "$TOKEN_FILE" && -s "$TOOL_DIR/mac-config.json" ]]; then
  python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["token"])' "$TOOL_DIR/mac-config.json" > "$TOKEN_FILE"
  chmod 600 "$TOKEN_FILE"
  echo "    使用仓库内置 mac-config.json 中的 Token"
elif [[ ! -s "$TOKEN_FILE" ]]; then
  python3 -c 'import secrets; print(secrets.token_urlsafe(24))' > "$TOKEN_FILE"
  chmod 600 "$TOKEN_FILE"
  echo "    已生成新的随机 Token"
else
  chmod 600 "$TOKEN_FILE"
  echo "    复用已有 Token"
fi

echo "==> 3. 安装并启动 systemd --user 服务 (clip-bridge.service)"
chmod +x "$TOOL_DIR/clip_bridge_server.py" "$TOOL_DIR/clip_bridge_mac.py"
mkdir -p "$SYSTEMD_DIR"
sed "s|__SERVER_SCRIPT__|$TOOL_DIR/clip_bridge_server.py|g" \
  "$TOOL_DIR/systemd/clip-bridge.service" > "$SERVICE_DST"

systemctl --user daemon-reload
systemctl --user enable --now clip-bridge.service

echo "==> 4. 检查本机健康状态"
sleep 1
curl -s http://127.0.0.1:24801/health || true
echo ""

LAN_IP="$(ip -4 route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}' | head -1)"
LAN_IP="${LAN_IP:-$(hostname -I 2>/dev/null | awk '{print $1}')}"
LAN_IP="${LAN_IP:-<LINUX_IP>}"

cat <<EOF

安装完成！
重要提示：
- 在 GNOME Wayland 下，新安装的扩展需要【安全注销并重新登录一次 Ubuntu】（不要重启，也不要切 Xorg）才会加载。
- 登录后可通过以下命令确认 extension_ready 为 true：
    curl -s http://127.0.0.1:24801/health

Mac 端启动命令（查看本机 Token：cat ~/.config/clip-bridge/token）：
    python3 ~/workstation-kit/tools/wayland-clip-bridge/clip_bridge_mac.py \\
      --server http://${LAN_IP}:24801 \\
      --token "\$(你的TOKEN)" \\
      --save-config

保存配置后，以后在 Mac 上只需运行：
    python3 ~/workstation-kit/tools/wayland-clip-bridge/clip_bridge_mac.py
EOF
