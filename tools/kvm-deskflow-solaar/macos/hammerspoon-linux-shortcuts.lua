-- Workstation Kit: Linux-style shortcuts on macOS (works with Deskflow CGEvent injection)
--
-- Behavior:
--   1. Copy / Paste / Cut (unified with Linux):
--      - Normal apps (Chrome, Safari, Notes, WeChat, Finder, ...):
--          Ctrl+C / Ctrl+V / Ctrl+X  -->  Cmd+C / Cmd+V / Cmd+X
--      - Terminals (Terminal, iTerm2, Ghostty, WezTerm, kitty, Alacritty, Warp):
--          Ctrl+Shift+C / Ctrl+Shift+V  -->  Cmd+C / Cmd+V
--          Ctrl+C / Ctrl+A / Ctrl+E / Ctrl+R ...  -->  passed through untouched
--      - VS Code / Cursor:
--          Passed through untouched (handled by keybindings.json via terminalFocus)
--      - Native Cmd+C / Cmd+V / Cmd+X remain intact everywhere.
--
--   2. Window Overview (unified with Linux GNOME Activities Overview):
--      - Tap-only Command (verified via eventtap: type=12 code=55 flags={cmd=true} -> flags={}):
--          Release within 0.35s without pressing any other key/mouse --> Mission Control (Mac F3)
--      - Any combo (Cmd+Tab, Cmd+Space, Cmd+Q, Cmd+Click, Cmd+Scroll, ...) works untouched.
--      - Uses Apple's built-in `/usr/bin/open -a "Mission Control"` (no private SkyLight API breakage).
--
-- Built-in diagnostics (run in Hammerspoon Console, or via `open -g hammerspoon://wk-check` / `wk-probe`):
--   _G.wkCheck()       -- print health report (accessibility, Secure Input, modifier mismatch hint)
--   _G.wkProbe(15)     -- log raw keyDown/keyUp/flagsChanged for 15s (auto-stops) & highlight Alt/Cmd mismatches

local eventtap = hs.eventtap
local types = eventtap.event.types
local newKeyEvent = eventtap.event.newKeyEvent

local KEY_C = hs.keycodes.map["c"]
local KEY_V = hs.keycodes.map["v"]
local KEY_X = hs.keycodes.map["x"]

-- Tap-only modifier for Mission Control (verified on Mac: code=55 flags={cmd=true}):
--   "cmd" -> Command (Linux Super_L -> Mac Cmd, matches the key that triggers GNOME Overview)
--   "alt" -> Option  (Linux Alt_L   -> Mac Opt)
local MC_TAP_MOD = "cmd"
local MC_TAP_MAX_SEC = 0.35

local TERMINAL_APPS = {
  ["com.apple.Terminal"] = true,
  ["com.googlecode.iterm2"] = true,
  ["com.mitchellh.ghostty"] = true,
  ["com.github.wez.wezterm"] = true,
  ["net.kovidgoyal.kitty"] = true,
  ["org.alacritty"] = true,
  ["dev.warp.Warp-Stable"] = true,
}

-- VS Code / Cursor manage editor vs integrated-terminal focus internally via keybindings.json
local PASSTHROUGH_APPS = {
  ["com.microsoft.VSCode"] = true,
  ["com.todesktop.230313mzl4w4u92"] = true, -- Cursor
}

-- Runtime telemetry for instant Alt/Cmd mismatch diagnosis
local stats = {
  lastSoloMod = nil,      -- "cmd" | "alt" | "ctrl" | "shift"
  lastSoloCode = nil,
  lastSoloAt = nil,
  oppositeModTaps = 0,    -- taps of the other key (alt when expecting cmd, or cmd when expecting alt)
  mcTriggers = 0,
  copyPasteRemaps = 0,
}

local function sendCmd(key)
  stats.copyPasteRemaps = stats.copyPasteRemaps + 1
  return true, {
    newKeyEvent({ "cmd" }, key, true),
    newKeyEvent({ "cmd" }, key, false),
  }
end

local function triggerMissionControl()
  stats.mcTriggers = stats.mcTriggers + 1
  if _G._wkDebug then
    hs.printf("[workstation-kit] triggering Mission Control (tap-%s, total=%d)", MC_TAP_MOD, stats.mcTriggers)
  end
  -- Public, stable across all macOS versions (unlike private hs.spaces APIs)
  hs.task.new("/usr/bin/open", nil, { "-a", "Mission Control" }):start()
end

local function soloModifierName(flags)
  local active = nil
  for _, name in ipairs({ "cmd", "alt", "ctrl", "shift", "fn" }) do
    if flags[name] then
      if active then return nil end -- more than one modifier down
      active = name
    end
  end
  return active
end

local function noModifiersDown(flags)
  return not flags.cmd and not flags.ctrl and not flags.alt and not flags.shift and not flags.fn
end

-- Diagnostic health check: detects Accessibility, Secure Input, and Alt/Cmd mismatches
function _G.wkCheck()
  local tapOk = _G._wkClipTap and _G._wkClipTap:isEnabled() or false
  local secureInput = eventtap.isSecureInputEnabled and eventtap.isSecureInputEnabled() or false
  local app = hs.application.frontmostApplication()
  local bid = app and app:bundleID() or "(unknown)"
  local expected = MC_TAP_MOD
  local opposite = (MC_TAP_MOD == "cmd") and "alt" or "cmd"

  hs.printf("========== [workstation-kit] Diagnostic Report ==========")
  hs.printf("  tapEnabled          : %s%s", tostring(tapOk), tapOk and "" or "  <-- ERROR: grant Accessibility to Hammerspoon!")
  hs.printf("  secureInputEnabled  : %s%s", tostring(secureInput), secureInput and "  <-- WARNING: blocks all shortcuts (uncheck Terminal -> Secure Keyboard Entry)" or "")
  hs.printf("  frontmostApp        : %s", bid)
  hs.printf("  configured MC tap   : %s (cmd=code 55/54, alt=code 58/61)", expected)
  hs.printf("  counters            : copyPasteRemaps=%d, mcTriggers=%d, oppositeModTaps(%s)=%d",
    stats.copyPasteRemaps, stats.mcTriggers, opposite, stats.oppositeModTaps)
  if stats.lastSoloMod then
    hs.printf("  last solo modifier  : %s (code=%s)", stats.lastSoloMod, tostring(stats.lastSoloCode))
  else
    hs.printf("  last solo modifier  : (none received yet)")
  end
  if stats.oppositeModTaps > 0 and stats.mcTriggers == 0 then
    hs.printf("  [HINT] Received %d solo '%s' taps but 0 '%s' triggers!", stats.oppositeModTaps, opposite, expected)
    hs.printf("         Possible cause: HHKB Alt/◇ swap changed, or Deskflow Modifier keys were swapped on Linux.")
  end
  hs.printf("  Tip: run `_G.wkProbe(15)` to inspect live Alt/Cmd/Ctrl events for 15s.")
  hs.printf("=========================================================")
end

-- Live modifier & key probe (auto-stops after `seconds`, default 15s)
function _G.wkProbe(seconds)
  local duration = tonumber(seconds) or 15
  if _G._wkProbeTap then
    _G._wkProbeTap:stop()
    _G._wkProbeTap = nil
  end
  if _G._wkProbeTimer then
    _G._wkProbeTimer:stop()
    _G._wkProbeTimer = nil
  end

  local expected = MC_TAP_MOD
  local opposite = (MC_TAP_MOD == "cmd") and "alt" or "cmd"
  hs.printf("[workstation-kit] Probe started for %ds. Press your target key (Alt/Cmd/Ctrl+C) now...", duration)
  hs.alert.show(string.format("Key Probe active (%ds)", duration), 2)

  _G._wkProbeTap = eventtap.new({ types.keyDown, types.keyUp, types.flagsChanged }, function(e)
    local et = e:getType()
    local code = e:getKeyCode()
    local fl = e:getFlags()
    local solo = soloModifierName(fl)
    local note = ""
    if et == types.flagsChanged then
      if solo == expected then
        note = string.format("  [OK: matches MC_TAP_MOD='%s']", expected)
      elseif solo == opposite then
        note = string.format("  [MISMATCH: got '%s', script expects '%s'! Check HHKB keymap or Deskflow modifiers]", opposite, expected)
      elseif solo == "ctrl" then
        note = "  [Ctrl modifier]"
      end
    end
    hs.printf("[wk-probe] type=%d code=%d flags=%s%s", et, code, hs.inspect(fl):gsub("%s+", " "), note)
    return false
  end)
  _G._wkProbeTap:start()

  _G._wkProbeTimer = hs.timer.doAfter(duration, function()
    if _G._wkProbeTap then
      _G._wkProbeTap:stop()
      _G._wkProbeTap = nil
    end
    hs.printf("[workstation-kit] Probe finished.")
  end)
end

-- Register URL handlers for terminal/script automation
hs.urlevent.bind("reload", function()
  hs.reload()
end)
hs.urlevent.bind("wk-check", function()
  hs.openConsole(true)
  _G.wkCheck()
end)
hs.urlevent.bind("wk-probe", function()
  hs.openConsole(true)
  _G.wkCheck()
  _G.wkProbe(15)
end)

-- Stop previous instances cleanly on Hammerspoon reload
if _G._wkClipTap then
  _G._wkClipTap:stop()
  _G._wkClipTap = nil
end
if _G._wkClipTapGuard then
  _G._wkClipTapGuard:stop()
  _G._wkClipTapGuard = nil
end
if _G._wkProbeTap then
  _G._wkProbeTap:stop()
  _G._wkProbeTap = nil
end

local mcTapCandidate = false
local mcTapDownAt = 0
local otherSoloCandidate = nil

local watchedEvents = {
  types.keyDown,
  types.flagsChanged,
  types.leftMouseDown,
  types.rightMouseDown,
  types.otherMouseDown,
  types.scrollWheel,
}

_G._wkClipTap = eventtap.new(watchedEvents, function(event)
  local etype = event:getType()

  -- Mouse clicks or scrolling cancel any pending modifier tap (e.g., Cmd+Click / Cmd+Scroll)
  if etype ~= types.keyDown and etype ~= types.flagsChanged then
    mcTapCandidate = false
    otherSoloCandidate = nil
    return false
  end

  if etype == types.flagsChanged then
    local flags = event:getFlags()
    local code = event:getKeyCode()
    local solo = soloModifierName(flags)

    if _G._wkDebug then
      hs.printf(
        "[workstation-kit] flagsChanged code=%d alt=%s cmd=%s ctrl=%s shift=%s",
        code,
        tostring(flags.alt or false),
        tostring(flags.cmd or false),
        tostring(flags.ctrl or false),
        tostring(flags.shift or false)
      )
    end

    if solo == MC_TAP_MOD then
      stats.lastSoloMod = solo
      stats.lastSoloCode = code
      stats.lastSoloAt = hs.timer.secondsSinceEpoch()
      otherSoloCandidate = nil
      if not mcTapCandidate then
        mcTapCandidate = true
        mcTapDownAt = stats.lastSoloAt
      end
    elseif solo then
      -- Track opposite modifier taps so _G.wkCheck() can flag Alt/Cmd mismatch immediately
      stats.lastSoloMod = solo
      stats.lastSoloCode = code
      stats.lastSoloAt = hs.timer.secondsSinceEpoch()
      mcTapCandidate = false
      otherSoloCandidate = solo
    elseif noModifiersDown(flags) then
      if mcTapCandidate then
        local elapsed = hs.timer.secondsSinceEpoch() - mcTapDownAt
        mcTapCandidate = false
        if elapsed <= MC_TAP_MAX_SEC then
          hs.timer.doAfter(0, triggerMissionControl)
        end
      elseif otherSoloCandidate then
        local opposite = (MC_TAP_MOD == "cmd") and "alt" or "cmd"
        if otherSoloCandidate == opposite then
          stats.oppositeModTaps = stats.oppositeModTaps + 1
        end
        otherSoloCandidate = nil
      end
    else
      mcTapCandidate = false
      otherSoloCandidate = nil
    end
    return false
  end

  -- Any normal keyDown cancels pending Mission Control tap
  mcTapCandidate = false
  otherSoloCandidate = nil

  local flags = event:getFlags()
  -- Fast path: only care about Ctrl+C/V/X (and Ctrl+Shift+C/V in terminals) without Cmd/Alt
  if not flags.ctrl or flags.cmd or flags.alt then
    return false
  end

  local code = event:getKeyCode()
  if code ~= KEY_C and code ~= KEY_V and code ~= KEY_X then
    return false
  end

  local app = hs.application.frontmostApplication()
  local bid = app and app:bundleID() or ""

  if PASSTHROUGH_APPS[bid] then
    return false
  end

  if TERMINAL_APPS[bid] then
    -- Terminals: Ctrl+Shift+C/V -> Cmd+C/V; Ctrl+C stays SIGINT
    if flags.shift then
      if code == KEY_C then return sendCmd("c") end
      if code == KEY_V then return sendCmd("v") end
    end
    return false
  end

  -- All other apps: Ctrl+C/V/X -> Cmd+C/V/X (no Shift)
  if not flags.shift then
    if code == KEY_C then return sendCmd("c") end
    if code == KEY_V then return sendCmd("v") end
    if code == KEY_X then return sendCmd("x") end
  end

  return false
end)

_G._wkClipTap:start()

-- Keep-alive guard: macOS can auto-disable an eventtap if the system stalls momentarily
_G._wkClipTapGuard = hs.timer.doEvery(5, function()
  if _G._wkClipTap and not _G._wkClipTap:isEnabled() then
    _G._wkClipTap:start()
  end
end)

local msg = string.format("Workstation Kit active (Ctrl+C/V + tap-%s F3)", MC_TAP_MOD)
hs.printf("[workstation-kit] %s (tapEnabled=%s)", msg, tostring(_G._wkClipTap:isEnabled()))
hs.alert.show(msg, 2)
