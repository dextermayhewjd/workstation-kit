#!/usr/bin/env bash
set -euo pipefail
# Linux 工作站一键配置（Ubuntu 24.04 GNOME Wayland）。可重复执行。
# 用法：./bootstrap/linux.sh [--wifi <SSID>] [--with-solaar]
#   - Deskflow（Flatpak）+ systemd 自启 + 看门狗（需 sudo 安装 flatpak/放行防火墙）
#   - 剪贴板桥 clip-bridge（systemd --user，无需 sudo）
#   - 关闭 Deskflow 自带剪贴板（避免旧缓存覆盖）
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

"$ROOT/tools/kvm-deskflow-solaar/scripts/setup-linux.sh" --autostart "$@"
"$ROOT/tools/wayland-clip-bridge/scripts/install-linux.sh"

echo
echo "==> 状态检查"
for u in deskflow deskflow-watchdog clip-bridge; do
  printf '  %-18s %s\n' "$u" "$(systemctl --user is-active "$u" 2>/dev/null || true)"
done
curl -s http://127.0.0.1:24801/health && echo

cat <<'EOF'

只需手动一次（Deskflow 界面）：
  1. 选 Server；Configure 里把 Mac 拖到 fred 【相邻】格子
  2. 设置里取消勾选 Clipboard sharing（若上面脚本提示 Deskflow 运行中未能自动关闭）
  3. 勾选 Use relative mouse moves，保持 TLS 开启 → Start
EOF
