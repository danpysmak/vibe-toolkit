-- Plays Hammerspoon starting up, for test/install-test.sh: runs ~/.hammerspoon/init.lua on the
-- strict fake Hammerspoon, with hs.settings stored where the fake `defaults` reads them.
-- Usage: lua test/run-hub.lua <~/.hammerspoon> <settings dir>   (FAKE_AX=0: no Accessibility)
local configdir, settingsDir = arg[1], arg[2]
local REPO = arg[0]:match("^(.*)/test/[^/]+$") or "."
local stub = dofile(REPO .. "/test/hs-stub.lua")
-- The real clock, as on a Mac: tools that keep a date (Typing Nag's count) compare it with today.
local hs, sim = stub.new({ configdir = configdir, settingsDir = settingsDir, ax = os.getenv("FAKE_AX") ~= "0", start = os.time() })
local ok, err = pcall(dofile, configdir .. "/init.lua")
if not ok then print("init.lua failed: " .. tostring(err)) end
local titles = {}
for _, m in ipairs(sim.live()) do
  local items = sim.open(m)  -- every menu must build, and pass the stub's checks
  titles[#titles + 1] = m.autosaveName or "?"
end
print(("hammerspoon: menuIcon=%s autoLaunch=%s icons=%s"):format(tostring(sim.menuIcon), tostring(sim.autoLaunch), table.concat(titles, ",")))
