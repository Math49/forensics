-- Ramassage d'un lot : scellé pour un policier en service, une douille à la fois pour les autres.
local config = require 'config.server'.casings
local Audit = require 'server.core.audit'
local Casings = require 'server.traces.casings'
local Framework = require 'bridge.framework.esx'
local Guard = require 'server.core.guard'
local Medical = require 'bridge.medical.esx'
local Samples = require 'server.evidence.samples'
local Scenes = require 'server.staff.scenes'
local Sessions = require 'server.core.sessions'
local Store = require 'server.traces.store'

---@return table? trace, vector3? coords
local function find(source, id)
    local trace = type(id) == 'string' and Store.get(id)
    if not trace or trace.kind ~= 'casing' or trace.bucket ~= GetPlayerRoutingBucket(source) then return end
    if Medical.isDead(source) or Medical.isHandcuffed(source) then return end
    return trace, vec3(trace.x, trace.y, trace.z)
end

lib.callback.register('forensics:casing:start', function(source, id)
    local trace, coords = find(source, id)
    if not trace then return nil, 'invalid_target' end

    local officer, reason = Guard.check(source, 'collect_casing', coords)
    local seal = officer ~= nil
    if not seal then
        if reason ~= 'wrong_job' and reason ~= 'off_duty' then return nil, reason end
        local player, refused = Guard.check(source, 'pick_casing', coords)
        if not player then return nil, refused end
    end

    local token, busy = Sessions.start(source, seal and 'collect_casing' or 'pick_casing', 'trace:' .. id, {
        minMs = seal and config.minGesture or config.pickSeconds * 1000 - 200, data = { id = id }
    })
    if not token then return nil, busy end
    return { token = token, seal = seal, seconds = config.pickSeconds }
end)

lib.callback.register('forensics:casing:collect', function(source, token, caseRef, street)
    local session, reason = Sessions.finish(source, 'collect_casing', token, 1)
    if not session then return nil, reason end

    local trace, coords = find(source, session.data.id)
    if not trace then return nil, 'invalid_target' end
    local officer, refused = Guard.check(source, 'collect_casing', coords)
    if not officer then return nil, refused end

    street = Samples.cleanText(street, 60)
    local count = trace.payload.count
    local origin = locale(count > 1 and 'origin_casings' or 'origin_casing', count) .. (street and ', ' .. street or '')
    local seal, scene = Samples.collect(trace, officer, { score = 1, origin = origin, caseRef = Samples.cleanText(caseRef, 40) })
    if not seal then return nil, 'invalid_target' end

    Scenes.work(scene, Sessions.seconds(session))
    Samples.give(source, seal)
    Audit.log('collect_casing', officer.citizenId, seal, { count = count })
    return { seals = { seal } }
end)

---Le reste du lot n'est jamais annoncé : « more » dit seulement si le geste peut continuer.
lib.callback.register('forensics:casing:pick', function(source, token)
    local session, reason = Sessions.finish(source, 'pick_casing', token, 1)
    if not session then return nil, reason end

    local trace, coords = find(source, session.data.id)
    if not trace or #(GetEntityCoords(GetPlayerPed(source)) - coords) > 4.0 then return nil, 'too_far' end
    local ok, more = Casings.takeOne(trace.id)
    if not ok then return nil, 'invalid_target' end
    if not more then
        local player = Framework.getPlayer(source)
        Audit.log('casings_removed', player and player.citizenId, trace.id)
    end
    return { more = more }
end)
