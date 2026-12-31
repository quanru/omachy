local modules = require("hypr.setup-modules")
if not modules.enabled("hot-corners") or not modules.runtime then return end
hl.layer_rule({match = {namespace = "^omarchy-dock-apps$"}, blur = true, ignore_alpha = 0.08, no_anim = true})
hl.layer_rule({match = {namespace = "^omarchy-dock$"}, blur = true, ignore_alpha = 0.30})
hl.layer_rule({match = {namespace = "^corner-window-overview$"}, blur = true, no_anim = true})
hl.layer_rule({match={namespace="^macdesk-dock-transition$"}, no_anim=true})
hl.animation({leaf="workspaces", enabled=true, speed=2.3, bezier="easeOutQuint", style="slide"})
for _, side in ipairs({"left", "right"}) do
  local step = side == "left" and "-1" or "1"
  hl.gesture({fingers=3, direction=side, action="unset"})
  hl.gesture({fingers=3, direction=side, action=function()
    hl.exec_cmd("omarchy-shell macdesk.spaces step " .. step)
  end})
end
local actions = {
  apps = "omarchy-shell omarchy.dock apps",
  overview = "omarchy-shell shell toggle macdesk.overview",
}

local function corner(radius)
  local p, m = hl.get_cursor_pos(), hl.get_monitor_at_cursor()
  if not p then return end
  if not m then
    local monitors = hl.get_monitors()
    if #monitors ~= 1 then return end
    m = monitors[1]
  end
  local w, h = m.width, m.height
  if m.transform % 2 == 1 then w, h = h, w end
  w, h = math.floor(w / m.scale), math.floor(h / m.scale)
  if w < 32 or h < 32 then return end
  local x, y = p.x - m.x, p.y - m.y
  -- Keep the right-edge midpoint reachable for an explicit KVM handoff.
  -- Do not pull the pointer back across a real multi-monitor boundary.
  if (x < 0 or y < 0 or x >= w or y >= h or (x >= w-2 and y < 8))
      and #hl.get_monitors() == 1 then
    x, y = math.max(0, math.min(w-1, x)), math.max(0, math.min(h-1, y))
    if x >= w-2 and y < 8 then x = w-3 end
    hl.dispatch(hl.dsp.cursor.move({x=m.x+x, y=m.y+y}))
  end
  local side = x < radius and "l" or (x >= w-radius and "r")
  local edge = y < radius and "t" or (y >= h-radius and "b")
  if side and edge then return edge .. side, m.name end
end

local previous, previous_monitor = corner(8)
return hl.timer(function()
  local current, monitor = corner(previous and 16 or 8)
  if current and (current ~= previous or monitor ~= previous_monitor) then
    local cmd = actions[modules.values[current]]
    if cmd then hl.dispatch(hl.dsp.exec_cmd(cmd)) end
  end
  previous, previous_monitor = current, monitor
end, { timeout = 32, type = "repeat" })
