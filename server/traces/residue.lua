-- Résidus de tir sur les mains. Le test dit seulement si la personne a tiré récemment.
local config = require 'config.server'.residue
local Audit = require 'server.core.audit'
local Framework = require 'bridge.framework.esx'
local Guard = require 'server.core.guard'
local Inventory = require 'bridge.inventory.ox'
local Medical = require 'bridge.medical.esx'
local People = require 'server.registry.people'
local Sessions = require 'server.core.sessions'
local Shots = require 'server.traces.shots'

local Residue = {}

local lastShot = {}   -- personnage = heure du dernier tir : survit à une déconnexion

function Residue.mark(citizenId, at)
    lastShot[citizenId] = at or os.time()
end

function Residue.isPositive(citizenId)
    local at = lastShot[citizenId]
    return at ~= nil and os.time() - at < config.minutes * 60
end

function Residue.wash(citizenId)
    lastShot[citizenId] = nil
end

local function areClose(source, target)
    return People.areClose(source, target)
        and #(GetEntityCoords(GetPlayerPed(source)) - GetEntityCoords(GetPlayerPed(target))) <= config.distance
end

lib.callback.register('forensics:gsr:start', function(source, target)
    if not areClose(source, target) then return nil, 'nobody_near' end
    local officer, reason = Guard.check(source, 'residue', GetEntityCoords(GetPlayerPed(target)))
    if not officer then return nil, reason end

    local person = Framework.getPlayer(target)
    if not person then return nil, 'nobody_near' end
    if Sessions.isLocked('person:' .. person.citizenId) then return nil, 'busy' end
    if not Medical.isHandcuffed(target) and (Medical.isDead(target) or not People.consents(target, officer, 'consent_residue')) then
        return nil, 'refused'
    end
    if not areClose(source, target) then return nil, 'nobody_near' end

    local token, busy = Sessions.start(source, 'residue', 'person:' .. person.citizenId, {
        minMs = config.minGesture, data = { target = target, citizenId = person.citizenId }
    })
    if not token then return nil, busy end
    return { token = token }
end)

lib.callback.register('forensics:gsr:finish', function(source, token)
    local session, reason = Sessions.finish(source, 'residue', token, 1)
    if not session then return nil, reason end

    local officer, person = Framework.getPlayer(source), Framework.getPlayer(session.data.target)
    if not officer or not person or person.citizenId ~= session.data.citizenId or not areClose(source, session.data.target) then
        return nil, 'nobody_near'
    end
    if not Inventory.remove(source, 'gsr_kit') then return nil, 'missing_item' end

    local positive = Residue.isPositive(person.citizenId)
    Audit.log('residue_test', officer.citizenId, person.citizenId, { positive = positive })
    return { positive = positive }
end)

-- Se laver les mains prend quelques secondes, les mains libres.
lib.callback.register('forensics:wash:start', function(source)
    local player = Framework.getPlayer(source)
    if not player or Medical.isDead(source) or Medical.isHandcuffed(source) then return nil, 'invalid_target' end
    return Sessions.start(source, 'wash', 'person:' .. player.citizenId, { minMs = config.washSeconds * 1000 - 500 })
end)

lib.callback.register('forensics:wash:finish', function(source, token)
    local session, reason = Sessions.finish(source, 'wash', token, 1)
    if not session then return nil, reason end
    local player = Framework.getPlayer(source)
    if not player or Medical.isHandcuffed(source) then return nil, 'invalid_target' end

    Residue.wash(player.citizenId)
    Audit.log('hands_washed', player.citizenId)
    return true
end)

function Residue.start()
    Shots.onFired(function(source, gun)
        if not config.ammo[gun.ammoName] then return end
        local player = Framework.getPlayer(source)
        if player then Residue.mark(player.citizenId) end
    end)
end

return Residue
