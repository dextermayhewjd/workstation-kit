#!/usr/bin/env bash
set -euo pipefail
# Linux 工作站一键配置（Ubuntu 24.04，自动区分 X11 / Wayland）。可重复执行。
#
# 用法：./bootstrap/linux.sh [选项] [--wifi <SSID>] [--with-solaar] [--skip-ufw]
#   --session x11|wayland  手动指定会话类型（默认自动检测）
#   --no-clip-bridge       Wayland 下也不装 clip-bridge（例如 portal InputCapture 已 ≥ v2）
#   --check                只检测环境与配置，不做任何修改
#   其余参数原样传给 tools/kvm-deskflow-solaar/scripts/setup-linux.sh
#
# 按会话自动决策：
#   X11     → Deskflow + systemd 看门狗；Deskflow 原生剪贴板（enableClipboard=true）；不装 clip-bridge
#   Wayland → Deskflow + systemd 看门狗；关闭 Deskflow 剪贴板；装 clip-bridge（GNOME InputCapture v1 无剪贴板）
#   两者都会把 Deskflow 的 Modifier keys 恢复默认（红线：Linux 端绝不互换 Ctrl/Super）
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KVM="$ROOT/tools/kvm-deskflow-solaar/scripts"
CLIP="$ROOT/tools/wayland-clip-bridge/scripts"

SESSION=""
CLIP_BRIDGE=auto
CHECK_ONLY=0
PASS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --session) SESSION="${2:-}"; shift 2 ;;
    --no-clip-bridge) CLIP_BRIDGE=no; shift ;;
    --check) CHECK_ONLY=1; shift ;;
    -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
    --wifi) PASS+=("$1" "${2:-}"); shift 2 ;;
    *) PASS+=("$1"); shift ;;
  esac
done

detect_session() {
  local t="${XDG_SESSION_TYPE:-}"
  if [[ "$t" != x11 && "$t" != wayland ]]; then
    # 从 ssh / cron 等非图形终端运行时，读 systemd --user 环境（GNOME 登录时会导入）
    t="$(systemctl --user show-environment 2>/dev/null | sed -n 's/^XDG_SESSION_TYPE=//p')"
  fi
  if [[ "$t" != x11 && "$t" != wayland ]]; then
    local sid
    for sid in $(loginctl list-sessions --no-legend 2>/dev/null | awk -v u="$USER" '$3==u{print $1}'); do
      t="$(loginctl show-session "$sid" -p Type --value 2>/dev/null)"
      [[ "$t" == x11 || "$t" == wayland ]] && break
    done
  fi
  echo "$t"
}

[[ -z "$SESSION" ]] && SESSION="$(detect_session)"
if [[ "$SESSION" != x11 && "$SESSION" != wayland ]]; then
  echo "无法识别会话类型（得到 '${SESSION}'），请用 --session x11|wayland 指定" >&2
  exit 1
fi

IC_VER="$(busctl --user get-property org.freedesktop.portal.Desktop /org/freedesktop/portal/desktop \
  org.freedesktop.portal.InputCapture version 2>/dev/null | awk '{print $2}')" || true
GNOME_VER="$(gnome-shell --version 2>/dev/null | awk '{print $3}')" || true

if [[ "$CLIP_BRIDGE" == auto ]]; then
  CLIP_BRIDGE=$([[ "$SESSION" == wayland ]] && echo yes || echo no)
fi
CLIPBOARD=$([[ "$CLIP_BRIDGE" == yes ]] && echo off || echo on)

echo "==> 0. 环境检测"
printf '    %-16s %s\n' host "$(hostname)" session "$SESSION" \
  gnome-shell "${GNOME_VER:-?}" InputCapture "v${IC_VER:-?}" \
  clip-bridge "$CLIP_BRIDGE" "Deskflow 剪贴板" "$CLIPBOARD"
if [[ "$SESSION" == wayland && -n "$IC_VER" && "$IC_VER" -ge 2 && "$CLIP_BRIDGE" == yes ]]; then
  echo "    提示：InputCapture 已 ≥ v2，Deskflow 原生剪贴板可能已可用；验证后可加 --no-clip-bridge 退役桥"
fi
if [[ "$SESSION" == x11 && "$(hostname)" == fred ]]; then
  echo "    ⚠️ fred 应保持 Wayland（红线：禁止 WaylandEnable=false），请确认当前会话是否符合预期"
fi

if [[ "$CHECK_ONLY" -eq 1 ]]; then
  echo "==> 检查 Deskflow 配置（--check，不修改）"
  "$KVM/deskflow-config-guard.sh" --clipboard "$CLIPBOARD" --check || true
  echo "==> 服务状态"
  for u in deskflow deskflow-watchdog clip-bridge; do
    printf '    %-18s active=%-9s enabled=%s\n' "$u" \
      "$(systemctl --user is-active "$u" 2>/dev/null || true)" \
      "$(systemctl --user is-enabled "$u" 2>/dev/null || true)"
  done
  exit 0
fi

echo "==> 1. 校正 Deskflow 配置（修饰键默认 + 剪贴板=$CLIPBOARD）"
"$KVM/deskflow-config-guard.sh" --clipboard "$CLIPBOARD"

"$KVM/setup-linux.sh" --autostart ${PASS[@]+"${PASS[@]}"}

if [[ "$CLIP_BRIDGE" == yes ]]; then
  "$CLIP/install-linux.sh" --force  # 会话已由本脚本判定，跳过其 X11 保护
elif systemctl --user is-enabled -q clip-bridge.service 2>/dev/null; then
  echo "==> 停用 clip-bridge（当前会话走 Deskflow 原生剪贴板，两者同时开会互相覆盖）"
  systemctl --user disable --now clip-bridge.service
fi

echo
echo "==> 状态检查"
sleep 2
for u in deskflow deskflow-watchdog clip-bridge; do
  printf '    %-18s active=%-9s enabled=%s\n' "$u" \
    "$(systemctl --user is-active "$u" 2>/dev/null || true)" \
    "$(systemctl --user is-enabled "$u" 2>/dev/null || true)"
done
ss -ltnH "sport = :24800" | grep -q . && echo "    OK: 24800 listening" || echo "    WARN: 24800 not listening yet"
if [[ "$CLIP_BRIDGE" == yes ]]; then
  curl -s -m 3 http://127.0.0.1:24801/health && echo
fi
"$KVM/deskflow-config-guard.sh" --clipboard "$CLIPBOARD" --check || true

echo "==> 统一入口 wk（之后只需记住 wk / wk doctor）"
"$ROOT/bin/wk" install || true

cat <<EOF

只需手动一次（Deskflow 界面，若尚未配置）：
  1. 选 Server；Configure 里把 Mac 拖到本机【相邻】格子
  2. Mac 屏幕 Modifier keys 保持全部默认（本脚本已自动校正）
  3. 勾选 Use relative mouse moves，保持 TLS 开启；Clipboard sharing 应为【$([[ "$CLIPBOARD" == on ]] && echo 勾选 || echo 取消勾选)】
EOF
