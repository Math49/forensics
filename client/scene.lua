-- Mise en scène d'un geste : personnage animé, caméra rapprochée, objet 3D qui suit la souris.
local config = require 'config.client'

local Scene = {}

local active

local function loadModel(model)
    if not IsModelInCdimage(model) then return false end
    return pcall(lib.requestModel, model, 3000)
end

local function play(name)
    local anim = name and config.anims[name]
    if not anim or not DoesAnimDictExist(anim.dict) then return end
    lib.requestAnimDict(anim.dict)
    TaskPlayAnim(cache.ped, anim.dict, anim.clip, 4.0, -4.0, -1, 1, 0.0, false, false, false)
    RemoveAnimDict(anim.dict)
end

---Garde un objet sous le curseur, dans le plan de la surface filmée
local function followCursor(prop, cam, distance)
    local width, height = GetActiveScreenResolution()
    local mouseX, mouseY = GetNuiCursorPosition()
    local right, forward, up = GetCamMatrix(cam)

    local halfHeight = math.tan(math.rad(GetCamFov(cam)) / 2) * distance
    local halfWidth = halfHeight * width / height
    local at = GetCamCoord(cam) + forward * (distance - 0.02)
        + right * ((mouseX / width * 2 - 1) * halfWidth)
        - up * ((mouseY / height * 2 - 1) * halfHeight)

    SetEntityCoordsNoOffset(prop, at.x, at.y, at.z, false, false, false)
end

---@param options { point: vector3, from: vector3?, anim: string, distance: number?, brush: boolean?, onStop: function }
function Scene.start(options)
    if active then return false end

    local ped = cache.ped
    local distance = options.distance or config.camera.distance
    local from = options.from or GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0)
    local direction = norm(from - options.point)

    local scene = { origin = GetEntityCoords(ped), props = {}, onStop = options.onStop }
    active = scene

    TaskTurnPedToFaceCoord(ped, options.point.x, options.point.y, options.point.z, 600)

    local camera = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA',
        options.point.x + direction.x * distance, options.point.y + direction.y * distance, options.point.z + direction.z * distance,
        0.0, 0.0, 0.0, config.camera.fov, false, 2)
    PointCamAtCoord(camera, options.point.x, options.point.y, options.point.z)
    SetCamNearClip(camera, 0.05)
    SetCamActive(camera, true)
    RenderScriptCams(true, true, config.camera.blend, true, true)
    scene.camera = camera

    if options.brush and loadModel(config.brush) then
        local prop = CreateObjectNoOffset(config.brush, options.point.x, options.point.y, options.point.z, false, false, false)
        SetEntityCollision(prop, false, false)
        FreezeEntityPosition(prop, true)
        SetEntityRotation(prop, 35.0, 0.0, GetEntityHeading(ped), 2, true)
        SetModelAsNoLongerNeeded(config.brush)
        scene.brush = prop
        scene.props[#scene.props + 1] = prop
    end

    CreateThread(function()
        Wait(600)
        if active == scene then play(options.anim) end
    end)

    CreateThread(function()
        while active == scene do
            DisableAllControlActions(0)
            EnableControlAction(0, 249, true)   -- voix
            HideHudAndRadarThisFrame()

            -- Le personnage gênerait la vue de très près.
            if distance < 0.9 then SetEntityLocallyInvisible(cache.ped) end
            if scene.brush then followCursor(scene.brush, camera, distance) end

            if IsEntityDead(cache.ped) or #(GetEntityCoords(cache.ped) - scene.origin) > 1.5 or LocalPlayer.state.isHandcuffed then
                local stop = scene.onStop
                if stop then stop() end
                break
            end
            Wait(0)
        end
    end)

    return scene.brush ~= nil
end

function Scene.hideBrush()
    if active and active.brush then
        SetEntityVisible(active.brush, false, false)
    end
end

---Objet local ajouté au décor, retiré avec la scène
function Scene.addProp(entity)
    if active then active.props[#active.props + 1] = entity end
end

function Scene.stop()
    local scene = active
    if not scene then return end
    active = nil

    for _, prop in ipairs(scene.props) do
        if DoesEntityExist(prop) then DeleteEntity(prop) end
    end
    RenderScriptCams(false, true, 500, true, true)
    SetTimeout(550, function() DestroyCam(scene.camera, false) end)
    ClearPedTasks(cache.ped)
end

AddEventHandler('onResourceStop', function(resource)
    if resource == cache.resource then Scene.stop() end
end)

return Scene
