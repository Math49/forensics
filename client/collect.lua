-- Relevé d'empreintes : choix de la surface, puis geste à la poudre.
local config = require 'config.client'
local Nui = require 'client.nui'
local Scene = require 'client.scene'
local Surface = require 'client.surface'

---@param target table cible envoyée au serveur
---@param view SurfaceView
local function dust(target, view)
    if Nui.isOpen() then return end

    local start, reason = lib.callback.await('forensics:collect:start', false, target)
    if not start then return Nui.refuse(reason) end

    local finished = false
    local brush = Scene.start({
        point = view.point, from = view.from, anim = view.anim, brush = true,
        onStop = function() Nui.close() end
    })
    if view.prepare then view.prepare() end

    Nui.open('dust', {
        level = start.level,
        seed = math.random(1, 9999),
        brush = brush,
        gloves = LocalPlayer.state.forensicGloves == true
    }, {
        onEvent = {
            film = function()
                Scene.hideBrush()
                return true
            end,
            finish = function(score, caseRef)
                finished = true
                return lib.callback.await('forensics:collect:finish', false, start.token, score, caseRef)
            end
        },
        onClose = function()
            Scene.stop()
            if not finished then TriggerServerEvent('forensics:cancel') end
        end
    })
end

exports('usePrintKit', function()
    exports.ox_inventory:closeInventory()
    Surface.chooseItem(dust)
end)

exports.ox_target:addGlobalVehicle({
    name = 'forensics:vehicle', label = locale('target_print'), icon = 'fa-solid fa-fingerprint',
    groups = config.policeJobs, items = 'print_kit', distance = 2.5,
    onSelect = function(data) Surface.chooseZone(data.entity, data.coords, dust) end
})

exports.ox_target:addGlobalOption({
    name = 'forensics:place', label = locale('target_print'), icon = 'fa-solid fa-fingerprint',
    groups = config.policeJobs, items = 'print_kit', distance = 2.0,
    canInteract = function(entity)
        local kind = entity and entity ~= 0 and GetEntityType(entity) or 0
        return kind == 0 or kind == 3
    end,
    onSelect = function(data)
        dust({ kind = 'place', coords = data.coords }, { point = data.coords, anim = 'dust' })
    end
})
