-- Nettoyage : choix du produit, puis passage sur la surface. Aucun message ne dit s'il y avait une trace.
local config = require 'config.client'
local Job = require 'client.job'
local Nui = require 'client.nui'
local Scene = require 'client.scene'
local Surface = require 'client.surface'

local Clean = {}

local ITEMS = { 'cleaning_cloth', 'bleach', 'enzyme' }
local PRODUCTS = { cleaning_cloth = 'cloth', bleach = 'bleach', enzyme = 'enzyme' }

---Produits utilisables par ce joueur, un par bidon non vide
function Clean.products()
    local list = {}
    local cleaner = Job.isIn(config.cleanerJobs)
    for _, name in ipairs(ITEMS) do
        local product = PRODUCTS[name]
        if product == 'cloth' or cleaner then
            for _, item in pairs(exports.ox_inventory:Search('slots', name) or {}) do
                local left = item.metadata.durability or 100
                if left > 0 then
                    list[#list + 1] = { product = product, slot = item.slot, label = item.label, left = product ~= 'cloth' and left or nil }
                    if product == 'cloth' then break end
                end
            end
        end
    end
    return list
end

local function done(ok, reason)
    if not ok then return Nui.refuse(reason) end
    lib.notify({ type = 'inform', title = locale('clean_title'), description = locale('clean_done') })
end

local function rub(start, view)
    TaskTurnPedToFaceCoord(cache.ped, view.point.x, view.point.y, view.point.z, 500)
    Wait(500)
    local anim = config.anims[view.anim == 'kneel' and 'wipe_floor' or 'dust']
    if not lib.progressBar({
        duration = start.seconds * 1000, label = locale('cleaning'), canCancel = true,
        disable = { move = true, combat = true, car = true },
        anim = DoesAnimDictExist(anim.dict) and { dict = anim.dict, clip = anim.clip } or nil,
        prop = IsModelInCdimage(config.cloth) and { model = config.cloth, bone = 28422, pos = vec3(0.0, 0.0, -0.01), rot = vec3(90.0, 0.0, 0.0) } or nil
    }) then
        return TriggerServerEvent('forensics:cancel')
    end
    done(lib.callback.await('forensics:clean:finish', false, start.token))
end

local function dissolve(start, view)
    local finished = false
    Scene.start({ point = view.point, from = view.from, anim = view.anim, onStop = Nui.close })
    if view.prepare then view.prepare() end
    Nui.open('enzyme', { seconds = start.seconds, seed = math.random(1, 9999) }, {
        onEvent = {
            finish = function(score)
                finished = true
                return lib.callback.await('forensics:clean:finish', false, start.token, score)
            end
        },
        onClose = function()
            Scene.stop()
            if not finished then TriggerServerEvent('forensics:cancel') end
        end
    })
    while Nui.isOpen('enzyme') do Wait(100) end
end

local function apply(target, view, choice)
    local start, reason = lib.callback.await('forensics:clean:start', false, target, choice.product, choice.slot)
    if not start then return Nui.refuse(reason) end
    if start.gesture then dissolve(start, view) else rub(start, view) end
end

---@param target table cible envoyée au serveur
---@param view SurfaceView
---@param after function? appelé à la fin, quoi qu'il arrive
function Clean.run(target, view, after)
    after = after or function() end
    local list = Clean.products()
    if Nui.isOpen() or #list == 0 then return after() end
    if #list == 1 then
        apply(target, view, list[1])
        return after()
    end

    local options = {}
    for i, choice in ipairs(list) do
        options[i] = {
            title = choice.label, icon = choice.product == 'cloth' and 'rug' or 'flask',
            description = locale('clean_' .. choice.product), progress = choice.left, colorScheme = choice.left and 'teal' or nil,
            onSelect = function()
                apply(target, view, choice)
                after()
            end
        }
    end
    lib.registerContext({ id = 'forensics_clean', title = locale('clean_title'), options = options, onExit = after })
    lib.showContext('forensics_clean')
end

-- Depuis l'inventaire : essuyer une arme ou un objet qu'on a sur soi
exports('useCleaner', function()
    exports.ox_inventory:closeInventory()
    Surface.chooseItem(function(target, view) Clean.run(target, view) end)
end)

exports.ox_target:addGlobalVehicle({
    name = 'forensics:clean', label = locale('target_clean'), icon = 'fa-solid fa-spray-can-sparkles',
    items = ITEMS, anyItem = true, distance = 2.5,
    canInteract = function() return #Clean.products() > 0 end,
    onSelect = function(data) Surface.chooseZone(data.entity, data.coords, function(target, view) Clean.run(target, view) end) end
})

exports.ox_target:addGlobalOption({
    name = 'forensics:cleanPlace', label = locale('target_clean'), icon = 'fa-solid fa-spray-can-sparkles',
    items = ITEMS, anyItem = true, distance = 2.0,
    canInteract = function(entity)
        local kind = entity and entity ~= 0 and GetEntityType(entity) or 0
        return (kind == 0 or kind == 3) and #Clean.products() > 0
    end,
    onSelect = function(data)
        local low = data.coords.z < GetEntityCoords(cache.ped).z - 0.6
        Clean.run({ kind = 'place', coords = data.coords }, { point = data.coords, anim = low and 'kneel' or 'dust' })
    end
})

return Clean
