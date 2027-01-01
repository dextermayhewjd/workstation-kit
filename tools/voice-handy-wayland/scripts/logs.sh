#!/usr/bin/env bash
set -euo pipefail

# 查看 Handy 过滤后的核心日志（剔除 PulseAudio 心跳与更新清单刷屏）及零焦点浮窗日志

LINES="${1:-60}"
LOG_FILE="$HOME/.local/share/com.pais.handy/logs/handy.log"

echo "=== Handy 日志（最近 ${LINES} 条，已过滤 pulseaudio 心跳）==="
if [[ -f "$LOG_FILE" ]]; then
  python3 - "$LOG_FILE" "$LINES" <<'PY'
import re, sys
from collections import deque
from pathlib import Path

log_path, limit = Path(sys.argv[1]), int(sys.argv[2])
skip = re.compile(
    r"pulseaudio::client::reactor|rustls::|reqwest::|ReleaseManifest|parsed release response|update response"
)
buf = deque(maxlen=max(1, limit))
with log_path.open("r", encoding="utf-8", errors="replace") as f:
    for line in f:
        if not skip.search(line):
            buf.append(line.rstrip("\n")[:220])
for line in buf:
    print(line)
PY
else
  echo "(未找到 $LOG_FILE)"
fi

echo ""
echo "=== handy-overlay.service 最近日志 ==="
journalctl --user -u handy-overlay.service -n 20 --no-pager 2>/dev/null || true
