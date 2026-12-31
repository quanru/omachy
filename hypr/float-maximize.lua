-- Hyprland accumulates suppress_event at map time. Defer only Omarchy's
-- blanket rule until the floating workspace rules have tagged new windows.
local M = {}
local original, deferred

function M.before()
  if not require("hypr.setup-modules").enabled("layout") then return end
  require("default.hypr.helpers")
  original = o.window
  o.window = function(match, rules)
    if match == ".*" and rules.suppress_event == "maximize" and
       next(rules) == "suppress_event" and not next(rules, "suppress_event") then
      deferred = true
      return
    end
    return original(match, rules)
  end
end

function M.after()
  if original then o.window = original end
end

function M.finish()
  if not deferred then return end
  -- Suppression is cumulative and fixed before window.open. Use the mode's
  -- normal-window tag here, not an app list or the later decoration decision.
  -- Browsers can echo a maximize request when leaving video fullscreen.
  o.window({ tag = "negative:omarchy-mode-opened" }, { suppress_event = "maximize" })
  o.window({ xwayland = true }, { suppress_event = "maximize" })
  o.window("^(" .. o.chromium_browsers .. "|chrome-.*|chromium-.*|ego-lite|browseros-neo)$",
           { suppress_event = "maximize" })
end

return M
