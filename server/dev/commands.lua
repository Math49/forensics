-- /forensics : outils du staff pour vérifier le socle en jeu.
local Audit = require 'server.core.audit'
local Clock = require 'server.core.clock'
local Framework = require 'bridge.framework.esx'
local Indicators = require 'server.staff.indicators'
local Markers = require 'server.core.markers'
local Profiles = require 'server.core.profiles'
local Stations = require 'server.registry.stations'
local Store = require 'server.traces.store'

local TEST_OWNER = 'test:console'

local function reply(source, text)
    if source == 0 then return print(text) end
    TriggerClientEvent('chat:addMessage', source, { args = { 'forensics', text } })
end

local function describe(trace)
    local quality = Store.quality(trace)
    return locale('trace_line', trace.id, trace.kind, quality, Markers.readable(quality))
end

local actions = {}

function actions.statut(source)
    local total, ground = Store.count()
    reply(source, locale('status', total, ground, locale(Clock.isRaining() and 'yes' or 'no')))
end

function actions.trace(source, value)
    value = tonumber(value)
    local owner, coords, bucket = TEST_OWNER, vec3(0.0, 0.0, 70.0), 0

    if source ~= 0 then
        local player = Framework.getPlayer(source)
        if not player then return end
        owner = player.citizenId
        coords = GetEntityCoords(GetPlayerPed(source))
        bucket = GetPlayerRoutingBucket(source)
    end

    Profiles.get(owner)
    local trace = Store.add({
        kind = 'blood',
        citizenId = owner,
        support = 'ground',
        coords = coords,
        bucket = bucket,
        quality = value or 90,
        clock = 'blood_outdoor',
        payload = { test = true }
    })
    Audit.log('test_trace', owner, trace.id, { quality = trace.initial_quality })
    reply(source, locale('trace_added', trace.id, Store.quality(trace)))
end

function actions.proches(source)
    local coords, bucket = vec3(0.0, 0.0, 70.0), 0
    if source ~= 0 then
        coords = GetEntityCoords(GetPlayerPed(source))
        bucket = GetPlayerRoutingBucket(source)
    end

    local found = Store.near(coords, 15.0, bucket)
    if #found == 0 then return reply(source, locale('none_near')) end
    for _, trace in ipairs(found) do reply(source, describe(trace)) end
end

function actions.effacer(source)
    local removed = Store.removeTests()
    Audit.log('test_cleared', source ~= 0 and Framework.getPlayer(source)?.citizenId or nil, nil, { count = removed })
    reply(source, locale('tests_removed', removed))
end

local REVEAL = 60   -- secondes pendant lesquelles le staff voit tous les postes

---/forensics placer labo, /forensics placer fichier : à taper devant le meuble
function actions.placer(source, value)
    if source == 0 then return reply(source, locale('in_game_only')) end
    local kind = Stations.KINDS[value]
    if not kind then return reply(source, locale('station_usage')) end

    local ped = GetPlayerPed(source)
    local id = Stations.add(kind, GetEntityCoords(ped), GetEntityHeading(ped))
    Audit.log('station_added', Framework.getPlayer(source)?.citizenId, tostring(id), { kind = kind })
    TriggerClientEvent('forensics:stations:reveal', source, REVEAL)
    reply(source, locale('station_added', value, REVEAL, locale('station_for_' .. kind)))
end

---/forensics postes : liste, et cercles visibles un moment quel que soit le métier
function actions.postes(source)
    if source == 0 then return reply(source, locale('in_game_only')) end
    local list = Stations.list(GetEntityCoords(GetPlayerPed(source)))
    if #list == 0 then return reply(source, locale('station_empty')) end

    TriggerClientEvent('forensics:stations:reveal', source, REVEAL)
    for i = 1, math.min(#list, 15) do
        reply(source, locale('station_line', locale('station_name_' .. list[i].kind), math.floor(list[i].away + 0.5)))
    end
end

function actions.retirer(source)
    if source == 0 then return reply(source, locale('in_game_only')) end
    local station = Stations.removeNearest(GetEntityCoords(GetPlayerPed(source)))
    reply(source, locale(station and 'station_removed' or 'station_none'))
end

function actions.journal(source, value)
    for _, row in ipairs(Audit.latest(math.max(1, math.min(50, math.floor(tonumber(value) or 10))))) do
        reply(source, ('%s | %s | %s | %s | %s'):format(row.at, row.action, row.actor or '-', row.target or '-', row.data or ''))
    end
end

---Tableau de bord en jeu, résumé dans la console du serveur
function actions.tableau(source)
    if source ~= 0 then return TriggerClientEvent('forensics:staff:open', source) end
    local data = Indicators.read(require 'config.server'.measure.days)
    for _, item in ipairs(data.list) do
        print(('%s : %s, cible %d à %d, %s (%d sur %d)'):format(locale('ui_ind_' .. item.key),
            item.value and ('%.1f'):format(item.value) or '-', item.min, item.max, locale('ui_state_' .. item.status), item.count, item.total))
    end
end

lib.addCommand('forensics', {
    help = locale('command_help'),
    restricted = 'group.admin',
    params = {
        { name = 'action', type = 'string', help = locale('command_action') },
        { name = 'valeur', type = 'string', help = locale('command_value'), optional = true }
    }
}, function(source, args)
    local action = actions[args.action]
    if not action then return reply(source, locale('unknown_action')) end
    action(source, args.valeur)
end)
