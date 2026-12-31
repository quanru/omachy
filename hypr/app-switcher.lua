local windows = require("hypr.omackey.lib.windows")
local ring, position
local names, shortcuts, badges = {}, {}, {}
local last_key, pending
local function snapshot_labels()
  local catalog = {}
  local file = io.open(os.getenv("XDG_RUNTIME_DIR") .. "/omarchy-switcher-names.tsv")
  if file then
    for line in file:lines() do
      local id, label, key = line:match("^([^\t]+)\t([^\t]+)\t([A-Z0-9]?)$")
      if id then catalog[id] = {label, key} end
    end
    file:close()
  end
  local counts = {}
  for _, app in ipairs(ring) do
    local id = app:lower()
    local entry = catalog[id] or catalog[(id:gsub("%-desktop$", ""))]
    names[app] = entry and entry[1] or app
    local k = entry and entry[2] or app:upper():match("[A-Z0-9]") or ""
    shortcuts[app] = k
    counts[k] = (counts[k] or 0) + 1
    badges[app] = k == "" and "—" or (counts[k] == 1 and k or k .. " ×" .. counts[k])
  end
end
local serial = 0
local published, revealTimer
local function publish()
  serial = serial + 1
  local clock = assert(io.open("/proc/uptime"))
  local uptime = clock:read("*n")
  clock:close()
  local sequence = string.format("%016d-%010d", math.floor(uptime * 100), serial)
  published = sequence
  local items = {}
  for _, app in ipairs(ring or {}) do items[#items+1] = table.concat({app:gsub("[%c]", " "), names[app] or app, badges[app]}, "\t") end
  local data = table.concat(items, "\n"):gsub("'", "'\\''")
  hl.exec_cmd("omarchy-shell macdesk.switcher update " .. sequence .. " " .. (ring and position or 0) .. " '" .. data .. "'")
end

local function candidates()
  local list = windows.visible()
  for _, w in ipairs(hl.get_windows({mapped = true})) do
    if w.workspace and w.workspace.name == "special:minimized" then list[#list+1] = w end
  end
  table.sort(list, function(a,b) return a.focus_history_id < b.focus_history_id end)
  local apps, latest = {}, {}
  for _, w in ipairs(list) do
    local app = windows.app_of(w)
    if not latest[app] then
      apps[#apps+1], latest[app] = app, w
    elseif latest[app].workspace.name == "special:minimized" and not w.workspace.special then
      latest[app] = w
    end
  end
  return apps, latest
end

local function step(direction)
  if not ring then
    local apps = candidates()
    if #apps == 0 then return end
    ring, position = apps, 1
    snapshot_labels()
    hl.dispatch(hl.dsp.submap("app-initials"))
    -- Resolve quick taps entirely in Hyprland. A shell timer can race the
    -- asynchronous release message and show a panel after the user lets go.
    local timer
    timer = hl.timer(function()
      if revealTimer ~= timer or not ring then return end
      revealTimer = nil
      publish()
    end, {timeout = 220, type = "oneshot"})
    revealTimer = timer
  end
  pending, last_key = nil, nil
  position = (position - 1 + direction) % #ring + 1
  if not revealTimer then publish() end
end

local function finish(commit)
  if not ring then return end
  local selected = ring[position]
  ring, pending, last_key = nil, nil, nil
  hl.dispatch(hl.dsp.submap("reset"))
  if revealTimer then
    revealTimer:set_enabled(false)
    revealTimer = nil
  else
    publish()
  end
  published = nil
  if commit then
    local _, latest = candidates()
    local target = latest[selected]
    if target then
      if target.workspace.name == "special:minimized" then
        local dest = hl.get_active_workspace()
        if not dest or not dest.id then return end
        hl.dispatch(hl.dsp.window.move({window = "address:" .. target.address, workspace = tostring(dest.id), follow = false}))
      end
      windows.focus(target)
    end
  end
end

if require("hypr.setup-modules").runtime then
  hl.layer_rule({match = {namespace = "^macdesk-launcher$"}, blur = true, ignore_alpha = 0.55, no_anim = true})
  hl.layer_rule({match = {namespace = "^mac-app-switcher$"}, blur = true, ignore_alpha = 0.52, no_anim = true})
  hl.exec_cmd("python3 ~/.config/hypr/switcher-names.py")
end
local mapped = require("hypr.setup-modules").key
local function bind(original, ...)
  if mapped(original) ~= original then hl.unbind(original) end
  o.rebind(mapped(original), ...)
end
bind("SUPER + TAB", "Switch app", function() step(1) end)
bind("SUPER + SHIFT + TAB", "Switch app backwards", function() step(-1) end)
bind("SUPER + SPACE", "Cancel app switch or open Omarchy main menu", function()
  if ring then
    finish(false)
  else
    hl.exec_cmd("omarchy-shell shell toggle macdesk.launcher || omarchy-menu toggle root")
  end
end)
bind("SUPER + ESCAPE", "Cancel app switch or open system menu", function()
  if ring then
    finish(false)
  else
    hl.exec_cmd("omarchy-menu toggle system")
  end
end)
local function jump(key)
  if not ring then return end
  local matches = {}
  for i, app in ipairs(ring) do
    if shortcuts[app] == key then matches[#matches+1] = i end
  end
  if #matches == 0 then return end
  local selected = matches[1]
  if last_key == key then
    for i, index in ipairs(matches) do
      if index == position then selected = matches[i % #matches + 1]; break end
    end
  end
  position, last_key = selected, key
  if #matches == 1 then finish(true); return end
  if not revealTimer then publish() end
  local timer
  timer = hl.timer(function()
    if pending == timer then finish(true) end
  end, {timeout = 500, type = "oneshot"})
  pending = timer
end
hl.define_submap("app-initials", function()
  for key in ("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"):gmatch(".") do
    hl.bind("SUPER + " .. key, function() jump(key) end)
    hl.bind("SUPER + SHIFT + " .. key, function() jump(key) end)
  end
  hl.bind(mapped("SUPER + TAB"), function() step(1) end)
  hl.bind(mapped("SUPER + SHIFT + TAB"), function() step(-1) end)
  for _, key in ipairs({"ESCAPE", "SPACE"}) do
    hl.bind(mapped("SUPER + " .. key), function() finish(false) end)
  end
end)
hl.on("input.keyboard.key", function(code, _, state)
  if state == 0 and (code == 133 or code == 134) then finish(true) end
end)
local function pick(index, version)
  if ring and version == published and ring[index] then
    position = index
    finish(true)
  end
end
return { step = step, finish = finish, pick = pick }
