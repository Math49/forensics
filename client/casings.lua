-- Douilles au sol, visibles à l'œil nu. Le serveur envoie une position, jamais une arme ni un nombre.
local config = require 'config.client'.casings
local Decal = require 'client.decal'
local Nui = require 'client.nui'
local Prompt = require 'client.prompt'
local Scene = require 'client.scene'

local lots = {}
local running, busy = false, false

local function streetAt(point)
    return GetStreetNameFromHashKey(GetStreetNameAtCoord(point.x, point.y, point.z))
end

---Policier : photo du lot, puis sachet
local function seal(lot, token)
    local finished = false
    Scene.start({
        point = lot.point, anim = 'kneel', from = lot.point + vec3(0.0, 0.0, 1.0) - GetEntityForwardVector(cache.ped) * 0.6,
        onStop = Nui.close
    })
    Nui.open('casings', {}, {
        onEvent = {
            photo = function()
                PlaySoundFrontend(-1, 'Camera_Shoot', 'Phone_Soundset_Franklin', true)
                return true
            end,
            finish = function(caseRef)
                finished = true
                return lib.callback.await('forensics:casing:collect', false, token, caseRef, streetAt(lot.point))
            end
        },
        onClose = function()
            Scene.stop()
            if not finished then TriggerServerEvent('forensics:cancel') end
            busy = false
        end
    })
end

---Les autres : une douille toutes les 2 secondes, jusqu'à ce qu'ils s'arrêtent
local function pick(lot, start)
    while start do
        local done = lib.progressBar({
            duration = start.seconds * 1000, label = locale('picking'), canCancel = true,
            disable = { move = true, combat = true, car = true }, anim = { dict = config.anim.dict, clip = config.anim.clip }
        })
        if not done then
            TriggerServerEvent('forensics:cancel')
            break
        end

        local result, reason = lib.callback.await('forensics:casing:pick', false, start.token)
        if not result then
            Nui.refuse(reason)
            break
        end
        if not result.more then break end
        start = lib.callback.await('forensics:casing:start', false, lot.id)
        if start and start.seal then
            TriggerServerEvent('forensics:cancel')
            break
        end
    end
    busy = false
end

local function take(lot)
    busy = true
    Prompt.set('casings')
    local start, reason = lib.callback.await('forensics:casing:start', false, lot.id)
    if not start then
        busy = false
        return Nui.refuse(reason)
    end
    if start.seal then seal(lot, start.token) else pick(lot, start) end
end

local function run()
    while #lots > 0 do
        local wait = 250
        local feet = GetEntityCoords(cache.ped)
        local near, nearest

        for _, lot in ipairs(lots) do
            local away = #(lot.point - feet)
            if away < config.range then
                wait = 0
                local alpha = math.floor(255 * math.min(1.0, (config.range - away) / 3.0))
                Decal.draw('casing', lot.point, lot.normal, lot.turn, config.size, config.color, alpha)
                if away < 1.7 and (not nearest or away < nearest) then near, nearest = lot, away end
            end
        end

        local free = near and not busy and not cache.weapon and not cache.vehicle and not Nui.isOpen()
            and not IsEntityDead(cache.ped) and not LocalPlayer.state.isHandcuffed
        if Prompt.set('casings', free and locale('casing_prompt') or nil, 'hand') and IsControlJustPressed(0, 38) then
            CreateThread(function() take(near) end)
        end
        Wait(wait)
    end
    Prompt.set('casings')
    running = false
end

RegisterNetEvent('forensics:casings', function(list)
    Decal.load()
    local known = {}
    for _, lot in ipairs(lots) do known[lot.id] = lot end

    for i, lot in ipairs(list) do
        if known[lot.id] then
            list[i] = known[lot.id]
        else
            lot.point, lot.normal = Decal.settle(lot.coords, 4.0)
            lot.turn = math.rad((joaat(lot.id) & 0xFFFFFFFF) % 360)
        end
    end
    lots = list

    if #lots > 0 and not running then
        running = true
        CreateThread(run)
    end
end)
