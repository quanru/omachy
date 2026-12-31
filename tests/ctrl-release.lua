-- Run from the checkout with lua tests/ctrl-release.lua. No real keys or commands.
local bindings, events, held, calls = {}, {}, {}, {}
local function record(s) calls[#calls + 1] = s end
hl = {
  bind = function(chord, fn) bindings[chord] = fn end,
  unbind = function(chord) bindings[chord] = nil end,
  on = function(event, fn) events[event] = fn end,
  is_key_down = function(code) return held[code] end,
  get_active_window = function() return {address = "0x1"} end,
  exec_cmd = record,
}
o = { has_tag = function() return false end, rebind = function() end }
package.loaded["hypr.omackey.lib.send"] = {
  tap = function(mods, key) return function() record(mods .. ":" .. key:lower()) end end,
  seq = function() return function() error("unexpected sequence") end end,
}
require("hypr.mac-edit")
events["config.reloaded"]()
for key in ("D W U A E B F P N H J K L"):gmatch("%S") do
  local run = assert(bindings["CTRL + " .. key])
  held, calls = {}, {}
  run()
  assert(calls[#calls] == ":" .. key:lower(), key .. " after release: " .. table.concat(calls, ","))
  assert(#calls == 2 and calls[1] == "wtype -m ctrl")
  for _, code in ipairs({37, 66, 105}) do
    held, calls = {[code] = true}, {}
    run()
    run()
    assert(#calls == 2 and calls[1] == calls[2])
    if key:match("[HJKL]") then
      assert(calls[1] == ":" .. ({H="left",J="down",K="up",L="right"})[key])
    else
      assert(calls[1]:find("fcitx-editkeys " .. key:lower() .. " 0x1", 1, true))
    end
  end
end
local guard = require("hypr.setup-modules").guardCtrl
for _, key in ipairs({"C","S","T","SPACE"}) do
  local run = guard("CTRL + " .. key, function() record("shortcut") end)
  held, calls = {}, {}
  run()
  assert(#calls == 2 and calls[2] == ":" .. key:lower())
  held[66] = true
  run()
  assert(calls[3] == "shortcut")
end
held, calls = {}, {}
guard("SUPER + D", function() record("remapped") end)()
assert(#calls == 1 and calls[1] == "remapped")
print("Ctrl release, held and repeat checks passed")
local edit = require("hypr.mac-edit")
for _, terminal in ipairs({false,true}) do
  o.has_tag = function(_, tag) return terminal and tag == "terminal" end
  calls = {}
  edit("a", "0x1")
  edit("e", "0x1")
  local mods = terminal and "" or "CTRL"
  assert(calls[1] == mods .. ":home" and calls[2] == mods .. ":end")
end
print("Document and terminal boundary checks passed")
