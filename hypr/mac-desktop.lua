local enabled = require("hypr.setup-modules").enabled
local mapped = require("hypr.setup-modules").key
local function bind(original, ...)
  local chosen = mapped(original)
  if original ~= chosen then hl.unbind(original) end
  o.rebind(chosen, ...)
end

if enabled("notifications") and require("hypr.setup-modules").runtime then
  -- The notification layer covers the screen height. Only blur the card fill.
  hl.layer_rule({match = {namespace = "^omarchy-notifications$"}, blur = true, ignore_alpha = 0.8})
  hl.layer_rule({match = {namespace = "^macdesk-notification-center$"}, blur = true, ignore_alpha = 0.4, no_anim = true})
end

if enabled("mac-shortcuts") then
  o.rebind("SUPER + Q", "Quit app through tray or close its windows", function()
    local w = hl.get_active_window()
    if not w then return end
    if not w.pid or w.pid <= 0 or w.class == "" then
      hl.dispatch(hl.dsp.window.close({window=w}))
      return
    end
    local args = {tostring(w.pid)}
    for _, other in ipairs(hl.get_windows({mapped=true})) do
      if other.pid == w.pid and other.class == w.class then
        args[#args+1] = other.address
      end
    end
    hl.exec_cmd("~/.local/bin/omarchy-quit-app " .. table.concat(args, " "))
  end)
end

local omackey_send = require("hypr.omackey.lib.send")
-- Leave Command+W with OMacKey so the focused app handles tab closure.
-- OMacKey owns the default handlers. Keep the dispatch helpers for other modules.
for key, action in pairs({A="select-all", F="find", W="close-tab", C="copy", V="paste", Z="undo"}) do
  local original = "SUPER + " .. key
  if not enabled("mac-shortcuts") then
    hl.unbind(original)
  elseif mapped(original) ~= original then
    bind(original, action, function() omackey.trigger(action) end)
  end
end
-- Isolate virtual keyboards and release their keys on disconnect.
if enabled("keyboard") then hl.config({ input = { virtualkeyboard = { share_states = 0, release_pressed_on_close = true } } }) end
if not enabled("keyboard") then hl.config({ input = { kb_options = "" } }) end
require("hypr.mac-edit")

local ctrlDown = require("hypr.setup-modules").ctrlDown
local guardCtrl = require("hypr.setup-modules").guardCtrl
local function ctrlCommand(original, label, command)
  bind(original, label, guardCtrl(mapped(original), function() hl.exec_cmd(command) end))
end
if enabled("capture") then
  -- Ctrl+S for screenshot (Super+S stays Save via OMacKey send_key_state, no collision)
  local command = [[if [ -x "$HOME/.local/share/omarchy-shot/bin/omasnap" ]; then exec "$HOME/.local/share/omarchy-shot/bin/omasnap" --notify; else exec omarchy-capture-screenshot; fi]]
  ctrlCommand("CTRL + S", "Screenshot", command)
end

if enabled("keyboard") then
  -- This optional plugin uses private compositor state. Never load it on another build.
  local function reconcileOnRemoval()
    if not require("hypr.setup-modules").runtime or hl.version() ~= "0.57.2" then return false end
    local path = os.getenv("HOME") .. "/.local/share/omarchy-modifier-fix/mod.so"
    for _, name in ipairs({"/var/lib/pacman/local/hyprland-0.57.2-12/desc", path}) do
      local f = io.open(name, "r")
      if not f then return false end
      f:close()
    end
    hl.plugin.load(path)
    for _, plugin in ipairs(hl.get_loaded_plugins()) do
      if plugin.name == "modifier-reconcile" then return true end
    end
    return false
  end
  if not reconcileOnRemoval() then
    local pending
    hl.on("input.keyboard.key", function(code, _, state)
      if code ~= 37 and code ~= 105 and code ~= 66 then return end
      if pending then pending:set_enabled(false); pending = nil end
      if state ~= 0 then return end
      -- Only reset after release, never because a chord has been held too long.
      pending = hl.timer(function()
        pending = nil
        if ctrlDown() then return end
        for _, key in ipairs({50, 62, 64, 108, 133, 134}) do
          if hl.is_key_down(key) then return end
        end
        hl.exec_cmd("wtype -m ctrl")
      end, { timeout = 45, type = "oneshot" })
    end)
  end
  -- Use Ctrl+Space for language switching in every application.
  ctrlCommand("CTRL + SPACE", "Switch input language", os.getenv("HOME") .. "/.local/bin/omarchy-ime-switch")
end

if enabled("layout") then
  -- MacDesk window layouts from the Mac. Option + Command maps to Alt + Super.
  -- Delegate live xdg-decoration negotiation to Omarchy's titlebar plugin.
  -- XWayland has no xdg-decoration request. Keep the normal fallback there.
  local function wechat_frame(w)
    local class = (w.class or ""):lower()
    return class == "wechat" or class == "weixin" or class == "com.tencent.wechat"
  end
  -- Some Electron builds request server decorations even with a custom
  -- titlebar. Check the runtime once per window, without launching helpers or
  -- opening paths supplied by the client. Fail back to normal CSD negotiation.
  local frames = {}
  local function electron_runtime(pid)
    if not pid or pid <= 0 then return false end
    local maps = io.open("/proc/" .. pid .. "/maps", "r")
    if not maps then return false end
    local data = maps:read(1024 * 1024) or ""
    maps:close()
    local dir = data:match(" (/[^\n]-)/v8_context_snapshot%.bin\n")
    return dir ~= nil and data:find(" " .. dir .. "/libffmpeg.so\n", 1, true) ~= nil
      and data:find(" " .. dir .. "/resources.pak\n", 1, true) ~= nil
  end
  hl.on("window.close", function(w) frames[w.address] = nil end)
  local function client_frame(w)
    if o.has_tag(w, "macdesk-system-frame") then return false end
    if o.has_tag(w, "macdesk-client-frame") then return true end
    -- Keep existing overrides for system Electron and sandboxed packages.
    local class = (w.class or ""):lower()
    if class == "md.obsidian.obsidian" or class == "obsidian" then return true end
    if w.xwayland then return false end
    local cached = frames[w.address]
    if not cached or cached.pid ~= w.pid then
      cached = { pid = w.pid, client = electron_runtime(w.pid) }
      frames[w.address] = cached
    end
    return cached.client
  end
  if hl.plugin and hl.plugin.hyprbars then
    hl.window_rule({ match = { xwayland = false }, ["hyprbars:no_bar"] = "csd" })
    -- Keep the shell's overlay exclusions ahead of ordinary decorations.
    hl.window_rule({ match = { tag = "pip" }, ["hyprbars:no_bar"] = true })
    hl.window_rule({ match = { class = "^WebcamOverlay-(small|medium|large)$" }, ["hyprbars:no_bar"] = true })
    hl.window_rule({ match = { class = "^Hermes$", title = "^Hermes HUD$" }, ["hyprbars:no_bar"] = true })
  end
  local maximized_rule = { match = { tag = "macdesk-maximized" }, rounding = 0, border_size = 0 }
  if hl.plugin and hl.plugin.hyprbars then maximized_rule["hyprbars:no_bar"] = true end
  hl.window_rule(maximized_rule)
  -- Omarchy can reapply its own titlebar tag whenever window rules refresh.
  -- Give the titlebar plugin an independent tag controlled by the layout.
  local titlebar_tag = "macdesk-titlebar"
  local function sync_titlebar(w)
    local show = not o.has_tag(w, "macdesk-maximized") and not client_frame(w) and not (w.xwayland and wechat_frame(w))
    if o.has_tag(w, titlebar_tag) ~= show then
      hl.dispatch(hl.dsp.window.tag({tag=(show and "+" or "-") .. titlebar_tag, window=w}))
    end
  end
  hl.on("window.open", sync_titlebar)
  hl.on("window.class", sync_titlebar)
  hl.on("config.reloaded", function()
    if not (hl.plugin and hl.plugin.hyprbars) then return end
    hl.config({ plugin = { hyprbars = { workspace_tag = titlebar_tag } } })
    for _, w in ipairs(hl.get_windows({mapped=true})) do sync_titlebar(w) end
  end)
  -- Sliding the minimized workspace can leave a render offset on restored windows.
  hl.workspace_rule({ workspace = "special:minimized", animation = "fade" })
  local saved_layouts = {}

  local function macdesk_layout(layout)
    return function(target)
      local w = target or hl.get_active_window()
      if not w or not w.monitor then return end
      local maximized = o.has_tag(w, "macdesk-maximized")
      local saved = saved_layouts[w.address]
      if layout == "restore" or (layout == "maximize" and maximized) then
        if not saved and not maximized then return end
        -- A config reload drops Lua state but leaves the maximized window in place.
        if not saved then layout = "center" else layout = "restore" end
      end
      if maximized then
        hl.dispatch(hl.dsp.window.tag({tag="-macdesk-maximized", window=w}))
        sync_titlebar(w)
      end
      if layout == "restore" then
        saved_layouts[w.address] = nil
        if saved.floating then
          hl.dispatch(hl.dsp.window.resize({ x = saved.width, y = saved.height, relative = false, window = w }))
          hl.dispatch(hl.dsp.window.move({ x = saved.x, y = saved.y, relative = false, window = w }))
        else
          hl.dispatch(hl.dsp.window.float({ action = "off", window = w }))
        end
        return
      end
      if not saved and not maximized then
        saved = { x = w.at.x, y = w.at.y, width = w.size.x, height = w.size.y, floating = w.floating }
        saved_layouts[w.address] = saved
      end
      local m = w.monitor
      local width, height = math.floor(m.width / m.scale), math.floor(m.height / m.scale)
      if m.transform % 2 == 1 then width, height = height, width end
      local r = m.reserved
      width, height = width - r.left - r.right, height - r.top - r.bottom
      local x, y = m.x + r.left, m.y + r.top
      if layout == "center" then
        local cw, ch = math.floor(width * 0.6), math.floor(height * 0.75)
        x, y = x + math.floor((width - cw) / 2), y + math.floor((height - ch) / 2)
        width, height = cw, ch
      elseif layout == "left" or layout == "right" then
        local half = math.floor(width / 2)
        if layout == "right" then x, width = x + half, width - half else width = half end
      end
      if w.fullscreen ~= 0 then
        hl.dispatch(hl.dsp.window.fullscreen({ mode = w.fullscreen == 1 and "maximized" or "fullscreen", action = "unset", window = w }))
      end
      hl.dispatch(hl.dsp.window.float({ action = "on", window = w }))
      local bar = hl.plugin and hl.plugin.hyprbars and not wechat_frame(w) and not client_frame(w) and hl.get_config("plugin.hyprbars.bar_height") or 0
      if layout == "maximize" then
        hl.dispatch(hl.dsp.window.tag({tag="+macdesk-maximized", window=w}))
        sync_titlebar(w)
        bar = 0
      end
      hl.dispatch(hl.dsp.window.resize({ x = width, y = height - bar, relative = false, window = w }))
      hl.dispatch(hl.dsp.window.move({ x = x, y = y + bar, relative = false, window = w }))
    end
  end

  require("hypr.window-memory")(saved_layouts, macdesk_layout)

  bind("SUPER + ALT + L", "MacDesk: Left half", function() macdesk_layout("left")() end)
  bind("SUPER + ALT + R", "MacDesk: Right half", function() macdesk_layout("right")() end)
  bind("SUPER + ALT + C", "MacDesk: Center", function() macdesk_layout("center")() end)
  bind("ALT + SUPER + M", "MacDesk: Maximize or restore", function() macdesk_layout("maximize")() end)
  bind("ALT + SUPER + SHIFT + M", "MacDesk: Restore original layout", function() macdesk_layout("restore")() end)

  -- Native decorations and client-side titlebars request the compositor's maximized state.

  hl.on("window.fullscreen", function(w)
    if w.fullscreen ~= 1 then return end
    hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = w }))
    macdesk_layout("maximize")(w)
  end)
end

-- Application shortcuts. Use the local terminal on Linux.
if enabled("switcher") then
  bind("ALT + W", "WeChat", "gtk-launch wechat.desktop")
end
if enabled("ghostty") then
  bind("ALT + G", "Ghostty", "ghostty")
end
if enabled("translation") then
  bind("SUPER + CTRL + T", "Translate selected text", "~/.local/bin/selected-text-translate")
  hl.unbind("SUPER + SHIFT + CTRL + SPACE")
end

if enabled("translation") or enabled("ocr") then
  hl.window_rule({ name = "text-translator-float", match = { class = "^local\\.omarchy\\.TextTranslator$" }, float = true })
end
if enabled("ocr") then
  ctrlCommand("CTRL + T", "OCR and translate selected screen area", "~/.local/bin/selected-text-translate --ocr")
end

-- Command shortcuts. Folio receives Ctrl+Shift+C for Copy Path
-- through the existing OMacKey Shift+Super+C mapping.
if enabled("clipboard") then
  hl.layer_rule({match = {namespace = "^omarchy-clipboard$"}, blur = true, ignore_alpha = 0.55, no_anim = true})
  bind("SUPER + CTRL + C", "Clipboard history", { panel = "macdesk.clipboard" })
  bind("SUPER + ALT + V", "Paste as plain text", function() omackey.trigger("paste-plain") end)
end
if enabled("ai-chat") then
  bind("SUPER + CTRL + A", "AI chat", "omarchy-launch-or-focus-webapp 'chrome-chat.deepseek.com__-Default' https://chat.deepseek.com/")
end
if enabled("new-file") then
  bind("ALT + SUPER + N", "New file from template", "~/.local/bin/macdesk-new-file")
end

if enabled("switcher") then
  require("hypr.app-switcher")
end

local function neo_browser(w)
  if not w or not w.pid then return false end
  -- BrowserOS shares Chromium's class. Exclude installed web apps with their own classes.
  local class = (w.class or ""):lower()
  if class ~= "chromium-browser" and class ~= "browserclaw" and class ~= "" then return false end
  local file = io.open("/proc/" .. tostring(w.pid) .. "/comm", "r")
  if not file then return false end
  local name = file:read("*l")
  file:close()
  return name == "browserclaw"
end

if enabled("mac-shortcuts") then
  o.rebind("SUPER + ALT + F", "Extension shortcut in Chromium / Replace", function()
    local w = hl.get_active_window()
    local class = w and (w.class or ""):lower() or ""
    if neo_browser(w) or class:match("^google%-chrome") or class:match("^chromium") then
      omackey_send.tap("SUPER + ALT", "F")()
    else
      omackey.trigger("replace")
    end
  end)
  bind("SUPER + ALT + bracketleft", "Toggle browser sidebar / Fold code", function()
    local w = hl.get_active_window()
    if w and w.class == "ego-lite" then
      omackey_send.tap("CTRL + SHIFT", "L")()
    elseif neo_browser(w) then
      hl.exec_cmd("~/.local/bin/neo-toggle-tabs " .. w.address)
    else
      omackey.trigger("fold")
    end
  end)
  bind("ALT + TAB", "Next workspace", function() hl.dispatch(hl.dsp.focus({ workspace = "m+1" })) end)
  bind("ALT + SHIFT + TAB", "Previous workspace", function() hl.dispatch(hl.dsp.focus({ workspace = "m-1" })) end)
end

if enabled("copy-location") then
  -- Copy the selected path or the active tab's address while its app has focus.
  local tap = omackey_send.tap
  local path = tap("CTRL + SHIFT", "C")
  local url = omackey_send.seq(tap("CTRL", "L"), tap("CTRL", "C"), tap("", "Escape"))
  local actions = { folio = path, ["google-chrome"] = url, chromium = url, firefox = url }
  local current
  local function follow(window)
    local action = window and actions[window.class]
    if neo_browser(window) then action = url end
    if current == action then return end
    if current then hl.unbind(mapped("CTRL + C")) end
    current = action
    if action then
      hl.bind(mapped("CTRL + C"), guardCtrl(mapped("CTRL + C"), function() action() end), { description = "Copy path or current URL" })
    end
  end
  hl.on("window.active", follow)
  hl.on("config.reloaded", function() follow(hl.get_active_window()) end)
end

if enabled("mouse-gestures") then
  require("hypr.macdesk-gestures")
end
if enabled("kvm") then
  local switchGuard
  bind("SUPER + ALT + S", "Switch monitor and keyboard with Lan Mouse", function()
    if switchGuard then return end
    switchGuard = hl.timer(function() switchGuard = nil end, {timeout=1500, type="oneshot"})
    hl.exec_cmd([[if [ -x ~/.local/share/omarchy-kvm/lan-mouse ]; then ~/.local/share/omarchy-kvm/lan-mouse switch-input; elif [ -x ~/.local/lib/lan-mouse/lan-mouse ]; then ~/.local/lib/lan-mouse/lan-mouse switch-input; else case "${LC_ALL:-${LC_MESSAGES:-$LANG}}" in zh*) msg="请先完成双机配对";; *) msg="Pair both computers first";; esac; notify-send "LAN Mouse" "$msg"; fi]])
  end)
end
