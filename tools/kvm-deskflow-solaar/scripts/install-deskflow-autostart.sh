#!/usr/bin/env bash
set -euo pipefail
# 把 Deskflow 交给 systemd --user 管理（无需 sudo）：
#   deskflow.service          登录启动，进程退出自动重启
#   deskflow-watchdog.service core 掉线 / 24800 不监听时自动重启 Deskflow
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KIT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
UNIT_DIR="$HOME/.config/systemd/user"

mkdir -p "$UNIT_DIR"
chmod +x "$KIT_DIR/scripts/deskflow-watchdog.sh"
cp "$KIT_DIR/systemd/deskflow.service" "$UNIT_DIR/"
sed "s|__WATCHDOG__|$KIT_DIR/scripts/deskflow-watchdog.sh|" "$KIT_DIR/systemd/deskflow-watchdog.service" \
  > "$UNIT_DIR/deskflow-watchdog.service"

# 旧的桌面自启改为 systemd 管理，避免启动两份
rm -f "$HOME/.config/autostart/deskflow.desktop"

systemctl --user daemon-reload
# 停掉不受 systemd 管理的旧实例
if ! systemctl --user is-active -q deskflow.service; then
  pkill -x deskflow 2>/dev/null || true
  pkill -f "deskflow-core" 2>/dev/null || true
  sleep 2
fi
systemctl --user enable --now deskflow.service deskflow-watchdog.service
sleep 6
systemctl --user --no-pager --lines=0 status deskflow.service deskflow-watchdog.service | grep -E "●|Active:"
ss -ltn "sport = :24800" | tail -n +2 | grep -q . && echo "OK: 24800 listening" || echo "WARN: 24800 not listening yet"
