local send = require("hypr.omackey.lib.send")
local prefs = require("hypr.setup-modules").values
local actions = {
  forward = send.tap("ALT", "Right"), back = send.tap("ALT", "Left"),
  ["new-tab"] = send.tap("CTRL", "T"), ["close-tab"] = send.tap("CTRL", "W"),
  reload = send.tap("CTRL", "R"),
  ["next-tab"] = send.tap("CTRL", "Tab"),
  ["previous-tab"] = send.tap("CTRL + SHIFT", "Tab"),
}
local function distance(a, b)
  local x, y = a.x - b.x, a.y - b.y
  return x*x + y*y
end

-- MacDesk simplifies the whole stroke before classifying its segments.
-- Iterate rather than recurse inside the compositor. Only cardinal directions
-- have bindings here: a diagonal must never count as a two-leg turn.
local sectors = { [0]="R", [2]="D", [4]="L", [6]="U" }
local function recognize(points)
  local stack, pattern = {{1, #points}}, ""
  while #stack > 0 do
    local pair = table.remove(stack)
    local first, last = pair[1], pair[2]
    local a, b = points[first], points[last]
    local dx, dy, length2 = b.x-a.x, b.y-a.y, distance(a,b)
    local split, largest = nil, 8*8
    for i = first+1, last-1 do
      local x, y = points[i].x-a.x, points[i].y-a.y
      local t = length2 == 0 and 0 or math.max(0, math.min(1, (x*dx+y*dy)/length2))
      local deviation = (x-t*dx)^2 + (y-t*dy)^2
      if deviation > largest then split, largest = i, deviation end
    end
    if split then
      stack[#stack+1] = {split, last}
      stack[#stack+1] = {first, split}
    elseif length2 >= 12*12 then
      local angle = math.atan(dy, dx) * 4 / math.pi
      local sector = angle < 0 and math.ceil(angle-0.5) or math.floor(angle+0.5)
      local direction = sectors[sector % 8]
      if not direction then return end
      if pattern:sub(-1) ~= direction then
        if #pattern == 2 then return end
        pattern = pattern .. direction
      end
    end
  end
  return pattern
end

local stroke, timer, deadline
local function trail(data)
  hl.dispatch(hl.dsp.event("macdesk-trail " .. data))
end
local function finish()
  if not stroke then return end
  stroke = nil
  timer:set_enabled(false)
  deadline:set_enabled(false)
  trail("end")
end
local function sample()
  if not stroke then return end
  local window = hl.get_active_window()
  if (window and window.address) ~= stroke.address then finish(); return end
  local p = hl.get_cursor_pos()
  if not p then return end
  local points = stroke.points
  local moved = distance(p, points[1]) >= 28*28
  if distance(p, points[#points]) >= 2*2 then
    if #points >= 1024 then finish(); return end
    points[#points+1] = p
    trail(string.format("point %.2f %.2f", p.x, p.y))
  end
  if moved and not stroke.dragged then
    stroke.dragged = true
    trail("show")
  end
end
hl.on("input.keyboard.key", function(code, _, state)
  if stroke and code == 9 and state == 1 then finish() end
end)
hl.on("config.unload", finish)
hl.bind("mouse:273", function()
  finish()
  local p = hl.get_cursor_pos()
  if not p then return end
  local window = hl.get_active_window()
  stroke = {points={p}, address=window and window.address}
  trail(string.format("begin %.2f %.2f", p.x, p.y))
  timer = timer or hl.timer(sample, {timeout=8, type="repeat"})
  timer:set_enabled(true)
  deadline = hl.timer(finish, {timeout=15000, type="oneshot"})
end, {description="Start MacDesk mouse gesture"})
hl.bind("mouse:273", function()
  sample()
  local completed = stroke
  if not completed then return end
  finish()
  if not completed.dragged then
    send.button("", "mouse:273", "down")
    send.button("", "mouse:273", "up")
    return
  end
  local pattern = recognize(completed.points)
  local action = actions[prefs[pattern]]
  if action then action() end
end, {release=true, description="Finish MacDesk mouse gesture"})
