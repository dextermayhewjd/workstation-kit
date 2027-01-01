#!/usr/bin/env bash
set -euo pipefail

# 安全重启 Handy 与零焦点浮窗服务

command -v handy >/dev/null 2>&1 || { echo "未安装 handy" >&2; exit 1; }

if pgrep -x handy >/dev/null 2>&1; then
  pkill -x handy 2>/dev/null || true
  for _ in $(seq 1 25); do
    pgrep -x handy >/dev/null 2>&1 || break
    sleep 0.2
  done
fi

systemd-run --user --collect --description="Handy Speech to Text" /usr/bin/handy --start-hidden >/dev/null 2>&1 || \
  setsid -f /usr/bin/handy --start-hidden </dev/null >/dev/null 2>&1

if systemctl --user list-unit-files handy-overlay.service >/dev/null 2>&1; then
  systemctl --user restart handy-overlay.service
fi

sleep 2
if pgrep -x handy >/dev/null 2>&1; then
  echo "OK: handy 已重启 (pid=$(pgrep -x handy | head -n1))"
else
  echo "FAIL: handy 未能启动，请运行 wk run voice.logs 查看日志" >&2
  exit 1
fi

if command -v busctl >/dev/null 2>&1; then
  busctl --user call com.pais.handy.SingleInstance /com/pais/handy/SingleInstance org.freedesktop.DBus.Peer Ping >/dev/null 2>&1 \
    && echo "OK: DBus SingleInstance 响应正常" \
    || echo "WARN: DBus SingleInstance 暂未就绪"
fi
