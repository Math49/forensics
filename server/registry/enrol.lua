-- Recensement au terminal et lecteur portable.
local Audit = require 'server.core.audit'
local Framework = require 'bridge.framework.esx'
local Guard = require 'server.core.guard'
local Medical = require 'bridge.medical.esx'
local People = require 'server.registry.people'
local Registry = require 'server.registry.registry'
local Sessions = require 'server.core.sessions'
local Stations = require 'server.registry.stations'

---Accord de la personne, sauf si elle est menottée
local function consents(target, officer, text)
    if Medical.isHandcuffed(target) then return true end
    return not Medical.isDead(target) and People.consents(target, officer, text)
end

---Terminal : étape 1, l'accord. Étape 2, la photo et l'enregistrement.
lib.callback.register('forensics:registry:start', function(source, stationId, target)
    local station = Stations.get(stationId, 'registry')
    if not station then return nil, 'invalid_target' end

    local officer, reason = Guard.check(source, 'registry', station.coords)
    if not officer then return nil, reason end
    if not People.areClose(source, target) then return nil, 'nobody_near' end

    local person = Framework.getPlayer(target)
    if not person then return nil, 'nobody_near' end
    if Sessions.isLocked('person:' .. person.citizenId) then return nil, 'busy' end

    if not consents(target, officer, 'consent_registry') then return nil, 'refused' end
    if not People.areClose(source, target) then return nil, 'nobody_near' end

    local token, busy = Sessions.start(source, 'registry', 'person:' .. person.citizenId, {
        minMs = 1500, data = { target = target, citizenId = person.citizenId }
    })
    if not token then return nil, busy end
    return { token = token, target = target }
end)

lib.callback.register('forensics:registry:finish', function(source, token, photo)
    local session, reason = Sessions.finish(source, 'registry', token, 1)
    if not session then return nil, reason end

    local target = session.data.target
    local officer, person = Framework.getPlayer(source), Framework.getPlayer(target)
    if not officer or not person or person.citizenId ~= session.data.citizenId or not People.areClose(source, target) then
        return nil, 'nobody_near'
    end

    photo = People.cleanPhoto(photo)

    Registry.save('print', person, officer.citizenId, photo)
    Audit.log('registry_add', officer.citizenId, person.citizenId, { name = person.name, photo = photo ~= nil })
    Framework.notify(target, 'inform', locale('registry_done_target'))
    return Registry.card(Registry.get('print', person.citizenId))
end)

---Recherche par nom au terminal
lib.callback.register('forensics:registry:search', function(source, stationId, text)
    local station = Stations.get(stationId, 'registry')
    if not station then return nil, 'invalid_target' end
    local officer, reason = Guard.check(source, 'registry', station.coords)
    if not officer then return nil, reason end

    text = type(text) == 'string' and text:lower():sub(1, 60) or ''
    if #text < 2 then return {} end

    local found = {}
    for _, person in ipairs(Registry.list('print')) do
        if person.name:lower():find(text, 1, true) then
            found[#found + 1] = Registry.card(person)
        end
    end
    table.sort(found, function(a, b) return a.name < b.name end)
    return table.move(found, 1, math.min(#found, 12), 1, {})
end)

lib.callback.register('forensics:registry:remove', function(source, stationId, cardId)
    local station = Stations.get(stationId, 'registry')
    if not station then return nil, 'invalid_target' end
    local officer, reason = Guard.check(source, 'registry_remove', station.coords)
    if not officer then return nil, reason end
    local citizenId = Registry.revoke('print', cardId)
    if not citizenId then return nil, 'invalid_target' end

    Audit.log('registry_remove', officer.citizenId, citizenId)
    return true
end)

---Lecteur portable : lecture complète, sans enregistrer personne
lib.callback.register('forensics:scanner', function(source, target)
    if not People.areClose(source, target) then return nil, 'nobody_near' end
    local officer, reason = Guard.check(source, 'scanner', GetEntityCoords(GetPlayerPed(target)))
    if not officer then return nil, reason end

    local person = Framework.getPlayer(target)
    if not person then return nil, 'nobody_near' end
    if not consents(target, officer, 'consent_scanner') then return nil, 'refused' end
    if not People.areClose(source, target) then return nil, 'nobody_near' end

    local known = Registry.get('print', person.citizenId)
    Audit.log('scanner', officer.citizenId, person.citizenId, { known = known ~= nil })
    return known and Registry.card(known) or false
end)
