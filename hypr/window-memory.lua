-- One frame per app, relative to its monitor. Never store window titles.
local path = os.getenv("HOME") .. "/.local/state/omarchy-window-frames.tsv"
local frames = {}
local file = io.open(path, "r")
if file then
  for line in file:lines() do
    local id, x, y, width, height, maximized =
      line:match("^([^%c]+)\t(%-?%d+)\t(%-?%d+)\t(%d+)\t(%d+)\t([01])$")
    if id and tonumber(width) > 0 and tonumber(height) > 0 then
      frames[id] = {tonumber(x), tonumber(y), tonumber(width), tonumber(height), tonumber(maximized)}
    end
  end
  file:close()
end

local function store()
  local f = io.open(path .. ".tmp", "w")
  if not f then return end
  local ok = true
  for id, frame in pairs(frames) do
    if not f:write(id, "\t", table.concat(frame, "\t"), "\n") then ok = false; break end
  end
  if f:close() and ok then os.rename(path .. ".tmp", path) end
end

local function app(w)
  -- The workspace claims ordinary windows, excluding dialogs and special floats.
  if not w.monitor or not w.floating or (w.fullscreen or 0) ~= 0 or
     not o.has_tag(w, "omarchy-mode-floated") or o.has_tag(w, "pip") then return end
  local id = w.class
  if id and id ~= "" and not id:find("%c") then return id end
end

local function area(m)
  local width, height = math.floor(m.width / m.scale), math.floor(m.height / m.scale)
  if m.transform % 2 == 1 then width, height = height, width end
  local r = m.reserved
  return m.x + r.left, m.y + r.top, width - r.left - r.right, height - r.top - r.bottom
end

return function(saved, layout)
  hl.on("window.close", function(w)
    local previous = saved[w.address]
    saved[w.address] = nil
    local id = app(w)
    if not id then return end
    local left, top = area(w.monitor)
    local maximized = o.has_tag(w, "macdesk-maximized")
    -- A config reload drops the in-memory pre-maximize frame.
    if maximized and not previous and frames[id] and frames[id][5] == 1 then return end
    local rect = maximized and previous or {x=w.at.x, y=w.at.y, width=w.size.x, height=w.size.y}
    if rect.width <= 0 or rect.height <= 0 then return end
    frames[id] = {math.floor(rect.x-left), math.floor(rect.y-top),
                  math.floor(rect.width), math.floor(rect.height), maximized and 1 or 0}
    store()
  end)

  local function restore(w)
    local frame = frames[app(w)]
    if not frame or o.has_tag(w, "macdesk-maximized") then return end
    local left, top, width, height = area(w.monitor)
    if width <= 0 or height <= 0 then return end
    local sx, sy = math.min(width, frame[3]), math.min(height, frame[4])
    local x = left + math.max(0, math.min(width-sx, frame[1]))
    local y = top + math.max(0, math.min(height-sy, frame[2]))
    if frame[5] == 1 then
      if sx < width or sy < height then
        saved[w.address] = {x=x, y=y, width=sx, height=sy, floating=true}
      end
      layout("maximize")(w)
    else
      hl.dispatch(hl.dsp.window.resize({x=sx, y=sy, relative=false, window=w}))
      hl.dispatch(hl.dsp.window.move({x=x, y=y, relative=false, window=w}))
    end
  end

  -- Wait for the workspace opening rules and decorations to settle.
  local pending = {}
  hl.on("window.open", function(w)
    local address, stable = w.address, w.stable_id
    pending[address] = hl.timer(function()
      pending[address] = nil
      local target = hl.get_window("address:" .. address)
      if target and target.mapped and target.stable_id == stable then restore(target) end
    end, {timeout=16, type="oneshot"})
  end)
end
