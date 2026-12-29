-- Lampe UV : seul moyen de voir le sang et le résidu de javel. Le joueur reçoit un type, un éclat et une position, jamais un nom.
local config = require 'config.server'.uv
local Inventory = require 'bridge.inventory.ox'
local Store = require 'server.traces.store'
local Vehicles = require 'server.traces.vehicles'

local Uv = {}

local KINDS = { 'blood', 'chemical' }

local lit = {}   -- source = dernière liste envoyée

function Uv.isOn(source)
    return lit[source] ~= nil
end

---Éclat en 4 niveaux : assez pour repérer une trace faible, pas pour lire sa qualité
local function describe(trace, extra)
    local chemical = trace.kind == 'chemical'
    extra.id = trace.id
    extra.chemical = chemical or nil
    extra.glow = math.max(1, math.min(4, math.ceil((chemical and Store.left(trace) or Store.quality(trace)) / 25)))
    return extra
end

function Uv.visible(coords, bucket, vehicles)
    local list = {}
    for _, kind in ipairs(KINDS) do
        for _, trace in ipairs(Store.near(coords, config.range, bucket, kind)) do
            list[#list + 1] = describe(trace, { coords = vec3(trace.x, trace.y, trace.z) })
        end
    end
    for _, vehicle in ipairs(vehicles) do
        local info = Vehicles.info(vehicle)
        for _, kind in ipairs(info and KINDS or {}) do
            for _, trace in ipairs(Store.on('vehicle', info.ref, kind)) do
                list[#list + 1] = describe(trace, { vehicle = NetworkGetNetworkIdFromEntity(vehicle), zone = trace.zone })
            end
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

local function signature(list)
    local parts = {}
    for i, entry in ipairs(list) do parts[i] = entry.id .. entry.glow end
    return table.concat(parts, ',')
end

local function turnOff(source)
    if not lit[source] then return end
    lit[source] = nil
    TriggerClientEvent('forensics:uv', source, false)
end

local function update(source)
    local ped = GetPlayerPed(source)
    if ped == 0 or not Inventory.has(source, config.item) then return turnOff(source) end

    local list = Uv.visible(GetEntityCoords(ped), GetPlayerRoutingBucket(source), Vehicles.near(source, config.range))
    local now = signature(list)
    if lit[source] == now then return end
    lit[source] = now
    TriggerClientEvent('forensics:uv', source, list)
end

RegisterNetEvent('forensics:uv:set', function(on)
    local source = source
    if not on then return turnOff(source) end
    if lit[source] or not Inventory.has(source, config.item) then return end
    lit[source] = '-'
    update(source)
end)

function Uv.start()
    CreateThread(function()
        while true do
            Wait(config.interval)
            for source in pairs(lit) do update(source) end
        end
    end)
end

AddEventHandler('playerDropped', function()
    lit[source] = nil
end)

return Uv
