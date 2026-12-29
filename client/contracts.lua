-- Contrats de nettoyage, côté client et côté équipe. Le serveur choisit l'écran selon le métier.
local config = require 'config.client'
local Nui = require 'client.nui'

local function ask(name, ...)
    return lib.callback.await('forensics:contracts:' .. name, false, ...)
end

local function streetAt(point)
    return GetStreetNameFromHashKey(GetStreetNameAtCoord(point.x, point.y, point.z))
end

local function openContracts()
    if Nui.isOpen() or IsEntityDead(cache.ped) or LocalPlayer.state.isHandcuffed then return end
    local state, reason = ask('state')
    if not state then return Nui.refuse(reason) end
    state.street = streetAt(GetEntityCoords(cache.ped))

    Nui.open('contracts', state, {
        onEvent = {
            state = function() return ask('state') end,
            create = function(form)
                if type(form) ~= 'table' then return end
                local at = GetEntityCoords(cache.ped)
                local coords
                if form.waypoint then
                    local blip = GetFirstBlipInfoId(8)
                    if not DoesBlipExist(blip) then return nil, 'no_waypoint' end
                    at = GetBlipInfoIdCoord(blip)
                    coords = vec3(at.x, at.y, at.z)
                end
                return ask('create', { coords = coords, street = streetAt(at), details = form.details, price = form.price })
            end,
            propose = function(id, price) return ask('propose', id, price) end,
            accept = function(id, price) return ask('accept', id, price) end,
            cancel = function(id) return ask('cancel', id) end,
            join = function(id, role) return ask('join', id, role) end,
            leave = function(id) return ask('leave', id) end,
            finish = function(id) return ask('finish', id) end,
            route = function(at)
                SetNewWaypoint(at.x + 0.0, at.y + 0.0)
                return true
            end
        }
    })
end

RegisterNetEvent('forensics:contracts', function()
    if Nui.isOpen('contracts') then Nui.send('refresh') end
end)

RegisterCommand(config.contractCommand, openContracts, false)
TriggerEvent('chat:addSuggestion', '/' .. config.contractCommand, locale('contract_command'))

-- Pour une application de téléphone : exports.forensics:openContracts()
exports('openContracts', openContracts)
