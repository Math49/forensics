-- Endroit visé par un joueur, toujours revérifié par le serveur.
local objects = require 'config.server'.prints.objects
local Inventory = require 'bridge.inventory.ox'
local Prints = require 'server.traces.prints'
local Vehicles = require 'server.traces.vehicles'

local Surface = {}

---Objet qui garde les empreintes : une arme, ou un objet de la liste
function Surface.keepsPrints(name)
    return name:sub(1, 7):upper() == 'WEAPON_' or objects[name] == true
end

---@return PrintSurface? surface, string|vector3 originOrReason, vector3? coords, string? key
function Surface.resolve(source, target)
    if type(target) ~= 'table' then return nil, 'invalid_target' end
    local position = GetEntityCoords(GetPlayerPed(source))

    if target.kind == 'item' then
        local slot = tonumber(target.slot)
        local item = slot and Inventory.slot(source, slot)
        if not item or not Surface.keepsPrints(item.name) then return nil, 'invalid_target' end

        local id = Inventory.objectId(source, slot)
        if not id then return nil, 'invalid_target' end
        return Prints.itemSurface(id), item.metadata.label or item.label, position, 'item:' .. id
    end

    if target.kind == 'vehicle' then
        if not Vehicles.isZone(target.zone) then return nil, 'invalid_target' end

        local vehicle = Vehicles.fromNetId(target.netId)
        if not vehicle then return nil, 'invalid_target' end
        if Vehicles.isCabin(target.zone) and GetVehicleDoorLockStatus(vehicle) == 2 then return nil, 'locked' end

        local surface = Vehicles.surface(vehicle, target.zone)
        if not surface then return nil, 'invalid_target' end
        return surface, locale('origin_vehicle', surface.ref, locale('zone_' .. target.zone)),
            GetEntityCoords(vehicle), ('vehicle:%s:%s'):format(surface.ref, target.zone)
    end

    if target.kind == 'place' and type(target.coords) == 'vector3' then
        if #(target.coords - position) > 4.0 then return nil, 'too_far' end
        return { support = 'ground', coords = target.coords, bucket = GetPlayerRoutingBucket(source), clock = 'print_object' },
            locale('origin_place'), target.coords,
            ('place:%d:%d:%d'):format(target.coords.x // 1, target.coords.y // 1, target.coords.z // 1)
    end

    return nil, 'invalid_target'
end

---@return vector3? position actuelle de la trace, si elle est dans l'instance du joueur
---@return string? reason
function Surface.locate(source, trace)
    if trace.support == 'ground' then
        return trace.bucket == GetPlayerRoutingBucket(source) and vec3(trace.x, trace.y, trace.z) or nil
    end
    for _, vehicle in ipairs(Vehicles.near(source, 8.0)) do
        local info = Vehicles.info(vehicle)
        if info and info.ref == trace.support_ref then
            if GetVehicleDoorLockStatus(vehicle) == 2 then return nil, 'locked' end
            return GetEntityCoords(vehicle)
        end
    end
end

return Surface
