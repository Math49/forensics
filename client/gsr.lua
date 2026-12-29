-- Test des résidus de tir sur les mains d'une personne présente.
local config = require 'config.client'
local Nui = require 'client.nui'
local People = require 'client.people'
local Scene = require 'client.scene'

local function test(target, ped)
    if Nui.isOpen() then return end
    lib.notify({ type = 'inform', title = locale('residue_title'), description = locale('residue_waiting') })

    local start, reason = lib.callback.await('forensics:gsr:start', false, target)
    if not start then return Nui.refuse(reason) end

    local finished = false
    Scene.start({ point = GetPedBoneCoords(ped, 57005, 0.0, 0.0, 0.0), anim = 'draw', distance = 0.6, onStop = Nui.close })
    Nui.open('residue', {}, {
        onEvent = {
            finish = function()
                finished = true
                return lib.callback.await('forensics:gsr:finish', false, start.token)
            end
        },
        onClose = function()
            Scene.stop()
            if not finished then TriggerServerEvent('forensics:cancel') end
        end
    })
end

exports('useResidueKit', function()
    exports.ox_inventory:closeInventory()
    local target, ped = People.nearest()
    if not target then return Nui.refuse('nobody_near') end
    test(target, ped)
end)

exports.ox_target:addGlobalPlayer({
    name = 'forensics:residue', label = locale('target_residue'), icon = 'fa-solid fa-hand',
    groups = config.policeJobs, items = 'gsr_kit', distance = 2.0,
    onSelect = function(data) test(GetPlayerServerId(NetworkGetPlayerIndexFromPed(data.entity)), data.entity) end
})
