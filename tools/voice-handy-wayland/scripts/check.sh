#!/usr/bin/env bash
set -euo pipefail

# Handy 本地语音输入（GNOME Wayland + CPU）只读体检（供 wk doctor 调用）
# 若本机未安装 Handy 且未启用 handy-overlay.service，视为未启用该可选工具并直接通过。

HANDY_SETTINGS="$HOME/.local/share/com.pais.handy/settings_store.json"
HANDY_CMD="handy --toggle-transcription"

if ! command -v handy >/dev/null 2>&1 \
   && ! systemctl --user is-enabled -q handy-overlay.service 2>/dev/null \
   && ! systemctl --user is-active -q handy-overlay.service 2>/dev/null; then
  echo "SKIP: 未安装 Handy（可选工具；如需启用请运行 wk run voice.setup）"
  exit 0
fi

fail=0
err() { echo "FAIL: $*" >&2; fail=1; }
note() { echo "NOTE: $*"; }

# 1. Handy 进程与 DBus SingleInstance
if ! pgrep -x handy >/dev/null 2>&1; then
  err "handy 进程未运行（可执行 wk run voice.restart 启动）"
elif command -v busctl >/dev/null 2>&1; then
  if ! busctl --user call com.pais.handy.SingleInstance /com/pais/handy/SingleInstance org.freedesktop.DBus.Peer Ping >/dev/null 2>&1; then
    err "Handy DBus SingleInstance 无响应（可执行 wk run voice.restart）"
  fi
fi

# 2. ydotool.service 与 socket
if ! systemctl --user is-active -q ydotool.service 2>/dev/null; then
  err "ydotool.service 未运行（确认用户在 input 组后执行 systemctl --user enable --now ydotool.service）"
elif [[ ! -S "/run/user/$(id -u)/.ydotool_socket" && ! -S "/tmp/.ydotool_socket" ]]; then
  err "未找到 .ydotool_socket"
fi

# 3. wl-copy
command -v wl-copy >/dev/null 2>&1 || err "缺少 wl-copy（sudo apt install -y wl-clipboard）"

# 4. 零焦点浮窗服务
if ! systemctl --user is-active -q handy-overlay.service 2>/dev/null; then
  err "handy-overlay.service 未运行（执行 wk run voice.setup 安装/启动）"
fi

# 5. Handy settings_store.json 护栏 + GNOME 快捷键一致性
if [[ ! -f "$HANDY_SETTINGS" ]]; then
  err "缺少 $HANDY_SETTINGS（请先启动一次 Handy 完成初始化）"
else
  PY_OUT="$(python3 - "$HANDY_SETTINGS" "$HANDY_CMD" <<'PY' 2>&1
import ast, json, re, shutil, subprocess, sys
from pathlib import Path

settings_path, target_cmd = Path(sys.argv[1]), sys.argv[2]
data = json.loads(settings_path.read_text(encoding="utf-8"))
s = data.get("settings", {})

errs = []
notes = []

if s.get("keyboard_implementation") != "none":
    errs.append(f"keyboard_implementation={s.get('keyboard_implementation')!r}（GNOME Wayland 下须为 'none'，由系统快捷键触发）")

if s.get("overlay_style") != "none":
    errs.append(f"overlay_style={s.get('overlay_style')!r}（GNOME 无 layer-shell，须设为 'none' 避免原生浮窗抢输入框焦点）")

if s.get("typing_tool") != "ydotool":
    errs.append(f"typing_tool={s.get('typing_tool')!r}（Wayland 下须为 'ydotool'）")

handy_bind = (s.get("bindings", {}).get("transcribe", {}).get("current_binding") or "").strip().lower()

def norm(raw: str) -> str:
    if "<" in raw:
        mods = [m.lower() for m in re.findall(r"<([^>]+)>", raw)]
        key = re.sub(r"<[^>]+>", "", raw).strip().lower()
    else:
        parts = [p.strip().lower() for p in raw.split("+") if p.strip()]
        mods, key = parts[:-1], (parts[-1] if parts else "")
    m_map = {"control": "ctrl", "primary": "ctrl", "ctrl": "ctrl", "shift": "shift", "alt": "alt", "super": "super", "meta": "super"}
    norm_mods = sorted({m_map.get(m, m) for m in mods})
    return "+".join(norm_mods + ([key] if key else []))

gnome_bind = None
if shutil.which("gsettings"):
    schema = "org.gnome.settings-daemon.plugins.media-keys"
    key_schema = f"{schema}.custom-keybinding"
    raw = subprocess.check_output(["gsettings", "get", schema, "custom-keybindings"], text=True).strip()
    if raw.startswith("@as "):
        raw = raw[4:]
    for p in ast.literal_eval(raw):
        cmd = subprocess.check_output(["gsettings", "get", f"{key_schema}:{p}", "command"], text=True).strip().strip("'")
        if cmd == target_cmd:
            gnome_bind = subprocess.check_output(["gsettings", "get", f"{key_schema}:{p}", "binding"], text=True).strip().strip("'")
            break
    if not gnome_bind:
        errs.append("未找到指向 'handy --toggle-transcription' 的 GNOME 自定义快捷键")
    else:
        if "<Primary>" in gnome_bind or "<primary>" in gnome_bind:
            errs.append(f"GNOME 快捷键使用了 {gnome_bind}（Mutter 不识别 <Primary>，请改用 <Control>）")
        if handy_bind and norm(gnome_bind) != norm(handy_bind):
            errs.append(f"快捷键错位：GNOME={gnome_bind}，但 Handy 设置为 {handy_bind}（运行 wk run voice.guard-fix 对齐）")

accel = s.get("transcribe_accelerator")
clip = s.get("clipboard_handling")
notes.append(f"binding={gnome_bind or 'n/a'} accel={accel} paste={s.get('paste_method')} clipboard={clip}")

for n in notes:
    print("NOTE:", n)
for e in errs:
    print("ERR:", e)
sys.exit(1 if errs else 0)
PY
  )" || fail=1
  while IFS= read -r line; do
    case "$line" in
      ERR:*) echo "FAIL:${line#ERR:}" >&2 ;;
      NOTE:*) note "${line#NOTE: }" ;;
      *) [[ -n "$line" ]] && echo "$line" ;;
    esac
  done <<<"$PY_OUT"
fi

# 6. 跨机剪贴板共存提示（仅提示，不判失败）
if systemctl --user is-active -q clip-bridge-client.service 2>/dev/null \
   || systemctl --user is-active -q clip-bridge.service 2>/dev/null; then
  if [[ -f "$HANDY_SETTINGS" ]] && grep -q '"clipboard_handling": "copy_to_clipboard"' "$HANDY_SETTINGS"; then
    note "已启用 clip-bridge 且 Handy 为 copy_to_clipboard，语音文本会同步到跨机剪贴板（如需隔离可加 --clipboard dont_modify）"
  fi
fi

[[ "$fail" -eq 0 ]]
