#!/usr/bin/env bash
set -euo pipefail

# Ubuntu 24.04 GNOME 46+ Wayland 剪贴板桥一键安装脚本（无需 sudo、无需注销）
# - 通过 Xwayland + GTK3 访问剪贴板（GNOME 自动同步 Wayland<->Xwayland 剪贴板）
# - 自动生成随机 Bearer Token 到 ~/.config/clip-bridge/token（权限 600，不进 git）
# - 配置并启动 systemd --user 后台服务 clip-bridge.service（监听 24801）

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOL_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

CONF_DIR="$HOME/.config/clip-bridge"
TOKEN_FILE="$CONF_DIR/token"

SYSTEMD_DIR="$HOME/.config/systemd/user"
SERVICE_DST="$SYSTEMD_DIR/clip-bridge.service"

if [[ "${XDG_SESSION_TYPE:-}" == "x11" && "${1:-}" != "--force" ]]; then
  echo "当前是 X11 会话：Deskflow 原生剪贴板可用，无需 clip-bridge（装了还会关掉 Deskflow 剪贴板）。" >&2
  echo "确需安装请加 --force；一般请改用 ./bootstrap/linux.sh（自动按会话决策）。" >&2
  exit 1
fi

echo "==> 1. 清理旧版 GNOME 扩展（新方案走 Xwayland，不再需要扩展）"
OLD_EXT="$HOME/.local/share/gnome-shell/extensions/clip-bridge@workstation-kit"
if [[ -d "$OLD_EXT" ]]; then
  gnome-extensions disable clip-bridge@workstation-kit 2>/dev/null || true
  rm -rf "$OLD_EXT"
  python3 - <<'PY'
import ast, subprocess
raw = subprocess.check_output(["gsettings", "get", "org.gnome.shell", "enabled-extensions"], text=True).strip()
raw = raw[4:] if raw.startswith("@as ") else raw
exts = [e for e in (ast.literal_eval(raw) if raw else []) if e != "clip-bridge@workstation-kit"]
subprocess.check_call(["gsettings", "set", "org.gnome.shell", "enabled-extensions", repr(exts)])
PY
  echo "    已移除旧扩展"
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

echo "==> 4. 关闭 Deskflow 自带剪贴板（否则会把旧缓存推回来覆盖剪贴板）"
DF_CONF="$HOME/.var/app/org.deskflow.deskflow/config/Deskflow/Deskflow.conf"
if [[ -f "$DF_CONF" ]] && grep -q '^enableClipboard=true' "$DF_CONF"; then
  if pgrep -x deskflow >/dev/null; then
    echo "    ⚠️ Deskflow 正在运行：请在 Deskflow 设置中取消勾选 Clipboard sharing 后 Restart（运行中改文件会被界面覆盖）"
  else
    sed -i 's/^enableClipboard=true/enableClipboard=false/' "$DF_CONF"
    echo "    已设置 enableClipboard=false"
  fi
else
  echo "    已关闭或尚未配置 Deskflow，跳过"
fi

echo "==> 5. 检查本机健康状态"
sleep 1
curl -s http://127.0.0.1:24801/health || true
echo ""

LAN_IP="$(ip -4 route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}' | head -1)"
LAN_IP="${LAN_IP:-$(hostname -I 2>/dev/null | awk '{print $1}')}"
LAN_IP="${LAN_IP:-<LINUX_IP>}"

cat <<EOF

安装完成！
无需注销，服务已生效。确认：
    curl -s http://127.0.0.1:24801/health

Mac 端启动命令（查看本机 Token：cat ~/.config/clip-bridge/token）：
    python3 ~/workstation-kit/tools/wayland-clip-bridge/clip_bridge_mac.py \\
      --server http://${LAN_IP}:24801 \\
      --token "\$(你的TOKEN)" \\
      --save-config

保存配置后，以后在 Mac 上只需运行：
    python3 ~/workstation-kit/tools/wayland-clip-bridge/clip_bridge_mac.py
EOF
