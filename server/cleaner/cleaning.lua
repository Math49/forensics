-- Nettoyage : chiffon pour tous, javel et solution enzymatique pour les nettoyeurs sous contrat.
-- Le joueur n'apprend jamais s'il y avait des traces, ni s'il en reste.
local config = require 'config.server'.cleaning
local prints = require 'config.server'.prints
local Audit = require 'server.core.audit'
local Contracts = require 'server.cleaner.contracts'
local Framework = require 'bridge.framework.esx'
local Gloves = require 'server.cleaner.gloves'
local Guard = require 'server.core.guard'
local Inventory = require 'bridge.inventory.ox'
local Medical = require 'bridge.medical.esx'
local Prints = require 'server.traces.prints'
local Scenes = require 'server.staff.scenes'
local Sessions = require 'server.core.sessions'
local Store = require 'server.traces.store'
local Surface = require 'server.evidence.surface'
local Uv = require 'server.evidence.uv'
local Vehicles = require 'server.traces.vehicles'

local Cleaning = {}

local function isFree(trace)
    return not Sessions.isLocked('trace:' .. trace.id)
end

---Traces atteintes par un passage sur une surface
---@param product string
---@param target table? trace de sang visée à la lampe UV
function Cleaning.reached(product, surface, target)
    local list = {}

    -- Un produit traite une tache de sang à la fois, le chiffon tout ce qu'il couvre.
    if target and product ~= 'cloth' then return { target } end
    for _, trace in ipairs(Prints.on(surface, config.radius)) do list[#list + 1] = trace end

    if surface.support == 'ground' then
        local nearest, distance
        for _, trace in ipairs(Store.near(surface.coords, config.radius, surface.bucket or 0, 'blood')) do
            local away = #(vec3(trace.x, trace.y, trace.z) - surface.coords)
            if product == 'cloth' and (trace == target or isFree(trace)) then
                list[#list + 1] = trace
            elseif isFree(trace) and (not distance or away < distance) then
                nearest, distance = trace, away
            end
        end
        if product ~= 'cloth' and nearest then list[#list + 1] = nearest end
    else
        for _, trace in ipairs(Store.on(surface.support, surface.ref, 'blood')) do
            if trace.zone == surface.zone and (trace == target or isFree(trace)) then list[#list + 1] = trace end
        end
    end
    return list
end

local function leaveChemical(surface)
    -- Un nouveau passage au même endroit remplace le résidu précédent.
    local old = surface.support == 'ground' and Store.near(surface.coords, 0.8, surface.bucket or 0, 'chemical')
        or Store.on(surface.support, surface.ref, 'chemical')
    for _, trace in ipairs(old) do
        if surface.support == 'ground' or trace.zone == surface.zone then Store.remove(trace.id) end
    end
    Store.add({
        kind = 'chemical', support = surface.support, ref = surface.ref, zone = surface.zone, coords = surface.coords,
        bucket = surface.bucket, quality = 100, clock = 'chemical',
        payload = surface.temporary and { temporary = true } or nil
    })
end

---Effet d'un passage. Rend le nombre de traces touchées, pour le journal du staff seulement.
---@param score number? réussite du geste, pour la solution enzymatique
function Cleaning.apply(product, surface, target, score)
    local list = Cleaning.reached(product, surface, target)

    for _, trace in ipairs(list) do
        if product ~= 'cloth' then Scenes.cleaned(trace.scene) end
        if product == 'cloth' then
            if not trace.wiped then
                trace.wiped = true
                Store.scale(trace.id, config.clothFactor)
            end
        elseif product == 'bleach' or score >= config.successScore then
            Store.remove(trace.id)
        else
            Store.setQuality(trace.id, math.min(Store.quality(trace), math.random(config.failedQuality[1], config.failedQuality[2])))
        end
    end

    if product == 'bleach' and surface.support ~= 'item' then leaveChemical(surface) end
    return #list
end

---Surface visée, et tache de sang si le joueur en éclaire une
local function resolve(source, target)
    if type(target) == 'table' and target.kind == 'trace' then
        local trace = type(target.id) == 'string' and Store.get(target.id)
        if not trace or trace.kind ~= 'blood' or not Uv.isOn(source) then return nil, 'invalid_target' end

        local coords, blocked = Surface.locate(source, trace)
        if not coords then return nil, blocked or 'invalid_target' end
        if trace.support == 'ground' then
            return { support = 'ground', coords = coords, bucket = trace.bucket, clock = 'print_object' }, nil, coords, 'trace:' .. trace.id, trace
        end
        return {
            support = 'vehicle', ref = trace.support_ref, zone = trace.zone, temporary = trace.payload and trace.payload.temporary,
            clock = Vehicles.isCabin(trace.zone) and 'print_object' or 'print_bodywork'
        }, nil, coords, 'trace:' .. trace.id, trace
    end
    return Surface.resolve(source, target)
end

---Flacon encore présent et non vide
local function findProduct(source, item, slot, id)
    local data = type(slot) == 'number' and Inventory.slot(source, slot)
    if not data or data.name ~= item or (data.metadata.durability or 100) <= 0 then return end
    return not id or data.metadata.fid == id and data or nil
end

lib.callback.register('forensics:clean:start', function(source, target, product, slot)
    local rule = type(product) == 'string' and config.products[product]
    if not rule or Medical.isDead(source) or Medical.isHandcuffed(source) then return nil, 'invalid_target' end

    local surface, reason, coords, key = resolve(source, target)
    if not surface then return nil, reason end
    local player, refused = Guard.check(source, product == 'cloth' and 'clean_cloth' or 'clean_product', coords)
    if not player then return nil, refused end

    local id
    if product ~= 'cloth' then
        id = findProduct(source, rule.item, slot) and Inventory.objectId(source, slot)
        if not id then return nil, 'missing_item' end
        if config.contractOnly and not Contracts.covers(player.citizenId, GetEntityCoords(GetPlayerPed(source))) then
            return nil, 'no_contract_here'
        end
    end

    local token, busy = Sessions.start(source, 'clean', key, {
        minMs = rule.seconds * 1000 - 500,
        data = { target = target, product = product, slot = slot, id = id }
    })
    if not token then return nil, busy end
    return { token = token, seconds = rule.seconds, gesture = product == 'enzyme' }
end)

lib.callback.register('forensics:clean:finish', function(source, token, score)
    local session, reason = Sessions.finish(source, 'clean', token, 1)
    if not session then return nil, reason end
    local data = session.data
    if Medical.isDead(source) or Medical.isHandcuffed(source) then return nil, 'invalid_target' end

    local player = Framework.getPlayer(source)
    local surface, refused, coords, _, trace = resolve(source, data.target)
    if not player or not surface then return nil, refused or 'invalid_target' end
    if #(GetEntityCoords(GetPlayerPed(source)) - coords) > 6.0 then return nil, 'too_far' end

    local rule = config.products[data.product]
    if data.product == 'cloth' then
        if not Inventory.has(source, rule.item) then return nil, 'missing_item' end
    else
        local item = findProduct(source, rule.item, data.slot, data.id)
        if not item then return nil, 'missing_item' end
        local left = (item.metadata.durability or 100) - 100 / rule.uses
        -- Le bidon vide reste en poche, avec son numéro de lot et ses empreintes.
        Inventory.setDurability(source, data.slot, left > 0.5 and left or 0)
    end

    -- « score ~= score » écarte NaN.
    if type(score) ~= 'number' or score ~= score then score = 0 end
    local touched = Cleaning.apply(data.product, surface, trace, score)

    if data.product ~= 'cloth' and not Gloves.isWorn(source) then
        local range = surface.support == 'item' and prints.weapon or Vehicles.isCabin(surface.zone) and prints.cabin
            or surface.support == 'vehicle' and prints.bodywork or prints.object
        Prints.deposit(source, surface, range)
    end

    Audit.log('cleaned', player.citizenId, surface.ref, { product = data.product, traces = touched, score = data.product == 'enzyme' and score or nil })
    return true
end)

return Cleaning
