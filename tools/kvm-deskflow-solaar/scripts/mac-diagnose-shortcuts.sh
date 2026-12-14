#!/usr/bin/env bash
set -euo pipefail

# macOS 端一键体检 & Alt/Command 修饰键错乱诊断脚本
# 用法：
#   ./mac-diagnose-shortcuts.sh          静态检查 + 打开 Hammerspoon 健康报告
#   ./mac-diagnose-shortcuts.sh --probe  额外启动 15 秒实时按键抓包（检测 Alt/Cmd 是否对调或丢失）

MODE="check"
if [[ "${1:-}" == "--probe" ]]; then
  MODE="probe"
fi

echo "==> 1. 检查关键进程（Deskflow / Hammerspoon / clip-bridge）"
for proc in Deskflow Hammerspoon; do
  if pgrep -x "$proc" >/dev/null 2>&1; then
    echo "  [OK]   $proc 正在运行"
  else
    echo "  [FAIL] $proc 未运行！"
  fi
done
if launchctl print "gui/$(id -u)/com.workstationkit.clip-bridge" 2>/dev/null | grep -q "state = running"; then
  echo "  [OK]   clip-bridge LaunchAgent 正在运行"
else
  echo "  [WARN] clip-bridge LaunchAgent 未运行（若是 X11 家里主机可忽略）"
fi

echo
echo "==> 2. 检查旧版菜单快捷键残留（NSUserKeyEquivalents 会干扰 Hammerspoon ⌘C/⌘V）"
LEGACY_HIT=0
for domain in -g com.apple.Terminal com.googlecode.iterm2 com.microsoft.VSCode; do
  OUT="$(defaults read "$domain" NSUserKeyEquivalents 2>/dev/null || true)"
  if echo "$OUT" | grep -qiE '"(Copy|拷贝|复制|Paste|粘贴|Cut|剪切)"'; then
    echo "  [WARN] $domain 仍残留复制/粘贴菜单快捷键，可能与 Hammerspoon 冲突！"
    LEGACY_HIT=1
  fi
done
if [[ "$LEGACY_HIT" -eq 0 ]]; then
  echo "  [OK]   无旧版 NSUserKeyEquivalents 残留"
fi

echo
echo "==> 3. 检查 Hammerspoon 模块配置"
HS_MOD="$HOME/.hammerspoon/workstation_linux_shortcuts.lua"
HS_INIT="$HOME/.hammerspoon/init.lua"
if [[ -f "$HS_MOD" ]]; then
  echo "  [OK]   模块存在: $HS_MOD"
  grep -E '^local MC_TAP_MOD' "$HS_MOD" | sed 's/^/         /'
else
  echo "  [FAIL] 缺少模块: $HS_MOD（请重新运行 mac-linux-style-shortcuts.sh）"
fi
if grep -qF 'require("workstation_linux_shortcuts")' "$HS_INIT" 2>/dev/null; then
  echo "  [OK]   init.lua 已加载模块"
else
  echo "  [FAIL] init.lua 未引用 workstation_linux_shortcuts"
fi

echo
echo "==> 4. 检查 VS Code keybindings.json（编辑器 vs 终端区分）"
VSC_KB="$HOME/Library/Application Support/Code/User/keybindings.json"
if [[ -f "$VSC_KB" ]] && grep -q 'workbench.action.terminal.copySelection' "$VSC_KB"; then
  echo "  [OK]   VS Code 终端 Ctrl+Shift+C/V 绑定已存在"
else
  echo "  [WARN] VS Code 未检测到终端绑定: $VSC_KB"
fi

echo
echo "==> 5. 触发 Hammerspoon 实时诊断（请查看弹出的 Hammerspoon Console）"
if [[ "$MODE" == "probe" ]]; then
  echo "  启动 15 秒实时探针：接下来请在 Mac 屏幕上轻按目标 Alt / Command 键，Console 会标出 [OK] 或 [MISMATCH]。"
  open -g "hammerspoon://wk-probe" 2>/dev/null || true
else
  open -g "hammerspoon://wk-check" 2>/dev/null || true
  echo "  提示：若 Alt/Command 行为仍不符预期，加参数重跑："
  echo "        $0 --probe"
fi
