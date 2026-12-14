#!/usr/bin/env bash
# Deskflow 守护：GNOME Wayland 下 portal 输入捕获会话可能被关闭，导致 core 退出
# （日志：portal input capture session was closed, exiting）。
# 连续 MAX_FAILS 次检查不健康则重启 deskflow.service；两次重启至少间隔 MIN_GAP 秒。
set -uo pipefail
INTERVAL="${INTERVAL:-15}"
MAX_FAILS="${MAX_FAILS:-3}"
MIN_GAP="${MIN_GAP:-60}"
PORT="${PORT:-24800}"

check() {
  systemctl --user is-active -q deskflow.service || { echo "gui-not-running"; return 1; }
  pgrep -x deskflow-core >/dev/null               || { echo "core-not-running"; return 1; }
  ss -ltnH "sport = :$PORT" | grep -q .          || { echo "port-$PORT-not-listening"; return 1; }
}

fails=0; last_restart=0
echo "watchdog started (interval=${INTERVAL}s, max_fails=$MAX_FAILS, port=$PORT)"
while true; do
  if reason="$(check)"; then
    (( fails > 0 )) && echo "healthy again"
    fails=0
  else
    fails=$((fails + 1))
    echo "unhealthy: $reason ($fails/$MAX_FAILS)"
    now="$(date +%s)"
    if (( fails >= MAX_FAILS && now - last_restart >= MIN_GAP )); then
      echo "restarting deskflow.service (reason: $reason)"
      systemctl --user restart deskflow.service
      last_restart="$now"; fails=0
    fi
  fi
  sleep "$INTERVAL"
done
