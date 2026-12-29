-- Zones d'un véhicule, occupants, et traces qui partent avec lui.
local config = require 'config.server'.vehicles
local Framework = require 'bridge.framework.esx'
local Store = require 'server.traces.store'

local Vehicles = {}

-- Par siège : ce qu'on touche assis, et la portière empruntée
Vehicles.SEATS = {
    [-1] = { cabin = 'wheel', door = 'door_dside_f' },
    [0] = { cabin = 'seat_pside_f', door = 'door_pside_f' },
    [1] = { cabin = 'seat_dside_r', door = 'door_dside_r' },
    [2] = { cabin = 'seat_pside_r', door = 'door_pside_r' }
}

local cabin = {}
local zones = { boot = true }
for _, seat in pairs(Vehicles.SEATS) do
    zones[seat.cabin], zones[seat.door], cabin[seat.cabin] = true, true, true
end

local known = {}      -- entité = { ref, owned } : garde la première plaque vue
local lastSeat = {}
local handlers = {}

function Vehicles.isZone(zone)
    return zones[zone] == true
end

function Vehicles.isCabin(zone)
    return cabin[zone] == true
end

---@return number? entité, seulement si c'est bien un véhicule
function Vehicles.fromNetId(netId)
    if type(netId) ~= 'number' then return end
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    if vehicle ~= 0 and DoesEntityExist(vehicle) and GetEntityType(vehicle) == 2 then return vehicle end
end

local function plate(vehicle)
    return (GetVehicleNumberPlateText(vehicle) or ''):match('^%s*(.-)%s*$')
end

---@return { ref: string, owned: boolean }?
function Vehicles.info(vehicle)
    if known[vehicle] then return known[vehicle] end
    local ref = plate(vehicle)
    if ref == '' then return end

    local owned = Framework.isVehicleOwned(ref)
    known[vehicle] = known[vehicle] or { ref = ref, owned = owned }
    return known[vehicle]
end

---Surface à empreintes d'un véhicule
function Vehicles.surface(vehicle, zone)
    local info = Vehicles.info(vehicle)
    if not info then return end
    return {
        support = 'vehicle', ref = info.ref, zone = zone,
        clock = cabin[zone] and 'print_object' or 'print_bodywork', temporary = not info.owned or nil
    }
end

---@return number? vehicle, number? seat
function Vehicles.seatOf(source)
    local ped = GetPlayerPed(source)
    local vehicle = ped ~= 0 and GetVehiclePedIsIn(ped, false) or 0
    if vehicle == 0 then return end
    for seat = -1, 6 do
        if GetPedInVehicleSeat(vehicle, seat) == ped then return vehicle, seat end
    end
end

---Véhicules autour d'un joueur, le plus proche d'abord
function Vehicles.near(source, distance)
    local ped = GetPlayerPed(source)
    local position, bucket = GetEntityCoords(ped), GetPlayerRoutingBucket(source)
    local found = {}

    for _, vehicle in ipairs(GetAllVehicles()) do
        local away = #(GetEntityCoords(vehicle) - position)
        if away < distance and GetEntityRoutingBucket(vehicle) == bucket then found[#found + 1] = { vehicle, away } end
    end
    table.sort(found, function(a, b) return a[2] < b[2] end)
    for i = 1, #found do found[i] = found[i][1] end
    return found
end

---Appelé quand un joueur s'assoit : handler(source, vehicle, seat)
function Vehicles.onSeat(handler)
    handlers[#handlers + 1] = handler
end

local function readSeats()
    for _, id in ipairs(GetPlayers()) do
        local source = tonumber(id)
        local vehicle, seat = Vehicles.seatOf(source)
        local key = vehicle and ('%d:%d'):format(vehicle, seat) or nil

        if lastSeat[source] ~= key then
            lastSeat[source] = key
            if key then
                for _, handler in ipairs(handlers) do handler(source, vehicle, seat) end
            end
        end
    end
end

AddEventHandler('entityRemoved', function(entity)
    local info = known[entity]
    if not info then return end
    known[entity] = nil

    -- Un véhicule sans propriétaire ne reviendra pas : ses traces partent avec lui.
    if not info.owned then
        for _, trace in ipairs(Store.on('vehicle', info.ref)) do Store.remove(trace.id) end
    end
end)

AddEventHandler('playerDropped', function()
    lastSeat[source] = nil
end)

---Au démarrage du serveur, les véhicules de passage de la session d'avant n'existent plus.
local function forgetLost()
    local present, lost = {}, {}
    for _, vehicle in ipairs(GetAllVehicles()) do present[plate(vehicle)] = true end
    Store.each(function(trace)
        if trace.support == 'vehicle' and trace.payload and trace.payload.temporary and not present[trace.support_ref] then
            lost[#lost + 1] = trace.id
        end
    end)
    for _, id in ipairs(lost) do Store.remove(id) end
end

function Vehicles.start()
    forgetLost()
    CreateThread(function()
        while true do
            Wait(config.seatInterval)
            readSeats()
        end
    end)
end

return Vehicles
