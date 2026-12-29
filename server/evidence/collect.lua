-- Relevé d'empreintes à la poudre : début et fin du geste.
local config = require 'config.server'.prints
local Audit = require 'server.core.audit'
local Framework = require 'bridge.framework.esx'
local Gloves = require 'server.cleaner.gloves'
local Guard = require 'server.core.guard'
local Inventory = require 'bridge.inventory.ox'
local Markers = require 'server.core.markers'
local Prints = require 'server.traces.prints'
local Samples = require 'server.evidence.samples'
local Scenes = require 'server.staff.scenes'
local Sessions = require 'server.core.sessions'
local Store = require 'server.traces.store'
local Surface = require 'server.evidence.surface'

local FILM = 'print_film'

lib.callback.register('forensics:collect:start', function(source, target)
    local surface, origin, coords, key = Surface.resolve(source, target)
    if not surface then return nil, origin end

    local player, reason = Guard.check(source, 'collect_print', coords)
    if not player then return nil, reason end
    if not Inventory.has(source, FILM) then return nil, 'missing_film' end

    local best = 0
    for _, trace in ipairs(Prints.on(surface, config.surfaceRadius)) do
        best = math.max(best, Store.quality(trace))
    end

    local token, busy = Sessions.start(source, 'collect_print', key, {
        minMs = config.minGesture,
        data = { target = target, origin = origin }
    })
    if not token then return nil, busy end

    -- La poudre montre si des crêtes apparaissent, jamais combien d'empreintes il y a.
    return { token = token, level = Markers.readable(best) }
end)

lib.callback.register('forensics:collect:finish', function(source, token, score, caseRef)
    local session, result = Sessions.finish(source, 'collect_print', token, score)
    if not session then return nil, result end

    -- Le véhicule ou l'arme a pu partir pendant le geste.
    local surface, _, coords = Surface.resolve(source, session.data.target)
    if not surface then return nil, 'invalid_target' end

    local ped = GetPlayerPed(source)
    if #(GetEntityCoords(ped) - coords) > 6.0 then return nil, 'too_far' end

    local officer = Framework.getPlayer(source)
    if not officer or not Inventory.remove(source, FILM) then return nil, 'missing_film' end

    caseRef = Samples.cleanText(caseRef, 40)
    local seals, visited = {}, nil
    -- Une arme se relève n'importe où : elle ne dit rien du lieu.
    local here = surface.support ~= 'item' and Scenes.near(coords, GetPlayerRoutingBucket(source)) or nil

    for _, trace in ipairs(Prints.on(surface, config.surfaceRadius)) do
        local place = trace.payload and trace.payload.place
        local seal, scene = Samples.collect(trace, officer, {
            score = result,
            origin = place and (place:find('^place_') and locale(place) or place) or session.data.origin,
            contaminated = not Gloves.isWorn(source),
            caseRef = caseRef,
            scene = here
        })
        if seal then
            seals[#seals + 1] = seal
            visited = visited or scene
            Samples.give(source, seal)
        end
    end

    Scenes.work(visited, Sessions.seconds(session))
    Audit.log('collect_print', officer.citizenId, seals[1], { score = result, seals = #seals, origin = session.data.origin })
    return { seals = seals }
end)

lib.callback.register('forensics:collect:objects', function(source)
    local list = {}
    for _, item in ipairs(Inventory.matching(source, Surface.keepsPrints)) do
        list[#list + 1] = { slot = item.slot, name = item.name, label = item.metadata.label or item.label, serial = item.metadata.serial }
    end
    return list
end)

RegisterNetEvent('forensics:cancel', function()
    Sessions.cancel(source)
end)
