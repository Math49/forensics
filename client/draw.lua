-- Prise de sang : le soignant fait le geste, le patient tend le bras.
local config = require 'config.client'
local Nui = require 'client.nui'
local People = require 'client.people'
local Photo = require 'client.photo'
local Scene = require 'client.scene'

local function drawBlood(target, ped)
    if Nui.isOpen() then return end
    lib.notify({ type = 'inform', title = locale('draw_title'), description = locale('draw_waiting') })

    local start, reason = lib.callback.await('forensics:draw:start', false, target)
    if not start then return Nui.refuse(reason) end

    local photo = Photo.take(ped)
    local finished = false
    local arm = GetPedBoneCoords(ped, 61163, 0.0, 0.0, 0.0)   -- avant-bras gauche

    Scene.start({ point = arm, anim = 'draw', distance = 0.6, onStop = Nui.close })
    Nui.open('draw', {}, {
        onEvent = {
            finish = function()
                finished = true
                return lib.callback.await('forensics:draw:finish', false, start.token, photo)
            end
        },
        onClose = function()
            Scene.stop()
            if not finished then TriggerServerEvent('forensics:draw:stop', target) end
        end
    })
end

exports('useBloodKit', function()
    exports.ox_inventory:closeInventory()
    local target, ped = People.nearest()
    if not target then return Nui.refuse('nobody_near') end
    drawBlood(target, ped)
end)

exports.ox_target:addGlobalPlayer({
    name = 'forensics:draw', label = locale('target_draw'), icon = 'fa-solid fa-syringe',
    groups = config.medicJobs, items = 'blood_kit', distance = 2.5,
    onSelect = function(data) drawBlood(GetPlayerServerId(NetworkGetPlayerIndexFromPed(data.entity)), data.entity) end
})

-- Côté patient
local giving = false

local function holdArm(anim)
    if not DoesAnimDictExist(anim.dict) then return end
    lib.requestAnimDict(anim.dict)
    TaskPlayAnim(cache.ped, anim.dict, anim.clip, 4.0, -4.0, -1, 50, 0.0, false, false, false)
    Wait(anim.holdAt)
    SetEntityAnimSpeed(cache.ped, anim.dict, anim.clip, 0.0)
    RemoveAnimDict(anim.dict)
end

RegisterNetEvent('forensics:draw:patient', function(medic)
    if not medic then
        giving = false
        return
    end
    if giving then return end
    giving = true

    local anim = config.anims.patient
    local player = GetPlayerFromServerId(medic)
    if player ~= -1 then TaskTurnPedToFaceEntity(cache.ped, GetPlayerPed(player), 600) end
    Wait(600)
    CreateThread(function() holdArm(anim) end)
    lib.showTextUI(locale('draw_patient'), { icon = 'syringe' })

    local limit = GetGameTimer() + 120000
    while giving and GetGameTimer() < limit do
        for _, control in ipairs({ 21, 22, 23, 24, 25, 30, 31, 44, 140, 141, 142 }) do DisableControlAction(0, control, true) end

        local ped = player ~= -1 and GetPlayerPed(player) or 0
        if IsControlJustPressed(0, 177) or IsEntityDead(cache.ped) or ped == 0
            or #(GetEntityCoords(ped) - GetEntityCoords(cache.ped)) > 3.5 then
            TriggerServerEvent('forensics:draw:leave', medic)
            break
        end
        Wait(0)
    end

    giving = false
    lib.hideTextUI()
    StopAnimTask(cache.ped, anim.dict, anim.clip, 2.0)
end)

RegisterNetEvent('forensics:draw:left', function()
    if Nui.isOpen('draw') then
        Nui.close()
        Nui.refuse('refused')
    end
end)
