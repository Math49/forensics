-- Lampe UV : faisceau violet et taches de sang qui brillent dedans.
-- Le serveur envoie seulement les traces proches : un identifiant au hasard, un éclat et une position.
local config = require 'config.client'.uv
local Clean = require 'client.clean'
local Decal = require 'client.decal'
local Nui = require 'client.nui'
local Prompt = require 'client.prompt'
local Swab = require 'client.swab'

local ALPHA = { 70, 115, 165, 220 }   -- par niveau d'éclat

local lit = false
local paused = false
local traces = {}
local torch

local function equip()
    local ped = cache.ped
    for _, model in ipairs(config.torches) do
        if IsModelInCdimage(model) and pcall(lib.requestModel, model, 3000) then
            local at = GetEntityCoords(ped)
            torch = CreateObject(model, at.x, at.y, at.z, true, true, false)
            SetEntityCollision(torch, false, false)
            AttachEntityToEntity(torch, ped, GetPedBoneIndex(ped, 28422), 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, true, true, false, true, 1, true)
            SetModelAsNoLongerNeeded(model)
            break
        end
    end
    if DoesAnimDictExist(config.anim.dict) then
        lib.requestAnimDict(config.anim.dict)
        TaskPlayAnim(ped, config.anim.dict, config.anim.clip, 4.0, -4.0, -1, 49, 0.0, false, false, false)
        RemoveAnimDict(config.anim.dict)
    end
end

local function unequip()
    if torch and DoesEntityExist(torch) then DeleteEntity(torch) end
    torch = nil
    StopAnimTask(cache.ped, config.anim.dict, config.anim.clip, 2.0)
end

---Pose la tache sur le vrai sol, une fois pour toutes
local function settle(trace)
    local seed = joaat(trace.id) & 0xFFFFFFFF
    -- La javel laisse une auréole, plus large que la tache.
    trace.shape = trace.chemical and 'chemical' or 'stain' .. (seed % 4 + 1)
    trace.size = 0.28 + (seed // 4 % 10) * 0.018 + (trace.chemical and 0.22 or 0)
    trace.turn = math.rad(seed // 40 % 360)
    if not trace.coords then return end

    trace.point, trace.normal = Decal.settle(trace.coords)
end

---@return vector3? point, vector3 normal, boolean seat
local function place(trace)
    if trace.point then return trace.point, trace.normal, false end
    if not trace.vehicle or not NetworkDoesNetworkIdExist(trace.vehicle) then return end

    local vehicle = NetToVeh(trace.vehicle)
    local bone = vehicle ~= 0 and GetEntityBoneIndexByName(vehicle, config.seats[trace.zone] or trace.zone) or -1
    if bone == -1 then return end
    local _, _, up = GetEntityMatrix(vehicle)
    return GetWorldPositionOfEntityBone(vehicle, bone) + up * 0.08, up, true
end

local function aimPoint()
    local from = GetFinalRenderedCamCoord()
    local rotation = GetFinalRenderedCamRot(2)
    local pitch, yaw = math.rad(rotation.x), math.rad(rotation.z)
    local to = from + vec3(-math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch)) * 14.0

    local ray = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, 1 + 2 + 16, cache.ped, 4)
    local _, hit, point = GetShapeTestResult(ray)
    return hit == 1 and point or to
end

local function mustStop()
    return cache.vehicle or cache.weapon or IsEntityDead(cache.ped) or IsPedSwimming(cache.ped) or LocalPlayer.state.isHandcuffed
end

local function run()
    local target, nextAim = nil, 0
    local hasSwab, hasProduct, nextCheck = false, false, 0

    while lit do
        if paused then
            Prompt.set('uv')
            Wait(200)
        else
            if mustStop() then
                TriggerServerEvent('forensics:uv:set', false)
                break
            end

            local now = GetGameTimer()
            if now >= nextAim then target, nextAim = aimPoint(), now + 50 end
            if now >= nextCheck then
                hasSwab, nextCheck = exports.ox_inventory:Search('count', 'blood_swab') > 0, now + 1000
                hasProduct = not hasSwab and #Clean.products() > 0
            end

            local origin = torch and GetEntityCoords(torch) or GetPedBoneCoords(cache.ped, 28422, 0.0, 0.0, 0.0)
            local direction = norm(target - origin)
            local color = config.light
            DrawSpotLight(origin.x, origin.y, origin.z, direction.x, direction.y, direction.z,
                color[1], color[2], color[3], config.range + 4.0, 7.0, 0.0, 20.0, 12.0)

            local near, nearest = nil, nil
            local feet = GetEntityCoords(cache.ped)
            for _, trace in ipairs(traces) do
                local point, normal, seat = place(trace)
                if point then
                    local offset = point - origin
                    local away = #offset
                    local facing = away > 0.01 and dot(offset / away, direction) or 1.0
                    if away < config.range and facing > config.cone then
                        local fade = math.min(1.0, (facing - config.cone) / (1.0 - config.cone) * 2.5) * (1.0 - (away / config.range) ^ 3)
                        Decal.draw(trace.shape, point, normal, trace.turn, trace.size, trace.chemical and config.chemical or config.stain, math.floor(ALPHA[trace.glow] * fade))

                        local reach = #(point - feet)
                        if not trace.chemical and reach < (seat and 2.4 or 2.0) and (not nearest or reach < nearest) then
                            near, nearest = { trace = trace, point = point, seat = seat }, reach
                        end
                    end
                end
            end

            local shown = Prompt.set('uv', near and (hasSwab or hasProduct) and locale(hasSwab and 'swab_prompt' or 'clean_prompt') or nil, 'droplet')
            if shown and IsControlJustPressed(0, 38) and not Nui.isOpen() then
                paused = true
                unequip()
                local function resume()
                    paused = false
                    if lit then equip() end
                end
                if hasSwab then
                    Swab.run(near.trace.id, near.point, near.seat, resume)
                else
                    Clean.run({ kind = 'trace', id = near.trace.id }, {
                        point = near.point, anim = near.seat and 'dust' or 'kneel',
                        from = not near.seat and near.point + vec3(0.0, 0.0, 1.0) - GetEntityForwardVector(cache.ped) * 0.45 or nil
                    }, resume)
                end
            end
            Wait(0)
        end
    end
    Prompt.set('uv')
end

RegisterNetEvent('forensics:uv', function(list)
    if not list then
        if lit then
            lit, traces = false, {}
            unequip()
        end
        return
    end

    for _, trace in ipairs(list) do settle(trace) end
    traces = list

    if not lit then
        lit = true
        Decal.load()
        TriggerEvent('ox_inventory:disarm', true)
        Wait(400)
        if not lit then return end
        equip()
        CreateThread(run)
    end
end)

exports('useUvLight', function()
    exports.ox_inventory:closeInventory()
    if not lit and (cache.vehicle or Nui.isOpen()) then return Nui.refuse('on_foot') end
    TriggerServerEvent('forensics:uv:set', not lit)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == cache.resource and lit then unequip() end
end)

-- Le serveur ne connaît pas les intérieurs : le blessé dit si sa tache est à l'abri de la pluie.
lib.callback.register('forensics:sheltered', function(coords)
    if GetInteriorFromEntity(cache.ped) ~= 0 then return true end
    local ray = StartExpensiveSynchronousShapeTestLosProbe(coords.x, coords.y, coords.z + 1.0, coords.x, coords.y, coords.z + 20.0, 1 + 16, cache.ped, 4)
    local _, hit = GetShapeTestResult(ray)
    return hit == 1
end)
