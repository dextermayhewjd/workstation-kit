#!/usr/bin/env bash
set -euo pipefail

# Linux 端（Ubuntu 24.04 X11 / Wayland 通用）Deskflow 安装脚本（推荐经 bootstrap/linux.sh 调用，会自动区分会话）：
# - 安装 Deskflow（Flatpak）
# - 可选：放行 UFW 24800/tcp
# - 可选：为指定 Wi-Fi 关闭省电休眠
# - 可选：配置 Deskflow / Solaar 开机自启
#
# 用法示例：
#   ./scripts/setup-linux.sh
#   ./scripts/setup-linux.sh --wifi "ChinaNet-606-5G" --autostart --with-solaar

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KIT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

WIFI_SSID=""
ENABLE_AUTOSTART=0
WITH_SOLAAR=0
SKIP_UFW=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --wifi)
      WIFI_SSID="${2:-}"
      shift 2
      ;;
    --autostart)
      ENABLE_AUTOSTART=1
      shift
      ;;
    --with-solaar)
      WITH_SOLAAR=1
      shift
      ;;
    --skip-ufw)
      SKIP_UFW=1
      shift
      ;;
    -h|--help)
      cat <<'EOF'
用法: ./scripts/setup-linux.sh [选项]

选项:
  --wifi <SSID>   为指定 Wi-Fi 连接关闭省电模式并提高自动连接优先级（推荐 5GHz）
  --autostart     Deskflow 交给 systemd --user（登录启动+崩溃重启+看门狗）；Solaar 开机自启
  --with-solaar   同时通过 pipx 安装 Solaar、应用 UTF-8 补丁并安装 udev 规则
  --skip-ufw      跳过 UFW 24800/tcp 放行
  -h, --help      显示帮助
EOF
      exit 0
      ;;
    *)
      echo "未知参数: $1" >&2
      exit 1
      ;;
  esac
done

echo "==> 1. 安装 Deskflow (Flatpak)"
if ! command -v flatpak >/dev/null 2>&1; then
  sudo apt-get update
  sudo apt-get install -y flatpak
fi
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install -y --noninteractive flathub org.deskflow.deskflow

if [[ "$SKIP_UFW" -eq 0 ]] && command -v ufw >/dev/null 2>&1; then
  echo "==> 2. 检查 UFW 防火墙并放行 24800/tcp"
  if grep -q '^ENABLED=yes' /etc/ufw/ufw.conf 2>/dev/null; then
    sudo ufw allow 24800/tcp || echo "    ⚠️ 放行失败（需 sudo 密码）；若 Mac 已能连上 24800 可忽略，否则手动执行: sudo ufw allow 24800/tcp"
  else
    echo "    UFW 未启用，跳过。"
  fi
fi

if [[ -n "$WIFI_SSID" ]] && command -v nmcli >/dev/null 2>&1; then
  echo "==> 3. 优化 Wi-Fi 连接: $WIFI_SSID（关闭省电 + 优先自动连接）"
  nmcli connection modify "$WIFI_SSID" 802-11-wireless.powersave 2 connection.autoconnect-priority 10
  nmcli connection up "$WIFI_SSID" || true
fi

if [[ "$WITH_SOLAAR" -eq 1 ]]; then
  echo "==> 4. 安装 Solaar (pipx + udev 规则 + UTF-8 主机名补丁)"
  if ! command -v pipx >/dev/null 2>&1; then
    sudo apt-get update
    sudo apt-get install -y pipx python3-gi gir1.2-gtk-3.0 gir1.2-appindicator3-0.1 gir1.2-notify-0.7
  fi
  pipx install --system-site-packages solaar || pipx upgrade solaar
  python3 "$KIT_DIR/solaar/patch-hidpp20-utf8.py" || true

  UDEV_SRC="$HOME/.local/share/pipx/venvs/solaar/lib/udev/rules.d/42-logitech-unify-permissions.rules"
  if [[ -f "$UDEV_SRC" ]]; then
    sudo cp "$UDEV_SRC" /etc/udev/rules.d/
    sudo udevadm control --reload-rules
    sudo udevadm trigger -s hidraw
  else
    echo "    未在 pipx venv 中找到 42-logitech-unify-permissions.rules，请手动安装 udev 规则。"
  fi
fi

if [[ "$ENABLE_AUTOSTART" -eq 1 ]]; then
  echo "==> 5. 配置开机自启 (~/.config/autostart/)"
  # Deskflow 由 systemd --user 管理（自动重启 + 看门狗），不再用 autostart/deskflow.desktop
  "$KIT_DIR/scripts/install-deskflow-autostart.sh"
  mkdir -p "$HOME/.config/autostart"

  SOLAAR_BIN="$(command -v solaar || true)"
  if [[ -n "$SOLAAR_BIN" ]]; then
    sed "s|__SOLAAR_BIN__|$SOLAAR_BIN|g" "$KIT_DIR/autostart/solaar.desktop" \
      > "$HOME/.config/autostart/solaar.desktop"
  fi
fi

cat <<'EOF'

完成！接下来的手动确认步骤（约 2 分钟）：
1. 打开 Deskflow（flatpak run org.deskflow.deskflow），选择 Server（共享本机键鼠）
2. 在 Configure 中添加 Mac 屏幕名称（dextermayhewdeMacBook-Pro.local）到左/右侧
3. 勾选 "Use relative mouse moves"，保持 TLS 加密开启，点击 Start
4. 在 Mac 端 Deskflow 中填入本机局域网 IP，核对一次 TLS 指纹后即可使用
EOF
