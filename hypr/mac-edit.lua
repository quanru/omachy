local enabled = require("hypr.setup-modules").enabled
local send = require("hypr.omackey.lib.send")
local mapped = require("hypr.setup-modules").key
local guardCtrl = require("hypr.setup-modules").guardCtrl
local actions = {}
local function bind(chord, code, label, fallback, repeatable)
  if not enabled("editing") then return end
  actions[code] = fallback
  hl.unbind(chord)
  chord = mapped(chord)
  hl.bind(chord, guardCtrl(chord, function()
    local w = hl.get_active_window()
    if not w then fallback(nil); return end
    local terminal = o.has_tag(w, "terminal")
    hl.exec_cmd("~/.local/bin/fcitx-editkeys " .. code .. " " .. w.address .. (terminal and " terminal" or ""))
  end), { description = label, repeating = repeatable ~= false })
end

local function ctrl(code, label, key)
  local tap = send.tap("", key)
  bind("CTRL + " .. code:upper(), code, label, function() tap() end)
end
-- Let Fcitx handle composition first. Terminal buffers retain readline navigation.
local function boundary(code, label, key)
  local line, document = send.tap("", key), send.tap("CTRL", key)
  bind("CTRL + " .. code:upper(), code, label, function(w)
    if w and o.has_tag(w, "terminal") then line() else document() end
  end)
end
boundary("a", "Document start", "Home")
boundary("e", "Document end", "End")
ctrl("b", "Character left", "Left")
ctrl("f", "Character right", "Right")
ctrl("p", "Previous line", "Up")
ctrl("n", "Next line", "Down")
ctrl("d", "Delete forward", "Delete")

local word = send.tap("CTRL", "BackSpace")
local shellWord = send.tap("CTRL", "W")
bind("CTRL + W", "w", "Delete previous word", function(w)
  if w and o.has_tag(w, "terminal") then shellWord() else word() end
end)
local function trigger(id)
  return function() omackey.trigger(id) end
end
-- Do not invoke Finder-style file deletion for text-editing chords.
local function killLine(key, edge)
  local shell = send.tap("CTRL", key)
  local selectAndErase = send.seq(send.tap("SHIFT", edge), send.tap("", "BackSpace"))
  return function(w)
    if w and o.has_tag(w, "terminal") then shell(); return end
    local class = w and w.class:lower() or ""
    if class == "folio" or class:find("nautilus", 1, true) then return end
    selectAndErase()
  end
end
bind("CTRL + U", "u", "Delete to line start", killLine("U", "Home"), false)
bind("SUPER + BackSpace", "x", "Cancel composition or delete to line start", trigger("delete-line-start"), false)
bind("SUPER + Left", "s", "Line start", trigger("line-start"))
bind("SUPER + Right", "t", "Line end", trigger("line-end"))
bind("ALT + Left", "r", "Word left", trigger("word-left"))
bind("ALT + Right", "v", "Word right", trigger("word-right"))

if not enabled("editing") then
  hl.unbind("SUPER + DELETE")
elseif mapped("SUPER + DELETE") ~= "SUPER + DELETE" then
  hl.unbind("SUPER + DELETE")
  o.rebind(mapped("SUPER + DELETE"), "Delete to line end", trigger("delete-line-end"))
end

-- Reserve Vim navigation after all default and app-specific bindings load.
-- Dispatch plain arrows directly, including in terminals and during composition.
hl.on("config.reloaded", function()
  if not enabled("vim-navigation") then return end
  for key, direction in pairs({ H = "Left", J = "Down", K = "Up", L = "Right" }) do
    local chord = "CTRL + " .. key
    local arrow = send.tap("", direction)
    hl.unbind(chord)
    hl.bind(chord, guardCtrl(chord, function() arrow() end), {
      description = "Vim " .. direction .. " (global)", repeating = true,
    })
  end
end)

return function(code, address)
  local w = hl.get_active_window()
  if w and w.address == address and actions[code] then actions[code](w) end
end
