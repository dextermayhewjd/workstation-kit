#!/usr/bin/env bash
set -euo pipefail
# Deskflow 配置守卫（Linux Server 端，可重复执行）：
#   1. 所有屏幕的 Modifier keys 恢复默认（Ctrl=ctrl, Super=super ...）
#      —— 红线：跨端快捷键统一交给 Mac 端 Hammerspoon，Linux 端绝不互换 Ctrl/Super
#      （旧版笔记曾推荐互换，残留会导致 Mac 上 ⌃⇧K / 终端 ⌃C 等全部错位）
#   2. 按会话类型设置剪贴板：X11 → enableClipboard=true；Wayland → false（交给 clip-bridge）
#
# 用法：deskflow-config-guard.sh [--clipboard on|off|keep] [--check]
#   --check   只检查不修改；有问题时退出码为 1
# Deskflow 运行中改文件会被 GUI 覆盖，所以需要修改时会先停掉 Deskflow，改完再由 systemd 拉起。

CLIPBOARD="keep"
CHECK_ONLY=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --clipboard) CLIPBOARD="${2:-}"; shift 2 ;;
    --check) CHECK_ONLY=1; shift ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done
case "$CLIPBOARD" in on|off|keep) ;; *) echo "--clipboard 只能是 on|off|keep" >&2; exit 2 ;; esac

CONF=""
for c in "$HOME/.var/app/org.deskflow.deskflow/config/Deskflow/Deskflow.conf" \
         "$HOME/.config/Deskflow/Deskflow.conf"; do
  [[ -f "$c" ]] && { CONF="$c"; break; }
done
if [[ -z "$CONF" ]]; then
  echo "    尚无 Deskflow.conf（Deskflow 未首次运行），跳过；首次配置后重跑本脚本即可"
  exit 0
fi

# 输出需要修复的项（每行一条），不修改文件
PY_SCAN='
import re, sys
conf, clip = sys.argv[1], sys.argv[2]
want_mod = {"Ctrl":"ctrl","Super":"super","Alt":"alt","Meta":"meta","Shift":"shift","AltGr":"altgr"}
section = ""
for line in open(conf, encoding="utf-8"):
    line = line.rstrip("\n")
    m = re.match(r"^\[(.*)\]$", line)
    if m: section = m.group(1); continue
    m = re.match(r"^modifier(Ctrl|Super|Alt|Meta|Shift|AltGr)=(.*)$", line)
    if m and section.startswith("computer_") and m.group(2).lower() != want_mod[m.group(1)]:
        print(f"{section}: modifier{m.group(1)}={m.group(2)} (应为 {want_mod[m.group(1)]})")
    if section == "server" and clip != "keep":
        want = "true" if clip == "on" else "false"
        m = re.match(r"^enableClipboard=(.*)$", line)
        if m and m.group(1) != want:
            print(f"server: enableClipboard={m.group(1)} (应为 {want})")
'

PY_FIX='
import re, sys
conf, clip = sys.argv[1], sys.argv[2]
want_mod = {"Ctrl":"ctrl","Super":"super","Alt":"alt","Meta":"meta","Shift":"shift","AltGr":"altgr"}
out, section = [], ""
for line in open(conf, encoding="utf-8").read().split("\n"):
    m = re.match(r"^\[(.*)\]$", line)
    if m: section = m.group(1)
    m = re.match(r"^modifier(Ctrl|Super|Alt|Meta|Shift|AltGr)=", line)
    if m and section.startswith("computer_"):
        line = f"modifier{m.group(1)}={want_mod[m.group(1)]}"
    if section == "server" and clip != "keep" and line.startswith("enableClipboard="):
        line = "enableClipboard=" + ("true" if clip == "on" else "false")
    out.append(line)
open(conf, "w", encoding="utf-8").write("\n".join(out))
'

ISSUES="$(python3 -c "$PY_SCAN" "$CONF" "$CLIPBOARD")"
if [[ -z "$ISSUES" ]]; then
  echo "    OK: $CONF（修饰键全默认，剪贴板=${CLIPBOARD}）"
  exit 0
fi

echo "    发现需修正的 Deskflow 配置："
sed 's/^/      - /' <<<"$ISSUES"
if [[ "$CHECK_ONLY" -eq 1 ]]; then
  exit 1
fi

# 停掉 Deskflow（GUI 退出时会把内存里的旧配置写回文件）
WAS_SYSTEMD=0
if systemctl --user is-active -q deskflow.service 2>/dev/null; then
  WAS_SYSTEMD=1
  systemctl --user stop deskflow.service
fi
flatpak kill org.deskflow.deskflow 2>/dev/null || true
pkill -x deskflow 2>/dev/null || true
for _ in 1 2 3 4 5; do pgrep -x deskflow >/dev/null || break; sleep 1; done

cp -p "$CONF" "$CONF.bak.$(date +%Y%m%d-%H%M%S).$$"
python3 -c "$PY_FIX" "$CONF" "$CLIPBOARD"
echo "    已修正（原文件已备份为 $CONF.bak.*）"

if [[ "$WAS_SYSTEMD" -eq 1 ]]; then
  systemctl --user start deskflow.service
  echo "    已重新启动 deskflow.service"
elif systemctl --user cat deskflow.service >/dev/null 2>&1; then
  systemctl --user start deskflow.service
  echo "    已通过 systemd 启动 deskflow.service"
else
  echo "    Deskflow 已停止；请由 setup-linux.sh --autostart 或手动重新启动"
fi
