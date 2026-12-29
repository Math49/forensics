-- Sang : une blessure constatée par le serveur tache le sol ou le siège.
local config = require 'config.server'.blood
local Framework = require 'bridge.framework.esx'
local Inventory = require 'bridge.inventory.ox'
local Scenes = require 'server.staff.scenes'
local Store = require 'server.traces.store'
local Vehicles = require 'server.traces.vehicles'

local Blood = {}

local bleeding = {}   -- arme = true
local lastDrop = {}
local wounded = {}    -- source = fin de l'état de blessé

local function hash(value)
    return (type(value) == 'string' and joaat(value) or value) & 0xFFFFFFFF
end

function Blood.isBleedingWeapon(weapon)
    return bleeding[hash(weapon)] == true
end

function Blood.isExcluded(coords)
    for _, zone in ipairs(config.excluded) do
        if #(coords - zone.coords) <= zone.radius then return true end
    end
    return false
end

---@return boolean vrai s'il reste de la place pour une tache ici
function Blood.hasRoom(coords, bucket)
    return #Store.near(coords, config.nearbyRadius, bucket, 'blood') < config.maxNearby
end

function Blood.dropOnGround(citizenId, coords, bucket)
    if Blood.isExcluded(coords) or not Blood.hasRoom(coords, bucket) then return end
    return Store.add({
        kind = 'blood', citizenId = citizenId, support = 'ground', coords = coords, bucket = bucket,
        quality = math.random(config.quality[1], config.quality[2]), clock = 'blood_outdoor',
        scene = Scenes.at(coords, bucket)
    })
end

---Une seule tache par blessé et par siège, rafraîchie s'il saigne de nouveau
function Blood.dropOnSeat(citizenId, vehicle, seat)
    local zone = Vehicles.SEATS[seat]
    local info = zone and Vehicles.info(vehicle)
    if not info then return end

    for _, trace in ipairs(Store.on('vehicle', info.ref, 'blood')) do
        if trace.zone == zone.cabin and trace.citizen_id == citizenId then Store.remove(trace.id) end
    end
    return Store.add({
        kind = 'blood', citizenId = citizenId, support = 'vehicle', ref = info.ref, zone = zone.cabin,
        quality = math.random(config.quality[1], config.quality[2]), clock = 'blood_sheltered',
        payload = not info.owned and { temporary = true } or nil,
        scene = Scenes.at(GetEntityCoords(vehicle), GetEntityRoutingBucket(vehicle))
    })
end

local function wound(source)
    local now = GetGameTimer()
    wounded[source] = now + config.woundedMinutes * 60000
    if lastDrop[source] and now - lastDrop[source] < config.interval * 1000 then return end

    local player = Framework.getPlayer(source)
    if not player then return end
    lastDrop[source] = now

    local vehicle, seat = Vehicles.seatOf(source)
    if vehicle then return Blood.dropOnSeat(player.citizenId, vehicle, seat) end

    local coords = GetEntityCoords(GetPlayerPed(source)) - vec3(0.0, 0.0, 0.95)
    local trace = Blood.dropOnGround(player.citizenId, coords, GetPlayerRoutingBucket(source))
    if not trace then return end

    -- Le serveur ne connaît pas les intérieurs. La trace existe déjà, même si le joueur part sans répondre.
    local answered, sheltered = pcall(lib.callback.await, 'forensics:sheltered', source, coords)
    if answered and sheltered == true then
        Store.setClock(trace.id, 'blood_sheltered')
    end
end

---Attend que la vie baisse vraiment : un gilet, une zone sûre ou un tir annulé ne laissent rien.
local function confirm(source, ped, before)
    for _ = 1, 4 do
        Wait(250)
        if not DoesEntityExist(ped) or GetPlayerPed(source) ~= ped then return end
        if GetEntityHealth(ped) < before then return wound(source) end
    end
end

AddEventHandler('weaponDamageEvent', function(_, data)
    if not data.weaponType or not Blood.isBleedingWeapon(data.weaponType) then return end

    local targets = data.hitGlobalIds or {}
    if #targets == 0 and data.hitGlobalId then targets = { data.hitGlobalId } end

    for _, netId in ipairs(targets) do
        local ped = NetworkGetEntityFromNetworkId(netId)
        if ped ~= 0 and DoesEntityExist(ped) and IsPedAPlayer(ped) then
            local source = NetworkGetEntityOwner(ped)
            local before = GetEntityHealth(ped)
            if before > 0 and GetPlayerPed(source) == ped then
                CreateThread(function() confirm(source, ped, before) end)
            end
        end
    end
end)

function Blood.start()
    for _, name in ipairs(Inventory.guns()) do bleeding[hash(name)] = true end
    for _, name in ipairs(config.blades) do bleeding[hash(name)] = true end
    for _, name in ipairs(config.bloodless) do bleeding[hash(name)] = nil end

    Vehicles.onSeat(function(source, vehicle, seat)
        if not wounded[source] then return end
        local ped = GetPlayerPed(source)

        -- Soigné ou blessure ancienne
        if GetGameTimer() > wounded[source] or GetEntityHealth(ped) >= GetEntityMaxHealth(ped) then
            wounded[source] = nil
            return
        end
        local player = Framework.getPlayer(source)
        if player then Blood.dropOnSeat(player.citizenId, vehicle, seat) end
    end)
end

AddEventHandler('playerDropped', function()
    lastDrop[source], wounded[source] = nil, nil
end)

-- Pour les autres scripts : exports.forensics:DepositBlood(source)
exports('DepositBlood', function(source, coords)
    local player = Framework.getPlayer(source)
    local ped = GetPlayerPed(source)
    if not player or ped == 0 then return false end
    return Blood.dropOnGround(player.citizenId, coords or GetEntityCoords(ped) - vec3(0.0, 0.0, 0.95), GetPlayerRoutingBucket(source)) ~= nil
end)

return Blood
