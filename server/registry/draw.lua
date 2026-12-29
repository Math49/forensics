-- Prise de sang : accord du patient, geste du soignant, puis un tube à enregistrer au labo du SAMD.
local config = require 'config.server'
local Audit = require 'server.core.audit'
local Framework = require 'bridge.framework.esx'
local Guard = require 'server.core.guard'
local Inventory = require 'bridge.inventory.ox'
local Medical = require 'bridge.medical.esx'
local People = require 'server.registry.people'
local Sessions = require 'server.core.sessions'

lib.callback.register('forensics:draw:start', function(source, target)
    if not People.areClose(source, target) then return nil, 'nobody_near' end
    local medic, reason = Guard.check(source, 'blood_draw', GetEntityCoords(GetPlayerPed(target)))
    if not medic then return nil, reason end

    local patient = Framework.getPlayer(target)
    if not patient then return nil, 'nobody_near' end
    local key = 'person:' .. patient.citizenId
    if Sessions.isLocked(key) then return nil, 'busy' end

    -- Contrairement à la police, le SAMD demande toujours l'accord, même à une personne menottée.
    if Medical.isDead(target) or not People.consents(target, medic, 'consent_draw') then return nil, 'refused' end
    if not People.areClose(source, target) then return nil, 'nobody_near' end

    local token, busy = Sessions.start(source, 'blood_draw', key, {
        minMs = config.samd.minGesture, data = { target = target, citizenId = patient.citizenId }
    })
    if not token then return nil, busy end
    TriggerClientEvent('forensics:draw:patient', target, source)
    return { token = token }
end)

lib.callback.register('forensics:draw:finish', function(source, token, photo)
    local session, reason = Sessions.finish(source, 'blood_draw', token, 1)
    if not session then return nil, reason end

    local target = session.data.target
    TriggerClientEvent('forensics:draw:patient', target, false)

    local medic, patient = Framework.getPlayer(source), Framework.getPlayer(target)
    if not medic or not patient or patient.citizenId ~= session.data.citizenId or not People.areClose(source, target) then
        return nil, 'nobody_near'
    end
    if not Inventory.remove(source, 'blood_kit') then return nil, 'missing_item' end

    local id = MySQL.insert.await('INSERT INTO forensic_tubes (citizen_id, person, medic, medic_name) VALUES (?, ?, ?, ?)', {
        patient.citizenId, json.encode({
            name = patient.name, birthdate = patient.birthdate, height = patient.height, phone = patient.phone, photo = People.cleanPhoto(photo)
        }), medic.citizenId, medic.name
    })
    local number = ('TB-%s-%06d'):format(os.date('%Y'), id)
    MySQL.update.await('UPDATE forensic_tubes SET tube_number = ? WHERE id = ?', { number, id })

    Inventory.addOrDrop(source, 'blood_tube', { tube = number, description = number })
    Audit.log('blood_draw', medic.citizenId, patient.citizenId, { tube = number })
    return { tube = number }
end)

-- Le patient retire son bras. Le geste s'arrête s'il le concernait bien.
RegisterNetEvent('forensics:draw:leave', function(medic)
    local session = type(medic) == 'number' and Sessions.current(medic)
    if session and session.action == 'blood_draw' and session.data.target == source then
        Sessions.cancel(medic)
        TriggerClientEvent('forensics:draw:left', medic)
    end
end)

RegisterNetEvent('forensics:draw:stop', function(target)
    -- Le soignant arrête : le patient est libéré, seulement si un geste est bien en cours avec lui.
    local session = Sessions.current(source)
    if session and session.action == 'blood_draw' and session.data.target == target then
        TriggerClientEvent('forensics:draw:patient', target, false)
        Sessions.cancel(source)
    end
end)
