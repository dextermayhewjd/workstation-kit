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
--      - Tap-only Left Option (keycode 58, sent by Linux Alt_L = HHKB key left of Space after Alt/◇ swap):
--          Release within 0.35s without pressing any other key/mouse --> Mission Control (Mac F3)
--      - Any combo (Opt+key, Opt+Click, ...) works untouched.

local eventtap = hs.eventtap
local types = eventtap.event.types
local newKeyEvent = eventtap.event.newKeyEvent

local KEY_C = hs.keycodes.map["c"]
local KEY_V = hs.keycodes.map["v"]
local KEY_X = hs.keycodes.map["x"]

-- Tap-only key for Mission Control:
--   "alt" -> Left Option  (keycode 58, Linux Alt_L = HHKB key immediately left of Space after Alt/◇ hardware swap)
--   "cmd" -> Left Command (keycode 55, Linux Super_L = leftmost key after Alt/◇ hardware swap)
local MC_TAP_MOD = "alt"
local MC_TAP_KEYCODE = (MC_TAP_MOD == "alt") and 58 or 55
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

local function sendCmd(key)
  return true, {
    newKeyEvent({ "cmd" }, key, true),
    newKeyEvent({ "cmd" }, key, false),
  }
end

local function triggerMissionControl()
  if hs.spaces and hs.spaces.toggleMissionControl then
    local ok, err = pcall(hs.spaces.toggleMissionControl)
    if ok then return end
    hs.printf("[workstation-kit] toggleMissionControl error: %s", tostring(err))
  end
  hs.application.launchOrFocus("Mission Control")
end

local function onlyTargetModifierDown(flags)
  if MC_TAP_MOD == "cmd" then
    return flags.cmd and not flags.ctrl and not flags.alt and not flags.shift and not flags.fn
  else
    return flags.alt and not flags.ctrl and not flags.cmd and not flags.shift and not flags.fn
  end
end

local function noModifiersDown(flags)
  return not flags.cmd and not flags.ctrl and not flags.alt and not flags.shift and not flags.fn
end

-- Stop previous instances cleanly on Hammerspoon reload
if _G._wkClipTap then
  _G._wkClipTap:stop()
  _G._wkClipTap = nil
end
if _G._wkClipTapGuard then
  _G._wkClipTapGuard:stop()
  _G._wkClipTapGuard = nil
end

local mcTapCandidate = false
local mcTapDownAt = 0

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
    return false
  end

  if etype == types.flagsChanged then
    local code = event:getKeyCode()
    local flags = event:getFlags()

    if code == MC_TAP_KEYCODE then
      if onlyTargetModifierDown(flags) then
        mcTapCandidate = true
        mcTapDownAt = hs.timer.secondsSinceEpoch()
      elseif mcTapCandidate and noModifiersDown(flags) then
        local elapsed = hs.timer.secondsSinceEpoch() - mcTapDownAt
        mcTapCandidate = false
        if elapsed <= MC_TAP_MAX_SEC then
          hs.timer.doAfter(0, triggerMissionControl)
        end
      else
        mcTapCandidate = false
      end
    else
      -- Another modifier key pressed/released while holding target modifier -> combo, not a tap
      mcTapCandidate = false
    end
    return false
  end

  -- Any normal keyDown cancels pending Mission Control tap (e.g., Cmd+Tab, Cmd+Space, Cmd+Q)
  mcTapCandidate = false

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

hs.printf("[workstation-kit] Linux-style Ctrl+C/V + tap-%s Mission Control active", MC_TAP_MOD)
