-- Simulator tests for __ID__.lua on the strict fake Hammerspoon (test/hs-stub.lua).
-- Run from the repo: lua tools/__ID__/test/test.lua
local DIR = arg[0]:match("^(.*)/test/[^/]+$") or "."
local stub = dofile(DIR .. "/../../test/hs-stub.lua")
local pass, fail = 0, 0
local function check(name, cond, detail)
  if cond then pass = pass + 1 else
    fail = fail + 1
    print("FAIL  " .. name .. (detail ~= nil and ("  →  " .. tostring(detail)) or ""))
  end
end

local hs, sim = stub.new()
local M = assert(loadfile(DIR .. "/__ID__.lua"))({ id = "__ID__", name = "__NAME__", version = "test",
  dir = DIR, config = {}, refresh = function() end, pauseUntil = function() end })
check("loads and returns start/stop", type(M.start) == "function" and type(M.stop) == "function")
M.start()
M.stop()

print(("__ID__: %d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
