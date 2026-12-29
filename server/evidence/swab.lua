-- Prélèvement d'une tache de sang au coton-tige.
local config = require 'config.server'.blood
local Audit = require 'server.core.audit'
local Framework = require 'bridge.framework.esx'
local Gloves = require 'server.cleaner.gloves'
local Guard = require 'server.core.guard'
local Inventory = require 'bridge.inventory.ox'
local Samples = require 'server.evidence.samples'
local Scenes = require 'server.staff.scenes'
local Sessions = require 'server.core.sessions'
local Store = require 'server.traces.store'
local Surface = require 'server.evidence.surface'
local Uv = require 'server.evidence.uv'

local SWAB = 'blood_swab'

lib.callback.register('forensics:swab:start', function(source, traceId)
    local trace = type(traceId) == 'string' and Store.get(traceId)
    if not trace or trace.kind ~= 'blood' or not Uv.isOn(source) then return nil, 'invalid_target' end

    local coords, blocked = Surface.locate(source, trace)
    if blocked then return nil, blocked end
    local player, reason = Guard.check(source, 'collect_blood', coords)
    if not player then return nil, reason end

    local token, busy = Sessions.start(source, 'collect_blood', 'trace:' .. traceId, { minMs = config.minGesture, data = { id = traceId } })
    if not token then return nil, busy end
    return { token = token }
end)

lib.callback.register('forensics:swab:finish', function(source, token, score, caseRef, street)
    local session, result = Sessions.finish(source, 'collect_blood', token, score)
    if not session then return nil, result end

    local trace = Store.get(session.data.id)
    local coords = trace and Surface.locate(source, trace)
    if not coords then return nil, 'invalid_target' end
    if #(GetEntityCoords(GetPlayerPed(source)) - coords) > 6.0 then return nil, 'too_far' end

    local officer = Framework.getPlayer(source)
    if not officer or not Inventory.remove(source, SWAB) then return nil, 'missing_item' end

    -- La rue est une indication donnée par l'agent, comme le numéro de dossier.
    street = Samples.cleanText(street, 60)
    local origin = trace.support == 'vehicle' and locale('origin_vehicle', trace.support_ref, locale('zone_' .. trace.zone))
        or street and locale('origin_ground_street', street) or locale('origin_ground')

    local seal, scene = Samples.collect(trace, officer, {
        score = result, origin = origin, contaminated = not Gloves.isWorn(source), caseRef = Samples.cleanText(caseRef, 40),
        scene = Scenes.near(coords, GetPlayerRoutingBucket(source))
    })
    if not seal then return nil, 'invalid_target' end
    Scenes.work(scene, Sessions.seconds(session))

    Samples.give(source, seal)
    Audit.log('collect_blood', officer.citizenId, seal, { score = result, origin = origin })
    return { seals = { seal } }
end)
