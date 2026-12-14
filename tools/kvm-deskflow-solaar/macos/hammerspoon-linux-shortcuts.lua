-- Workstation Kit: Linux-style copy/paste on macOS (works with Deskflow CGEvent injection)
--
-- Behavior:
--   - Normal apps (Chrome, Safari, Notes, WeChat, Finder, ...):
--       Ctrl+C / Ctrl+V / Ctrl+X  -->  Cmd+C / Cmd+V / Cmd+X
--   - Terminals (Terminal, iTerm2, Ghostty, WezTerm, kitty, Alacritty, Warp):
--       Ctrl+Shift+C / Ctrl+Shift+V  -->  Cmd+C / Cmd+V
--       Ctrl+C / Ctrl+A / Ctrl+E / Ctrl+R ...  -->  passed through untouched
--   - VS Code / Cursor:
--       Passed through untouched (handled by keybindings.json via terminalFocus)
--   - Native Cmd+C / Cmd+V / Cmd+X remain intact everywhere.

local eventtap = hs.eventtap
local types = eventtap.event.types
local newKeyEvent = eventtap.event.newKeyEvent

local KEY_C = hs.keycodes.map["c"]
local KEY_V = hs.keycodes.map["v"]
local KEY_X = hs.keycodes.map["x"]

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

-- Stop previous instance cleanly on Hammerspoon reload
if _G._wkClipTap then
  _G._wkClipTap:stop()
  _G._wkClipTap = nil
end
if _G._wkClipTapGuard then
  _G._wkClipTapGuard:stop()
  _G._wkClipTapGuard = nil
end

_G._wkClipTap = eventtap.new({ types.keyDown }, function(event)
  local flags = event:getFlags()
  -- Fast path: only care when Ctrl is held without Cmd/Alt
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

hs.printf("[workstation-kit] Linux-style Ctrl+C/V eventtap active")
