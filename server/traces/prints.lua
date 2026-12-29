-- Dépôt des empreintes. Le porteur est toujours établi par le serveur.
local config = require 'config.server'.prints
local Clock = require 'server.core.clock'
local Framework = require 'bridge.framework.esx'
local Gloves = require 'server.cleaner.gloves'
local Inventory = require 'bridge.inventory.ox'
local Robbery = require 'bridge.robbery.lation'
local Scenes = require 'server.staff.scenes'
local Store = require 'server.traces.store'
local Vehicles = require 'server.traces.vehicles'

local Prints = {}

---@class PrintSurface
---@field support 'ground' | 'vehicle' | 'item'
---@field ref string?
---@field zone string?
---@field coords vector3?
---@field bucket number?
---@field clock string
---@field place string? clé de traduction du lieu
---@field temporary boolean? véhicule sans propriétaire
---@field scene number? scène à laquelle rattacher l'empreinte

---Empreintes d'une surface précise
function Prints.on(surface, radius)
    local found = {}
    local list = surface.support == 'ground'
        and Store.near(surface.coords, radius or 0.8, surface.bucket or 0, 'print')
        or Store.on(surface.support, surface.ref, 'print')

    for _, trace in ipairs(list) do
        if not surface.zone or trace.zone == surface.zone then found[#found + 1] = trace end
    end
    return found
end

---@param surface PrintSurface
---@param range number[]
function Prints.depositFor(citizenId, surface, range)
    local own, newest, oldest
    local others = {}

    for _, trace in ipairs(Prints.on(surface)) do
        if trace.citizen_id == citizenId then
            own = trace
        else
            others[#others + 1] = trace
            if not oldest or trace.clock_at_deposit < oldest.clock_at_deposit then oldest = trace end
        end
        if not newest or trace.clock_at_deposit > newest.clock_at_deposit then newest = trace end
    end

    -- Un nouveau porteur abîme les empreintes précédentes. Reprendre l'objet soi-même ne change rien.
    if newest and newest.citizen_id ~= citizenId then
        for _, trace in ipairs(others) do Store.scale(trace.id, config.newTouchFactor) end
    end

    local quality = math.random(range[1], range[2])

    if own then
        quality = math.max(quality, Store.quality(own))
        Store.remove(own.id)
    elseif #others >= config.maxPerSurface then
        Store.remove(oldest.id)
    end

    return Store.add({
        kind = 'print',
        citizenId = citizenId,
        support = surface.support,
        ref = surface.ref,
        zone = surface.zone,
        coords = surface.coords,
        bucket = surface.bucket,
        quality = quality,
        clock = surface.clock,
        payload = (surface.place or surface.temporary) and { place = surface.place, temporary = surface.temporary } or nil,
        scene = surface.scene
    })
end

function Prints.deposit(source, surface, range)
    if Gloves.isWorn(source) then return false end

    local player = Framework.getPlayer(source)
    if not player then return false end

    Prints.depositFor(player.citizenId, surface, range)
    return true
end

-- Armes et objets -------------------------------------------------------

local function isWeapon(name)
    return name:sub(1, 7):upper() == 'WEAPON_'
end

function Prints.itemSurface(id)
    return { support = 'item', ref = id, clock = 'print_object' }
end

local function touchItem(source, inventory, slot, name)
    if not isWeapon(name) and not config.objects[name] then return end
    if Gloves.isWorn(source) then return end

    local id = Inventory.objectId(inventory, slot)
    if id then Prints.deposit(source, Prints.itemSurface(id), isWeapon(name) and config.weapon or config.object) end
end

-- Véhicules -------------------------------------------------------------

local lastDoor = {}

local function touchVehicle(source, vehicle, zone)
    if Gloves.isWorn(source) then return end
    local surface = Vehicles.surface(vehicle, zone)
    if surface then
        Prints.deposit(source, surface, Vehicles.isCabin(zone) and config.cabin or config.bodywork)
    end
end

-- Portière saisie, même si le véhicule est verrouillé. Déclarée par le client, qui ne peut
-- donc laisser que ses propres empreintes, sur un véhicule à sa portée.
RegisterNetEvent('forensics:door', function(netId, seat)
    local source = source
    local now = GetGameTimer()
    local zones = Vehicles.SEATS[seat]
    if not zones or now - (lastDoor[source] or -5000) < 2000 then return end
    lastDoor[source] = now

    local vehicle = Vehicles.fromNetId(netId)
    if vehicle and #(GetEntityCoords(GetPlayerPed(source)) - GetEntityCoords(vehicle)) <= 8.0 then
        touchVehicle(source, vehicle, zones.door)
    end
end)

-- Démarrage -------------------------------------------------------------

function Prints.start()
    Inventory.onUsed(function(source, slot, name)
        touchItem(source, source, slot, name)
    end)

    Inventory.onMoved(function(_, item, move)
        -- Seuls les objets de la liste marquent celui qui les reçoit. Une arme marque à la prise en main.
        if move.toType == 'player' and config.objects[item.name] and move.toSlot then
            touchItem(tonumber(move.to), move.to, move.toSlot, item.name)
        end
    end)

    Inventory.onTrunkOpened(function(source)
        local vehicle = Vehicles.near(source, 7.0)[1]
        if vehicle then touchVehicle(source, vehicle, 'boot') end
    end)

    Robbery.onTouched(function(source, place, coords)
        local bucket = GetPlayerRoutingBucket(source)
        Prints.deposit(source, {
            support = 'ground', zone = place, place = place, coords = coords,
            bucket = bucket, clock = 'print_object', scene = not Gloves.isWorn(source) and Scenes.at(coords, bucket) or nil
        }, config.robbery)
    end)

    Vehicles.onSeat(function(source, vehicle, seat)
        if Vehicles.SEATS[seat] then touchVehicle(source, vehicle, Vehicles.SEATS[seat].cabin) end
    end)
end

AddEventHandler('playerDropped', function()
    lastDoor[source] = nil
end)

-- Pour les autres scripts : exports.forensics:DepositPrint(source, { ref = 'fleeca_vault_1', label = 'Coffre Fleeca', coords = vec3(...) })
exports('DepositPrint', function(source, options)
    options = options or {}
    local ped = GetPlayerPed(source)
    if ped == 0 then return false end

    local coords, bucket = options.coords or GetEntityCoords(ped), GetPlayerRoutingBucket(source)
    return Prints.deposit(source, {
        support = 'ground',
        zone = tostring(options.ref or 'place'):sub(1, 24),
        place = options.label,
        coords = coords,
        bucket = bucket,
        scene = not Gloves.isWorn(source) and Scenes.at(coords, bucket) or nil,
        clock = Clock.exists(options.clock) and options.clock or 'print_object'
    }, config.robbery)
end)

exports('IsWearingGloves', Gloves.isWorn)

return Prints
