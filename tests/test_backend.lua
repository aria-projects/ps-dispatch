-- Runs server/main.lua against stand-ins for the game and a dispatch backend.
-- Run from the resource root: lua5.4 tests/test_backend.lua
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

local function load(options)
  options = options or {}
  local w = { events = {}, callbacks = {}, exported = {}, sent = {}, backend = {}, commands = {} }
  Config = {
    MaxCallList = 25, CallLifetime = 0, FilteredBroadcast = false, CallMerge = { Enabled = false },
    Hotspot = { Enabled = false }, CriticalCodes = { "officerdown" }, MinOffset = 20, MaxOffset = 30,
    Blips = { shooting = { radius = 40, offset = true } },
  }
  local backend = {}
  for _, name in ipairs({ "psNotify", "psSetAttached", "psComplete" }) do
    backend[name] = function(_, ...) w.backend[#w.backend + 1] = { name, ... } end
  end
  local function call() return { id = 3, codeName = "shooting", coords = { x = 0, y = 0, z = 0 }, jobs = { "leo" } } end
  backend.psList = function() return { call() } end
  backend.psLatest = function() return call() end
  exports = setmetatable({ core = backend }, { __call = function(_, name, fn) w.exported[name] = fn end })
  GetConvar = function(_, default) return options.backend or default end
  GetResourceState = function() return options.stopped and "stopped" or "started" end
  GetInvokingResource = function() return w.invoker end
  RegisterServerEvent = function(name, fn) w.events[name] = fn end
  RegisterNetEvent = RegisterServerEvent
  AddEventHandler = function(name, fn) w.events[name] = fn end
  TriggerClientEvent = function(event, target, payload) w.sent[#w.sent + 1] = { event = event, target = target, payload = payload } end
  CreateThread = function() end
  lib = {
    callback = { register = function(name, fn) w.callbacks[name] = fn end },
    addCommand = function(name, _, fn) w.commands[name] = fn end,
    table = { contains = function() return false end },
  }
  locale = function(k) return k end
  GetGameTimer = function() return 0 end
  dofile("server/main.lua")
  w.fire = function(name, src, ...)
    source = src
    w.events[name](...)
  end
  return w
end

local function alert(extra)
  local data = { codeName = "shooting", message = "Shots", jobs = { "leo" }, coords = { x = 1, y = 2, z = 3 } }
  for k, v in pairs(extra or {}) do data[k] = v end
  return data
end

test("no backend keeps upstream behaviour", function()
  local w = load()
  w.fire("ps-dispatch:server:notify", 7, alert())
  eq(#w.callbacks["ps-dispatch:callback:getCalls"](7), 1)
  eq(w.sent[1].event, "ps-dispatch:client:notify")
  eq(w.sent[1].target, -1)
end)

test("backend receives sanitised notify with source", function()
  local w = load({ backend = "core" })
  w.fire("ps-dispatch:server:notify", 7, alert({ message = string.rep("a", 500) }))
  eq(w.backend[1][1], "psNotify")
  eq(w.backend[1][2], 7)
  eq(#w.backend[1][3].message, 128)
  eq(#w.sent, 0)
  w.fire("ps-dispatch:server:notify", 7, { message = "" })
  eq(#w.backend, 1)
end)

test("critical codes keep their priority", function()
  local w = load({ backend = "core" })
  w.fire("ps-dispatch:server:notify", 7, alert({ codeName = "officerdown", priority = 2 }))
  eq(w.backend[1][3].priority, 0)
end)

test("attach ignores the client player table", function()
  local w = load({ backend = "core" })
  w.fire("ps-dispatch:server:attach", 7, 3, { citizenid = "SOMEONE" })
  w.fire("ps-dispatch:server:detach", 7, 3, { citizenid = "SOMEONE" })
  w.fire("ps-dispatch:server:clearCall", 7, 3)
  local a, d, c = w.backend[1], w.backend[2], w.backend[3]
  eq(a[1], "psSetAttached"); eq(a[2], 7); eq(a[3], 3); eq(a[4], true); eq(a[5], nil)
  eq(d[1], "psSetAttached"); eq(d[4], false); eq(d[5], nil)
  eq(c[1], "psComplete"); eq(c[2], 7); eq(c[3], 3)
end)

test("lists come from the backend with the offset applied", function()
  local w = load({ backend = "core" })
  local list = w.callbacks["ps-dispatch:callback:getCalls"](7)
  eq(list[1].id, 3)
  eq(list[1].coords, nil, "true coords stripped")
  assert(list[1].displayCoords)
  eq(w.callbacks["ps-dispatch:callback:getLatestDispatch"](7).coords, nil)
end)

test("missing backend sends nothing", function()
  local w = load({ backend = "core", stopped = true })
  w.fire("ps-dispatch:server:notify", 7, alert())
  eq(#w.sent, 0)
  eq(#w.backend, 0)
  eq(#w.callbacks["ps-dispatch:callback:getCalls"](7), 0)
  eq(w.callbacks["ps-dispatch:callback:getLatestDispatch"](7), nil)
end)

test("Deliver applies the blip offset and strips true coords", function()
  local w = load({ backend = "core" })
  w.invoker = "core"
  w.exported.Deliver({ 4, 5 }, "notify", { id = 3, codeName = "shooting", coords = { x = 0, y = 0, z = 0 } })
  eq(#w.sent, 2)
  eq(w.sent[1].event, "ps-dispatch:client:notify")
  eq(w.sent[1].target, 4)
  eq(w.sent[1].payload.coords, nil)
  assert(w.sent[1].payload.displayCoords)
  w.exported.Deliver({ 4 }, "callCleared", 3)
  eq(w.sent[3].event, "ps-dispatch:client:callCleared")
  eq(w.sent[3].payload, 3)
end)

test("Deliver is only for the backend", function()
  local w = load({ backend = "core" })
  w.invoker = "other"
  w.exported.Deliver({ 4 }, "callCleared", 3)
  w.invoker = "core"
  w.exported.Deliver({ 4 }, "nonsense", 3)
  eq(#w.sent, 0)
end)

test("targeted alerts do not collide with backend ids", function()
  local w = load({ backend = "core" })
  w.exported.SendTargetedAlert({ 4 }, { message = "Check", addToList = true })
  assert(w.sent[1].payload.id < 0)
  eq(w.sent[1].payload.listed, nil)
end)

test("notes, stats and incident handlers are off with a backend", function()
  local w = load({ backend = "core" })
  w.fire("ps-dispatch:server:setCallNote", 7, 3, "note")
  eq(#w.sent, 0)
  eq(w.callbacks["ps-dispatch:callback:getStats"](7), nil)
  Config.MajorIncident = {}
  exports["qb-core"] = { GetCoreObject = function()
    return { Functions = { GetPlayer = function() return { PlayerData = { job = { name = "police", grade = { level = 9 } } } } end } }
  end }
  Config.MajorIncident = { Grades = { police = 1 } }
  dofile("server/incidents.lua")
  eq(w.callbacks["ps-dispatch:callback:mayDeclareIncident"](7), false)
end)

test("the backend can reset clients", function()
  local w = load({ backend = "core" })
  w.invoker = "core"
  w.exported.Deliver({ -1 }, "reset", true)
  eq(w.sent[1].event, "ps-dispatch:client:reset")
  eq(w.sent[1].target, -1)
end)

test("client requests to the backend are rate limited", function()
  local w = load({ backend = "core" })
  local lists = 0
  for _ = 1, 100 do
    w.fire("ps-dispatch:server:attach", 7, 3)
    if #w.callbacks["ps-dispatch:callback:getCalls"](7) > 0 then lists = lists + 1 end
  end
  eq(#w.backend, 20)
  eq(lists, 20)
  w.fire("ps-dispatch:server:attach", 8, 3)
  eq(#w.backend, 21, "another player is not affected")
end)

test("test helpers ship switched off", function()
  local file = assert(io.open("shared/config.lua", "r"))
  local text = file:read("a")
  file:close()
  assert(text:find("\nConfig.Debug = false"), "Config.Debug")
  assert(text:find("\nConfig.TestCommand = false"), "Config.TestCommand")
end)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
