-- aria: with an external backend, a downed player cannot open the dispatch menu.
local STATE = 'qbx_medical:deathState'

local function isDown(state) return state == 2 or state == 3 end -- last stand, dead
local function hasBackend() return GetConvar('ps_dispatch:backend', '') ~= '' end

function DispatchBlockedWhileDown()
    return hasBackend() and isDown(LocalPlayer.state[STATE])
end

-- A menu that is already open closes as the player goes down
AddStateBagChangeHandler(STATE, nil, function(bagName, _, value)
    if not hasBackend() or not isDown(value) or GetPlayerFromStateBagName(bagName) ~= PlayerId() then return end
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'setVisible', data = false })
end)
