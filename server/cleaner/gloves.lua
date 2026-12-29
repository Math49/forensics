-- Gants : un objet à enfiler, qui s'use en étant porté puis se déchire.
local config = require 'config.server'.gloves
local Framework = require 'bridge.framework.esx'
local Inventory = require 'bridge.inventory.ox'
local Random = require 'server.core.random'

local Gloves = {}

local worn = {}   -- source = { id, slot }

function Gloves.isWorn(source)
    return worn[source] ~= nil
end

local function takeOff(source)
    worn[source] = nil
    TriggerClientEvent('forensics:gloves', source, false)
end

---La paire portée peut changer de case, mais pas quitter l'inventaire.
local function findPair(source)
    for _, item in ipairs(Inventory.slots(source, config.item)) do
        if item.metadata.fid == worn[source].id then return item end
    end
end

function Gloves.toggle(source, slot)
    local id, item = Inventory.objectId(source, slot)
    if not id or item.name ~= config.item then return end

    if worn[source] then
        local same = worn[source].id == id
        takeOff(source)
        if same then return Framework.notify(source, 'inform', locale('gloves_off')) end
    end

    if (item.metadata.durability or 100) <= 0 then return end
    worn[source] = { id = id }
    TriggerClientEvent('forensics:gloves', source, true)
    Framework.notify(source, 'success', locale('gloves_on'))
end

function Gloves.start()
    local wear = 100 * config.interval / (config.minutes * 60)

    CreateThread(function()
        while true do
            Wait(config.interval * 1000)

            for source in pairs(worn) do
                local item = findPair(source)

                if not item then
                    takeOff(source)
                else
                    local left = (item.metadata.durability or 100) - wear

                    if left > 0.01 then
                        Inventory.setDurability(source, item.slot, left)
                    else
                        takeOff(source)
                        Inventory.remove(source, config.item, item.slot)
                        Framework.notify(source, 'error', locale('gloves_torn'))
                    end
                end
            end
        end
    end)
end

AddEventHandler('playerDropped', function()
    worn[source] = nil
end)

-- Appelé par ox_inventory quand un joueur utilise l'objet
exports('useGloves', function(event, _, inventory, slot)
    if event == 'usingItem' then
        Gloves.toggle(inventory.id, slot)
        return false
    end
end)

return Gloves
