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

-- Upstream raises "officer down" from CEventNetworkEntityDamage. After the first down of a
-- session that event reaches qbx_medical but no other resource (seen on Enhanced), so take
-- qbx_medical's own "now in last stand" instead. Civilians ask for EMS themselves.
if GetConvar('ps_dispatch:backend', '') ~= '' then
    Config.DefaultAlerts.PlayerDowned = false
    AddEventHandler('qbx_medical:client:onPlayerLaststand', function()
        local job = PlayerData and PlayerData.job and PlayerData.job.type
        if job == 'leo' then
            exports['ps-dispatch']:OfficerDown()
        elseif job == 'ems' then
            exports['ps-dispatch']:EmsDown()
        end
    end)
end

-- A menu that is already open closes as the player goes down
AddStateBagChangeHandler(STATE, nil, function(bagName, _, value)
    if not blockable() or not isDown(value) or GetPlayerFromStateBagName(bagName) ~= PlayerId() then return end
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'setVisible', data = false })
end)
