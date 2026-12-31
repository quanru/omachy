-- Ctrl+Space in bindings.lua switches languages. Reserve Ctrl+Alt+Space for dictation.
do
  local ok, rows = pcall(require, "hypr.omackey.relocations")
  if ok then
    for _, row in ipairs(rows) do
      if row.from == "SUPER + I" and row.to == "CTRL + ALT + SPACE" then row.drop = true end
    end
  end
end

-- Load the dictation provider after OMacKey collects the system shortcuts.
-- Its non-consuming Alt+Space listener accompanies Omarchy's dictation action.
local dictation_backend = "default.hypr.dictation-backend"
package.loaded[dictation_backend] = true
-- >>> OMacKey pre (managed by OMacKey install.sh)
do local ok, loader = pcall(require, "hypr.omackey.load"); if ok then loader.pre() end end
-- <<< OMacKey pre
require("default.hypr.omarchy")
-- >>> OMacKey (managed by OMacKey install.sh)
do local ok, loader = pcall(require, "hypr.omackey.load"); if ok then loader.init() end end
-- <<< OMacKey

-- Put your personal overrides in these files. They're loaded after Omarchy's
-- defaults so package updates can improve the defaults without rewriting your
-- ~/.config/hypr files.
package.loaded[dictation_backend] = nil
require(dictation_backend)
