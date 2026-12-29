-- Douilles : un lot par arme et par endroit. Le lot connaît l'arme, jamais le tireur.
local config = require 'config.server'.casings
local Inventory = require 'bridge.inventory.ox'
local Scenes = require 'server.staff.scenes'
local Shots = require 'server.traces.shots'
local Store = require 'server.traces.store'

local Casings = {}

local keepsCasing = {}   -- arme = true : la douille reste dans l'arme
local shown = {}         -- source = dernière liste envoyée

function Casings.isExcluded(coords)
    for _, zone in ipairs(config.excluded) do
        if #(coords - zone.coords) <= zone.radius then return true end
    end
    return false
end

---@return string? calibre gravé, si cette arme éjecte ses douilles
function Casings.caliber(gun)
    return not keepsCasing[gun.name:upper()] and config.calibers[gun.ammoName] or nil
end

---Ajoute des douilles au lot de cette arme, ou en crée un
---@param gun { name: string, label: string, serial: string?, ammoName: string }
function Casings.eject(gun, count, coords, bucket)
    local caliber = Casings.caliber(gun)
    if not caliber or Casings.isExcluded(coords) then return end

    local scene = Scenes.at(coords, bucket)
    for _, trace in ipairs(Store.near(coords, config.lotRadius, bucket, 'casing')) do
        local lot = trace.payload
        if lot.weapon == gun.name and lot.serial == gun.serial then
            lot.count = math.min(lot.count + count, config.maxPerLot)
            trace.scene = scene
            Store.touch(trace.id)
            return trace
        end
    end
    return Store.add({
        kind = 'casing', support = 'ground', coords = coords, bucket = bucket, quality = 100, clock = 'casing', scene = scene,
        payload = { weapon = gun.name, label = gun.label, serial = gun.serial, caliber = caliber, count = math.min(count, config.maxPerLot) }
    })
end

---Retire une seule douille
---@return boolean ok, boolean? more vrai s'il en reste
function Casings.takeOne(id)
    local trace = Store.get(id)
    if not trace or trace.kind ~= 'casing' then return false end
    if trace.payload.count <= 1 then return Store.remove(id), false end
    trace.payload.count = trace.payload.count - 1
    Store.touch(id)
    return true, true
end

---Un lot a le même aspect avec 1 ou 40 douilles : le nombre n'est jamais envoyé.
function Casings.visible(coords, bucket)
    local list = {}
    for i, trace in ipairs(Store.near(coords, config.range, bucket, 'casing')) do
        list[i] = { id = trace.id, coords = vec3(trace.x, trace.y, trace.z) }
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

local function show(source)
    local ped = GetPlayerPed(source)
    if ped == 0 then return end
    local list = Casings.visible(GetEntityCoords(ped), GetPlayerRoutingBucket(source))

    local ids = {}
    for i, entry in ipairs(list) do ids[i] = entry.id end
    local now = table.concat(ids)
    if (shown[source] or '') == now then return end
    shown[source] = now
    TriggerClientEvent('forensics:casings', source, list)
end

---Point de chute : aux pieds du tireur, sous le véhicule, rien depuis un appareil en vol
local function groundUnder(source)
    local ped = GetPlayerPed(source)
    local vehicle = GetVehiclePedIsIn(ped, false)
    if vehicle == 0 then return GetEntityCoords(ped) - vec3(0.0, 0.0, 0.95) end
    local kind = GetVehicleType(vehicle)
    if kind == 'heli' or kind == 'plane' then return end
    return GetEntityCoords(vehicle) - vec3(0.0, 0.0, 0.5)
end

function Casings.start()
    for _, name in ipairs(config.keepsCasing) do keepsCasing[name] = true end

    Shots.onFired(function(source, gun, count)
        local coords = groundUnder(source)
        if coords then Casings.eject(gun, count, coords, GetPlayerRoutingBucket(source)) end
    end)

    CreateThread(function()
        while true do
            Wait(config.interval)
            for _, id in ipairs(GetPlayers()) do show(tonumber(id)) end
        end
    end)
end

AddEventHandler('playerDropped', function()
    shown[source] = nil
end)

return Casings
