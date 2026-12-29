-- Choix d'une surface : zone d'un véhicule ou objet posé devant soi. Sert au relevé et au nettoyage.
local config = require 'config.client'
local Scene = require 'client.scene'

local Surface = {}

---@class SurfaceView
---@field point vector3
---@field from vector3?
---@field anim string
---@field prepare function?

local SEATS = {
    { bone = 'dside_f', door = 'door_dside_f', cabin = 'wheel', cabinBone = 'steering' },
    { bone = 'pside_f', door = 'door_pside_f', cabin = 'seat_pside_f', cabinBone = 'seat_pside_f' },
    { bone = 'dside_r', door = 'door_dside_r', cabin = 'seat_dside_r', cabinBone = 'seat_dside_r' },
    { bone = 'pside_r', door = 'door_pside_r', cabin = 'seat_pside_r', cabinBone = 'seat_pside_r' }
}

local function bonePosition(vehicle, name)
    local index = GetEntityBoneIndexByName(vehicle, name)
    return index ~= -1 and GetWorldPositionOfEntityBone(vehicle, index) or nil
end

---Portière la plus proche du point visé, son poste à l'intérieur, et le coffre
---@param handler fun(target: table, view: SurfaceView)
function Surface.chooseZone(vehicle, coords, handler)
    local function pick(zone, point, from)
        handler({ kind = 'vehicle', netId = VehToNet(vehicle), zone = zone }, { point = point, from = from, anim = 'dust' })
    end

    local seat, distance
    for _, candidate in ipairs(SEATS) do
        local at = bonePosition(vehicle, 'door_' .. candidate.bone) or bonePosition(vehicle, 'seat_' .. candidate.bone)
        local away = at and #(at - coords)
        if away and (not distance or away < distance) then seat, distance = candidate, away end
    end

    local options = {}
    if seat then
        options[1] = {
            title = locale('zone_' .. seat.door), icon = 'car-side',
            onSelect = function() pick(seat.door, coords) end
        }
        options[2] = {
            title = locale('zone_' .. seat.cabin), icon = 'chair',
            disabled = GetVehicleDoorLockStatus(vehicle) == 2,
            onSelect = function()
                local at = bonePosition(vehicle, seat.cabinBone) or bonePosition(vehicle, 'seat_' .. seat.bone) or coords
                if seat.cabin ~= 'wheel' then at = at + vec3(0.0, 0.0, 0.35) end

                -- La caméra se place dans l'habitacle, au-dessus et derrière la surface.
                local back = GetEntityForwardVector(vehicle) * -0.5
                pick(seat.cabin, at, at + (seat.cabin == 'wheel' and back or -back) + vec3(0.0, 0.0, 0.25))
            end
        }
    end

    local boot = bonePosition(vehicle, 'boot') or GetOffsetFromEntityInWorldCoords(vehicle, 0.0, GetModelDimensions(GetEntityModel(vehicle)).y, 0.3)
    options[#options + 1] = {
        title = locale('zone_boot'), icon = 'box',
        disabled = #(GetEntityCoords(cache.ped) - boot) > 3.5,
        onSelect = function() pick('boot', #(coords - boot) < 1.5 and coords or boot) end
    }

    lib.registerContext({ id = 'forensics_zones', title = locale('menu_vehicle'), options = options })
    lib.showContext('forensics_zones')
end

---Objet posé devant le joueur, sur le sol ou le meuble qui s'y trouve
---@return SurfaceView
local function layDown(item)
    local ped = cache.ped
    local ahead = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.65, 0.3)
    local ray = StartExpensiveSynchronousShapeTestLosProbe(ahead.x, ahead.y, ahead.z, ahead.x, ahead.y, ahead.z - 2.5, 1 + 16, ped, 4)
    local _, hit, place = GetShapeTestResult(ray)
    if hit ~= 1 then place = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.65, -0.98) end

    TriggerEvent('ox_inventory:disarm', true)
    local onFloor = place.z < GetEntityCoords(ped).z - 0.6

    return {
        point = place + vec3(0.0, 0.0, 0.03),
        from = place + vec3(0.0, 0.0, 1.0) - GetEntityForwardVector(ped) * 0.25,
        anim = onFloor and 'kneel' or 'dust',
        prepare = function()
            local model = config.objectProps[item.name]
            local object
            if model then
                if not IsModelInCdimage(model) or not pcall(lib.requestModel, model, 3000) then return end
                object = CreateObjectNoOffset(model, place.x, place.y, place.z + 0.03, false, false, false)
                SetEntityCollision(object, false, false)
                SetModelAsNoLongerNeeded(model)
            else
                local hash = joaat(item.name)
                if not pcall(lib.requestWeaponAsset, hash, 3000) then return end
                object = CreateWeaponObject(hash, 0, place.x, place.y, place.z + 0.03, true, 1.0, 0)
                RemoveWeaponAsset(hash)
            end
            SetEntityRotation(object, 90.0, 0.0, GetEntityHeading(ped) + 90.0, 2, true)
            FreezeEntityPosition(object, true)
            Scene.addProp(object)
        end
    }
end

---Menu des armes et objets de l'inventaire qui gardent les empreintes
---@param handler fun(target: table, view: SurfaceView)
function Surface.chooseItem(handler)
    local items = lib.callback.await('forensics:collect:objects', false)
    if not items or #items == 0 then
        return lib.notify({ type = 'inform', title = locale('title'), description = locale('no_weapon') })
    end

    local options = {}
    for i, item in ipairs(items) do
        options[i] = {
            title = item.label, icon = config.objectProps[item.name] and 'box' or 'gun',
            description = item.serial and locale('serial', item.serial) or nil,
            onSelect = function() handler({ kind = 'item', slot = item.slot }, layDown(item)) end
        }
    end
    lib.registerContext({ id = 'forensics_items', title = locale('menu_weapon'), options = options })
    lib.showContext('forensics_items')
end

return Surface
