-- __NAME__: <what it does, in one line>.
-- A Vibe Toolkit tool: the hub loads it, turns it on and off, and shows its menu.
-- Your settings go in ~/.hammerspoon/vibe-toolkit/config/__ID__.lua (menu → Edit Settings…).
local ctx = ...  -- from the hub: id, name, version, dir (this folder), config (your settings), refresh()
local cfg = {
  -- option = default,  -- what it does
}
for k, v in pairs(ctx.config or {}) do cfg[k] = v end

local KEY = "__ID__."  -- prefix for anything kept in hs.settings (must match settings= in tool.conf)
local M = {}

-- Create watchers, hotkeys and timers here, but don't start them: the hub calls start().

-- ---------- what the hub calls ----------
function M.start()  -- on: at load, after Resume, Turn On
end

function M.stop()   -- off: Pause, Turn Off, uninstall. Must undo everything start() did.
end

function M.status() -- optional: grey line(s) at the top of its menu
  return { "Ready" }
end

-- function M.badge() return "3" end  -- optional: text drawn next to its icon when it's pinned
-- function M.menu() return { { title = "Option", fn = function() end } } end  -- optional: its own items

return M
