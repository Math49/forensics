-- Contrôles faits avant chaque action : métier, grade, service, objet, distance, fréquence.
local access = require 'config.server'.access
local Framework = require 'bridge.framework.esx'
local Inventory = require 'bridge.inventory.ox'

local Guard = {}

local lastUse = {}

---@param action string clé de config.access
---@param coords vector3? position de la cible
---@return ForensicPlayer? player, string? reason
function Guard.check(source, action, coords)
    local rule = access[action]
    if not rule then error(('action sans règle d\'accès : %s'):format(action)) end

    local player = Framework.getPlayer(source)
    if not player then return nil, 'not_loaded' end

    if rule.jobs then
        local minGrade = rule.jobs[player.job]
        if not minGrade or player.grade < minGrade then return nil, 'wrong_job' end
        if rule.duty and not player.onDuty then return nil, 'off_duty' end
    end

    if rule.item and not Inventory.has(source, rule.item) then return nil, 'missing_item' end

    if rule.distance then
        if not coords then return nil, 'too_far' end
        local ped = GetPlayerPed(source)
        if ped == 0 or #(GetEntityCoords(ped) - coords) > rule.distance then return nil, 'too_far' end
    end

    if rule.cooldown then
        local now = GetGameTimer()
        local uses = lastUse[source] or {}
        if uses[action] and now - uses[action] < rule.cooldown then return nil, 'too_fast' end
        uses[action] = now
        lastUse[source] = uses
    end

    return player
end

AddEventHandler('playerDropped', function()
    lastUse[source] = nil
end)

return Guard
