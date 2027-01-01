#!/usr/bin/env bash
set -euo pipefail

# Linux GNOME Wayland 纯 CPU 本地离线语音输入（Handy）一键初始化与护栏修复（可重复执行）：
# - 检查依赖（handy / ydotool / wl-copy / gjs / input 组权限）并启停 ydotool.service
# - 安装 XWayland 零焦点多屏悬浮条（handy-overlay.service），替代 GNOME 下会抢焦点的原生浮窗
# - 写入/更新 GNOME 自定义快捷键（默认 <Control><Shift>k，自动将 <Primary> 规范为 <Control>）
# - 合并 Handy 关键 Wayland 配置到 ~/.local/share/com.pais.handy/settings_store.json：
#     keyboard_implementation=none / overlay_style=none / typing_tool=ydotool /
#     paste_method=shift_insert / transcribe_accelerator=cpu（可选 auto/keep）
#
# 用法：
#   ./setup.sh [--binding '<Control><Shift>k'] [--clipboard keep|dont_modify|copy_to_clipboard]
#              [--accelerator cpu|auto|keep] [--fix-only] [--no-restart] [--uninstall]

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOL_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

SYSTEMD_DIR="$HOME/.config/systemd/user"
SERVICE_NAME="handy-overlay.service"
SERVICE_DST="$SYSTEMD_DIR/$SERVICE_NAME"
HANDY_SETTINGS="$HOME/.local/share/com.pais.handy/settings_store.json"
HANDY_CMD="handy --toggle-transcription"
SHORTCUT_NAME="Handy 语音输入"

BINDING="<Control><Shift>k"
EXPLICIT_BINDING=0
CLIPBOARD_MODE="keep"   # keep | dont_modify | copy_to_clipboard
ACCELERATOR="cpu"       # cpu | auto | keep
FIX_ONLY=0
NO_RESTART=0
UNINSTALL=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --binding) BINDING="${2:-}"; EXPLICIT_BINDING=1; shift 2 ;;
    --clipboard) CLIPBOARD_MODE="${2:-}"; shift 2 ;;
    --accelerator) ACCELERATOR="${2:-}"; shift 2 ;;
    --fix-only) FIX_ONLY=1; shift ;;
    --no-restart) NO_RESTART=1; shift ;;
    --uninstall) UNINSTALL=1; shift ;;
    -h|--help) sed -n '4,15p' "$0"; exit 0 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

case "$CLIPBOARD_MODE" in
  keep|dont_modify|copy_to_clipboard) ;;
  *) echo "无效 --clipboard 值: $CLIPBOARD_MODE（可选 keep / dont_modify / copy_to_clipboard）" >&2; exit 2 ;;
esac
case "$ACCELERATOR" in
  cpu|auto|keep) ;;
  *) echo "无效 --accelerator 值: $ACCELERATOR（可选 cpu / auto / keep）" >&2; exit 2 ;;
esac

# --fix-only 且未显式指定 --binding 时，沿用已有的 GNOME 语音快捷键，避免覆盖用户自定义键位
if [[ "$FIX_ONLY" -eq 1 && "$EXPLICIT_BINDING" -eq 0 ]] && command -v gsettings >/dev/null 2>&1; then
  EXISTING_BINDING="$(python3 - "$HANDY_CMD" <<'PY' 2>/dev/null || true
import ast, subprocess, sys
target_cmd = sys.argv[1]
schema = "org.gnome.settings-daemon.plugins.media-keys"
key_schema = f"{schema}.custom-keybinding"
raw = subprocess.check_output(["gsettings", "get", schema, "custom-keybindings"], text=True).strip()
if raw.startswith("@as "):
    raw = raw[4:]
for p in ast.literal_eval(raw):
    cmd = subprocess.check_output(["gsettings", "get", f"{key_schema}:{p}", "command"], text=True).strip().strip("'")
    if cmd == target_cmd:
        print(subprocess.check_output(["gsettings", "get", f"{key_schema}:{p}", "binding"], text=True).strip().strip("'"))
        break
PY
)"
  [[ -n "$EXISTING_BINDING" ]] && BINDING="$EXISTING_BINDING"
fi

# GNOME Mutter 不识别 GTK 序列化的 <Primary>，统一规范为 <Control>
BINDING="${BINDING//<Primary>/<Control>}"
BINDING="${BINDING//<primary>/<Control>}"

# 从 GNOME 绑定字符串派生可读标签（Ctrl+Shift+K）和 Handy 小写表示（ctrl+shift+k）
read -r SHORTCUT_LABEL HANDY_BINDING < <(python3 - "$BINDING" <<'PY'
import re, sys

raw = sys.argv[1].strip()
mods = [m.lower() for m in re.findall(r"<([^>]+)>", raw)]
key = re.sub(r"<[^>]+>", "", raw).strip()

mod_label_map = {"control": "Ctrl", "ctrl": "Ctrl", "shift": "Shift", "alt": "Alt", "super": "Super", "meta": "Super"}
mod_handy_map = {"control": "ctrl", "ctrl": "ctrl", "shift": "shift", "alt": "alt", "super": "super", "meta": "super"}

labels = [mod_label_map.get(m, m.title()) for m in mods]
handy = [mod_handy_map.get(m, m) for m in mods]
if key:
    labels.append(key.upper() if len(key) == 1 else key.title())
    handy.append(key.lower())

print("+".join(labels) or "Ctrl+Shift+K", "+".join(handy) or "ctrl+shift+k")
PY
)

remove_gnome_shortcut() {
  python3 - "$HANDY_CMD" <<'PY'
import ast, subprocess, sys

target_cmd = sys.argv[1]
schema = "org.gnome.settings-daemon.plugins.media-keys"
key_schema = f"{schema}.custom-keybinding"

raw = subprocess.check_output(["gsettings", "get", schema, "custom-keybindings"], text=True).strip()
if raw.startswith("@as "):
    raw = raw[4:]
paths = list(ast.literal_eval(raw))
kept = []
removed = []
for p in paths:
    cmd = subprocess.check_output(["gsettings", "get", f"{key_schema}:{p}", "command"], text=True).strip().strip("'")
    if cmd == target_cmd:
        removed.append(p)
        subprocess.run(["gsettings", "reset-recursively", f"{key_schema}:{p}"], check=False)
    else:
        kept.append(p)
if removed:
    val = "@as []" if not kept else "[" + ", ".join(f"'{p}'" for p in kept) + "]"
    subprocess.run(["gsettings", "set", schema, "custom-keybindings", val], check=True)
    print(f"已移除 GNOME 自定义快捷键: {', '.join(removed)}")
else:
    print("未发现指向 handy --toggle-transcription 的 GNOME 快捷键")
PY
}

if [[ "$UNINSTALL" -eq 1 ]]; then
  systemctl --user disable --now "$SERVICE_NAME" 2>/dev/null || true
  rm -f "$SERVICE_DST"
  systemctl --user daemon-reload
  if command -v gsettings >/dev/null 2>&1; then
    remove_gnome_shortcut || true
  fi
  echo "已卸载 $SERVICE_NAME 与 GNOME 语音快捷键（Handy 本体、模型与历史记录未删除）。"
  exit 0
fi

echo "==> 1. 检查运行依赖与权限"
missing=()
command -v handy >/dev/null 2>&1 || missing+=("handy (从 https://github.com/cjpais/Handy/releases 安装 .deb)")
command -v ydotool >/dev/null 2>&1 || missing+=("ydotool")
command -v wl-copy >/dev/null 2>&1 || missing+=("wl-clipboard")
command -v gjs >/dev/null 2>&1 || missing+=("gjs")
command -v gsettings >/dev/null 2>&1 || missing+=("libglib2.0-bin")

if [[ ${#missing[@]} -gt 0 ]]; then
  echo "    ⚠️ 检测到缺少依赖："
  for m in "${missing[@]}"; do
    echo "       - $m"
  done
  echo "    Ubuntu 可先执行：sudo apt-get update && sudo apt-get install -y ydotool wl-clipboard gjs"
fi

if ! id -nG | grep -qw input; then
  echo "    ⚠️ 当前用户 ($USER) 不在 input 组，ydotoold 将无法打开 /dev/uinput。"
  echo "       请执行：sudo usermod -aG input \"\$USER\" 后注销重登。"
fi

if systemctl --user list-unit-files ydotool.service >/dev/null 2>&1; then
  systemctl --user enable --now ydotool.service 2>/dev/null || true
  if systemctl --user is-active -q ydotool.service; then
    echo "    OK: ydotool.service 运行中"
  else
    echo "    ⚠️ ydotool.service 未启动（常见原因：刚加入 input 组尚未注销重登）"
  fi
fi

echo "==> 2. 配置 GNOME 自定义快捷键 ($BINDING -> $HANDY_CMD)"
if command -v gsettings >/dev/null 2>&1; then
  python3 - "$BINDING" "$HANDY_CMD" "$SHORTCUT_NAME" <<'PY'
import ast, subprocess, sys

binding, target_cmd, label = sys.argv[1], sys.argv[2], sys.argv[3]
schema = "org.gnome.settings-daemon.plugins.media-keys"
key_schema = f"{schema}.custom-keybinding"
prefix = "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/"

raw = subprocess.check_output(["gsettings", "get", schema, "custom-keybindings"], text=True).strip()
if raw.startswith("@as "):
    raw = raw[4:]
paths = list(ast.literal_eval(raw))

slot = None
for p in paths:
    cmd = subprocess.check_output(["gsettings", "get", f"{key_schema}:{p}", "command"], text=True).strip().strip("'")
    if cmd == target_cmd:
        slot = p
        break

if slot is None:
    used = set(paths)
    idx = 0
    while f"{prefix}custom{idx}/" in used:
        idx += 1
    slot = f"{prefix}custom{idx}/"
    paths.append(slot)
    val = "[" + ", ".join(f"'{p}'" for p in paths) + "]"
    subprocess.run(["gsettings", "set", schema, "custom-keybindings", val], check=True)

subprocess.run(["gsettings", "set", f"{key_schema}:{slot}", "name", label], check=True)
subprocess.run(["gsettings", "set", f"{key_schema}:{slot}", "command", target_cmd], check=True)
subprocess.run(["gsettings", "set", f"{key_schema}:{slot}", "binding", binding], check=True)
print(f"    OK: {slot} -> {binding}")
PY
else
  echo "    ⚠️ 未找到 gsettings，跳过 GNOME 快捷键写入"
fi

echo "==> 3. 写入 Handy Wayland 防抢焦点与快捷键护栏 ($HANDY_SETTINGS)"
HANDY_WAS_RUNNING=0
if pgrep -x handy >/dev/null 2>&1; then
  HANDY_WAS_RUNNING=1
  if [[ "$NO_RESTART" -eq 0 ]]; then
    echo "    暂停正在运行的 Handy 以避免退出时覆盖 settings_store.json..."
    pkill -x handy 2>/dev/null || true
    for _ in $(seq 1 20); do
      pgrep -x handy >/dev/null 2>&1 || break
      sleep 0.2
    done
  fi
fi

if [[ -f "$HANDY_SETTINGS" ]]; then
  cp -p "$HANDY_SETTINGS" "${HANDY_SETTINGS}.bak"
  python3 - "$HANDY_SETTINGS" "$HANDY_BINDING" "$CLIPBOARD_MODE" "$ACCELERATOR" <<'PY'
import json, sys
from pathlib import Path

path = Path(sys.argv[1])
handy_binding, clip_mode, accel = sys.argv[2], sys.argv[3], sys.argv[4]

data = json.loads(path.read_text(encoding="utf-8"))
s = data.setdefault("settings", {})

s["keyboard_implementation"] = "none"
s["overlay_style"] = "none"
s["typing_tool"] = "ydotool"
if s.get("paste_method") in (None, "", "direct"):
    s["paste_method"] = "shift_insert"
if accel != "keep":
    s["transcribe_accelerator"] = accel
if clip_mode != "keep":
    s["clipboard_handling"] = clip_mode
elif not s.get("clipboard_handling"):
    s["clipboard_handling"] = "dont_modify"

bindings = s.setdefault("bindings", {})
transcribe = bindings.setdefault("transcribe", {})
transcribe["current_binding"] = handy_binding

path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
print(
    f"    OK: keyboard_implementation=none, overlay_style=none, typing_tool=ydotool, "
    f"paste_method={s['paste_method']}, transcribe_accelerator={s.get('transcribe_accelerator')}, "
    f"clipboard_handling={s.get('clipboard_handling')}, binding={handy_binding}"
)
PY
else
  echo "    ⚠️ 未找到 $HANDY_SETTINGS（请先启动一次 Handy 完成初始化后再重跑本脚本）"
fi

if [[ "$FIX_ONLY" -eq 0 || ! -f "$SERVICE_DST" ]]; then
  echo "==> 4. 安装并启动零焦点多屏悬浮条 ($SERVICE_NAME, 提示: $SHORTCUT_LABEL)"
  chmod +x "$TOOL_DIR/handy-overlay.js"
  mkdir -p "$SYSTEMD_DIR"
  sed -e "s|__OVERLAY_SCRIPT__|$TOOL_DIR/handy-overlay.js|g" \
      -e "s|__SHORTCUT_LABEL__|$SHORTCUT_LABEL|g" \
    "$TOOL_DIR/systemd/$SERVICE_NAME" > "$SERVICE_DST"
  systemctl --user daemon-reload
  systemctl --user enable --now "$SERVICE_NAME"
  systemctl --user restart "$SERVICE_NAME"
else
  echo "==> 4. 刷新零焦点浮窗快捷键提示 ($SHORTCUT_LABEL)"
  if grep -q '^Environment=HANDY_OVERLAY_SHORTCUT=' "$SERVICE_DST" 2>/dev/null; then
    sed -i "s|^Environment=HANDY_OVERLAY_SHORTCUT=.*|Environment=HANDY_OVERLAY_SHORTCUT=$SHORTCUT_LABEL|" "$SERVICE_DST"
    systemctl --user daemon-reload
  fi
  systemctl --user restart "$SERVICE_NAME"
fi

if [[ "$NO_RESTART" -eq 0 ]] && command -v handy >/dev/null 2>&1; then
  if [[ "$HANDY_WAS_RUNNING" -eq 1 || "$FIX_ONLY" -eq 0 ]]; then
    echo "==> 5. 后台启动 Handy"
    if ! pgrep -x handy >/dev/null 2>&1; then
      systemd-run --user --collect --description="Handy Speech to Text" /usr/bin/handy --start-hidden >/dev/null 2>&1 || \
        setsid -f /usr/bin/handy --start-hidden </dev/null >/dev/null 2>&1
      sleep 2
    fi
  fi
fi

echo "==> 6. 运行只读自检"
"$SCRIPT_DIR/check.sh" || true
