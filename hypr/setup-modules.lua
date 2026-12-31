-- This file is shared across all setup modules during a Hyprland config load.
local disabled = {}
local file = io.open(os.getenv("HOME") .. "/.config/omarchy-setup/disabled", "r")
if file then
  for name in file:lines() do disabled[name] = true end
  file:close()
end
-- In --verify-config Hyprland has no compositor event loop for timers or UI processes.
local args = io.open("/proc/self/cmdline", "rb")
local verify = false
if args then
  verify = args:read("*a"):find("\0--verify-config\0", 1, true) ~= nil
  args:close()
end
local values = {}
local function normalize(chord)
  local parts = {}
  for part in chord:upper():gmatch("[^ +]+") do parts[#parts+1] = part end
  table.sort(parts)
  return table.concat(parts, "+")
end
-- Generated from features.yaml, overridden only by reviewed local preferences.
for _, name in ipairs({ "action-defaults", "preferences" }) do
  local prefs = io.open(os.getenv("HOME") .. "/.config/omarchy-setup/" .. name, "r")
  if prefs then
    for line in prefs:lines() do
      local key, value = line:match("^([^=]+)=(.+)$")
      if key and key:find("+", 1, true) then
        values[normalize(key)] = value:gsub("%+", " + ")
      elseif key then
        values[key] = value
      end
    end
    prefs:close()
  end
end
-- Hyprland matches a cached modifier mask. Check its separate pressed-key
-- table before invoking a Ctrl shortcut, including during the release timer.
local function ctrlDown()
  return hl.is_key_down(37) or hl.is_key_down(105) or hl.is_key_down(66)
end

local function guardCtrl(chord, action)
  local normalized = normalize(chord)
  local key = normalized:match("^CTRL%+(%a)$") or normalized:match("^(%a)%+CTRL$")
  if normalized == "CTRL+SPACE" then key = "Space" end
  if not key then return action end
  local plain = require("hypr.omackey.lib.send").tap("", key)
  return function()
    if ctrlDown() then return action() end
    -- Deliver the original key directly without re-entering the shortcut.
    hl.exec_cmd("wtype -m ctrl")
    plain()
  end
end

return {
  ctrlDown = ctrlDown,
  guardCtrl = guardCtrl,
  values = values,
  key = function(chord) return values[normalize(chord)] or chord end,
  enabled = function(name) return not disabled[name] end,
  runtime = not verify,
}
