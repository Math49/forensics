-- Se laver les mains : à un lavabo, ou en nageant.
local config = require 'config.client'.wash
local Nui = require 'client.nui'

local Wash = {}

local dirtyUntil = 0
local watching = false
local washing = false

local function wash(options)
    if washing then return end
    washing = true
    local token, reason = lib.callback.await('forensics:wash:start', false)
    if not token then
        washing = false
        if not options.quiet then Nui.refuse(reason) end
        return
    end

    local done
    if options.quiet then
        Wait(config.seconds * 1000)
        done = IsPedSwimming(cache.ped)
    else
        done = lib.progressBar({
            duration = config.seconds * 1000, label = locale('washing'), canCancel = true,
            disable = { move = true, combat = true, car = true }, anim = { dict = config.anim.dict, clip = config.anim.clip }
        })
    end

    if not done then
        TriggerServerEvent('forensics:cancel')
    elseif lib.callback.await('forensics:wash:finish', false, token) then
        dirtyUntil = 0
        if not options.quiet then lib.notify({ type = 'success', title = locale('title'), description = locale('washed') }) end
    end
    washing = false
end

---Après un tir, l'eau est surveillée le temps que durent les résidus
function Wash.fired()
    dirtyUntil = GetGameTimer() + config.watchMinutes * 60000
    if watching then return end
    watching = true
    CreateThread(function()
        while GetGameTimer() < dirtyUntil do
            Wait(2000)
            if IsPedSwimming(cache.ped) and not Nui.isOpen() then wash({ quiet = true }) end
        end
        watching = false
    end)
end

exports.ox_target:addModel(config.sinks, {
    name = 'forensics:wash', label = locale('target_wash'), icon = 'fa-solid fa-hands-bubbles', distance = 1.8,
    onSelect = function() wash({}) end
})

return Wash
