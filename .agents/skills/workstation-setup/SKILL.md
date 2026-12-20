---
name: workstation-setup
description: >-
  Use when initializing a new Linux or macOS workstation from this repository,
  configuring or troubleshooting Deskflow KVM, GNOME Wayland clipboard syncing
  or overwrites, HHKB and macOS Hammerspoon shortcuts (Ctrl+C/V, terminal
  Ctrl+Shift+C/V, tap-Command Mission Control F3), stuck modifier keys, or
  switching between office (fred) and home (fredkeira-workstation) hosts.
---

# Workstation Setup & Troubleshooting

## Overview

Unified workflow for running one HHKB Hybrid + MX Master 3S across Linux (Ubuntu 24.04) and macOS with Deskflow KVM, `wayland-clip-bridge`, and Mac Hammerspoon `CGEventTap` shortcuts.

## Quick Routing

| Task / Environment | Entrypoint |
| :--- | :--- |
| **Any task — find the right action first** | `bin/wk list <keyword>` → `bin/wk run <id>`; health overview `bin/wk doctor` (human users: just `wk`) |
| New/existing Ubuntu host (X11 **or** Wayland) | Run `./bootstrap/linux.sh` — auto-detects session: X11 → Deskflow native clipboard, no `clip-bridge`; Wayland → `clip-bridge` + `enableClipboard=false`. Always resets Deskflow modifiers to default. `--check` = read-only report |
| Deskflow modifier swap / clipboard flag drift | `./tools/kvm-deskflow-solaar/scripts/deskflow-config-guard.sh [--check] [--clipboard on\|off]` |
| New or existing **macOS** client | Run `./bootstrap/mac.sh` (installs Deskflow + login item + Hammerspoon + VS Code bindings + `clip-bridge` LaunchAgent) |
| Update Mac shortcuts only | Run `./tools/kvm-deskflow-solaar/scripts/mac-linux-style-shortcuts.sh` (`--undo` to revert) |
| Diagnose Mac Alt/Command/Ctrl issues | Run `./tools/kvm-deskflow-solaar/scripts/mac-diagnose-shortcuts.sh --probe` (or `_G.wkCheck()` / `_G.wkProbe(15)` in Hammerspoon Console) |
| Switching office ↔ home | Verify host checklist below; never swap Deskflow modifiers |

---

## Initialization & Verification

### 1. Linux Host (`fred` / Ubuntu 24.04 Wayland)

1. Check connectivity to Mac first:
   ```bash
   ping -c 5 dextermayhewdeMacBook-Pro.local
   ```
   If LAN is isolated, fall back to a 2-in-1 USB switch + `wayland-clip-bridge` (if reachable).
2. Run `./bootstrap/linux.sh` (add `--wifi "<5GHz-SSID>"` only if Linux uses Wi-Fi; add `--with-solaar` only if Bluetooth/pairing needs Solaar).
3. One-time Deskflow GUI checks:
   - Mode = **Server**; in **Configure**, place Mac **directly adjacent** to the Linux host (no gap).
   - Mac screen → **Modifier keys**: keep **all defaults** (`Ctrl=Ctrl`, `Super=Super`).
   - Enable **Use relative mouse moves** and **TLS**; on **Wayland**, uncheck **Clipboard sharing** (`enableClipboard=false`).
4. Verify all Linux services and sockets:
   ```bash
   for u in deskflow deskflow-watchdog clip-bridge; do
     printf '%-18s active=%-8s enabled=%s\n' "$u" \
       "$(systemctl --user is-active $u)" "$(systemctl --user is-enabled $u)"
   done
   curl -s http://127.0.0.1:24801/health; echo
   ss -tn | grep -E ':2480[01] '
   ```
   Expect: all three `active` + `enabled`, `/health` returns `"backend": "xwayland-gtk3"`, and Mac has `ESTAB` on `24800` and `24801`.

### 2. macOS Client (Works at Both Office & Home)

1. Run `./bootstrap/mac.sh` (idempotent; restarts Hammerspoon so updated Lua loads immediately).
2. One-time macOS UI checks:
   - **System Settings → Privacy & Security → Accessibility**: enable both **Deskflow** and **Hammerspoon**.
   - Terminal menu **Terminal → Secure Keyboard Entry**: must be **unchecked**.
   - Deskflow Client: point to current Linux IP (or `<host>.local`), accept TLS fingerprint.
3. Verify on Mac:
   - Hammerspoon Console shows `Workstation Kit active (Ctrl+C/V + tap-cmd F3) (tapEnabled=true)`.
   - `clip-bridge` LaunchAgent:
     ```bash
     launchctl print "gui/$(id -u)/com.workstationkit.clip-bridge" | grep -E "state =|pid ="
     tail -n 5 ~/Library/Logs/clip-bridge-mac.log
     ```

### 3. Unified Key Map (Both Systems)

- Normal apps: `Ctrl+C / V / X` (Mac keeps native `⌘C / ⌘V / ⌘X` too).
- Terminals (GNOME Terminal, Mac Terminal/iTerm2/etc.) & VS Code integrated terminal: `Ctrl+Shift+C / V`, `Ctrl+C` remains SIGINT, `Ctrl+A/E/R/W` untouched.
- Window overview: single tap `Super_L` (Mac `⌘`, verified `type=12 code=55 flags={cmd=true}`, release ≤0.35s) → GNOME Overview / macOS Mission Control (`open -a "Mission Control"`).
- Doubao IME on Mac: `⌃⇧K`.

---

## Troubleshooting Decision Table

| Symptom | Root Cause | Fix / Reference |
| :--- | :--- | :--- |
| Clipboard not syncing on Ubuntu 24.04 Wayland | GNOME 46 `InputCapture v1` does not expose clipboard to Deskflow | Run `wayland-clip-bridge`; retire only when `busctl --user get-property org.freedesktop.portal.Desktop /org/freedesktop/portal/desktop org.freedesktop.portal.InputCapture version` ≥ `u 2` ([nvidia-wayland-and-clipboard.md](../../../notes/nvidia-wayland-and-clipboard.md)) |
| Linux copy gets overwritten ~1s later by old Mac text | Deskflow `Clipboard sharing` still on, pushing stale cache back | Uncheck **Clipboard sharing** in Deskflow GUI (`enableClipboard=false`) and Restart |
| Connected, but cursor won't cross to Mac (`no input capture pointer barriers found`) | Screens not adjacent in Deskflow Configure grid | Drag Mac screen directly next to Linux screen in Configure |
| Deskflow drops (`portal input capture session was closed, exiting`) | GNOME closed Wayland EIS session | Handled automatically by `deskflow-watchdog` (~45s); manual: `systemctl --user restart deskflow` (service uses `flatpak kill` because Flatpak spawns a separate scope) |
| Pressing `/` outputs `?` (Stuck Shift) | Deskflow GNOME Wayland bug (`#9011`/`#10278`), often triggered with HHKB USB bounce or `ydotool` paste | Tap Left + Right Shift to clear; else `systemctl --user restart deskflow`. If frequent, use 2-in-1 USB switch + keep `clip-bridge` ([deskflow-wayland-gnome.md](../../../notes/deskflow-wayland-gnome.md)) |
| Mac shortcuts / Alt / Command / tap-Cmd F3 not firing or swapped | Hammerspoon not reloaded, `tapEnabled=false`, Secure Keyboard Entry on, legacy `NSUserKeyEquivalents`, or `alt`/`cmd` mismatch (HHKB keymap or Deskflow modifier swap) | Run `./tools/kvm-deskflow-solaar/scripts/mac-diagnose-shortcuts.sh --probe` (runs `_G.wkCheck()` + 15s live `_G.wkProbe` marking `[OK]` vs `[MISMATCH]`); see [macos-modifier-diagnostics.md](../../../notes/macos-modifier-diagnostics.md) |
| Mac `Ctrl+Shift+K` (Doubao IME) or terminal `Ctrl+C` broken, mainly at home | Stale Deskflow `modifierCtrl=super`/`modifierSuper=ctrl` from the deprecated 2026-12-12 swap → Mac receives `⌘⇧K` | `./bootstrap/linux.sh` (or `deskflow-config-guard.sh`); Doubao hotkey must be `⌃⇧K` ([hhkb-mac-shortcuts.md](../../../notes/hhkb-mac-shortcuts.md)) |
| Ping spikes (50–170ms) over Wi-Fi | Linux Wi-Fi powersave or Mac Wi-Fi sleep | See [linux-wifi-latency.md](../../../notes/linux-wifi-latency.md) |
| Exact error string lookup & full incident log | All verbatim error logs & 20 verified incidents on `fred` | See [macos-modifier-diagnostics.md](../../../notes/macos-modifier-diagnostics.md) and [failure-log-2026-12-fred.md](../../../notes/failure-log-2026-12-fred.md) |

---

## Office (`fred`) ↔ Home (`fredkeira-workstation`) Switch Checklist

1. **Never swap Deskflow modifiers on either host** (`Ctrl=Ctrl`, `Super=Super`), since Hammerspoon handles Mac mapping locally.
2. **Switch Deskflow Client Server address on Mac** between `192.168.130.88` (office) and `fredkeira-workstation.local` (home).
3. **Check Linux session type** (`echo $XDG_SESSION_TYPE`): X11 keeps Deskflow Clipboard sharing on; Wayland turns it off and uses `wayland-clip-bridge`.
4. **Never set `WaylandEnable=false`** on `fred` (RTX 4090 + NVIDIA 595 + Kernel 7.0 freezes on boot).
