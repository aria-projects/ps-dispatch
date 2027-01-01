-- Runs client/down.lua against stand-ins for the game.
-- Run from the resource root: lua5.4 tests/test_down.lua
local passed, failed = 0, 0
local function test(name, fn)
  local ok, err = pcall(fn)
  if ok then
    passed = passed + 1
  else
    failed = failed + 1
    print("FAIL: " .. name .. "\n  " .. tostring(err))
  end
end
local function eq(actual, expected, msg)
  if actual ~= expected then
    error((msg or "eq") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
  end
end

local function load(backend)
  local world = { nui = {}, focus = {} }
  GetConvar = function() return backend end
  LocalPlayer = { state = {} }
  PlayerId = function() return 7 end
  GetPlayerFromStateBagName = function(bag) return tonumber(bag:match("%d+")) end
  AddStateBagChangeHandler = function(_, _, fn) world.changed = fn end
  RegisterNetEvent = function(name, fn) world[name] = fn end
  SendNUIMessage = function(m) world.nui[#world.nui + 1] = m end
  SetNuiFocus = function(a, b) world.focus[#world.focus + 1] = { a, b } end
  AddEventHandler = function(name, fn) world[name] = fn end
  Config = { DefaultAlerts = { PlayerDowned = true, Shooting = true } }
  world.alerts = {}
  exports = { ["ps-dispatch"] = {
    OfficerDown = function() world.alerts[#world.alerts + 1] = "officer" end,
    EmsDown = function() world.alerts[#world.alerts + 1] = "ems" end,
  } }
  dofile("client/down.lua")
  return world
end

test("a downed player cannot open the menu", function()
  load("aria_dispatch")
  for state, blocked in pairs({ [1] = false, [2] = true, [3] = true }) do
    LocalPlayer.state["qbx_medical:deathState"] = state
    eq(DispatchBlockedWhileDown(), blocked, "state " .. state)
  end
end)

test("without a backend nothing changes", function()
  local w = load("")
  LocalPlayer.state["qbx_medical:deathState"] = 3
  eq(DispatchBlockedWhileDown(), false)
  w.changed("player:7", "qbx_medical:deathState", 3)
  eq(#w.nui, 0)
end)

test("going down closes an open menu, and only your own going down does", function()
  local w = load("aria_dispatch")
  w.changed("player:8", "qbx_medical:deathState", 3)
  eq(#w.nui, 0, "someone else")
  w.changed("player:7", "qbx_medical:deathState", 1)
  eq(#w.nui, 0, "on their feet")
  w.changed("player:7", "qbx_medical:deathState", 2)
  eq(w.nui[1].action, "setVisible")
  eq(w.nui[1].data, false)
  eq(w.focus[1][1], false)
end)

test("an admin who is monitoring can still look while downed", function()
  local w = load("aria_dispatch")
  LocalPlayer.state["qbx_medical:deathState"] = 3
  w["ps-dispatch:client:monitor"](true)
  eq(DispatchBlockedWhileDown(), false)
  w.changed("player:7", "qbx_medical:deathState", 3)
  eq(#w.nui, 0, "stays open")
  w["ps-dispatch:client:monitor"](false)
  eq(DispatchBlockedWhileDown(), true)
  w["ps-dispatch:client:monitor"](true)
  w["ps-dispatch:client:reset"]()
  eq(DispatchBlockedWhileDown(), true, "the backend restarted")
end)

-- The game event upstream relies on stops reaching us after the first down (seen on Enhanced)
test("going into last stand raises the alert for your job, every time", function()
  local w = load("aria_dispatch")
  for job, expected in pairs({ leo = "officer", ems = "ems" }) do
    PlayerData = { job = { type = job } }
    w.alerts = {}
    w["qbx_medical:client:onPlayerLaststand"]()
    w["qbx_medical:client:onPlayerLaststand"]()
    eq(#w.alerts, 2, job)
    eq(w.alerts[1], expected)
  end
  eq(Config.DefaultAlerts.PlayerDowned, false, "upstream does not raise it a second time")
  eq(Config.DefaultAlerts.Shooting, true)
end)

test("a civilian, or no character yet, raises nothing", function()
  local w = load("aria_dispatch")
  PlayerData = { job = { type = "none" } }
  w["qbx_medical:client:onPlayerLaststand"]()
  PlayerData = {}
  w["qbx_medical:client:onPlayerLaststand"]()
  eq(#w.alerts, 0)
end)

test("without a backend upstream keeps raising its own alert", function()
  local w = load("")
  eq(w["qbx_medical:client:onPlayerLaststand"], nil)
  eq(Config.DefaultAlerts.PlayerDowned, true)
end)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
