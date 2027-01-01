-- aria: with an external backend, a downed player cannot open the dispatch menu.
-- An admin who is monitoring still can: monitoring never lets them take a call.
local STATE = 'qbx_medical:deathState'
local monitoring = false

local function isDown(state) return state == 2 or state == 3 end -- last stand, dead
local function blockable() return not monitoring and GetConvar('ps_dispatch:backend', '') ~= '' end

function DispatchBlockedWhileDown()
    return blockable() and isDown(LocalPlayer.state[STATE])
end

RegisterNetEvent('ps-dispatch:client:monitor', function(on) monitoring = on == true end)
RegisterNetEvent('ps-dispatch:client:reset', function() monitoring = false end)

-- A menu that is already open closes as the player goes down
AddStateBagChangeHandler(STATE, nil, function(bagName, _, value)
    if not blockable() or not isDown(value) or GetPlayerFromStateBagName(bagName) ~= PlayerId() then return end
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'setVisible', data = false })
end)
