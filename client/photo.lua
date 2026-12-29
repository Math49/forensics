-- Portrait d'une personne, pris par le jeu puis réduit par l'interface.
local Photo = {}

local waiting
local busy = false

---Le portrait fin d'abord, puis l'ordinaire si le jeu ne le rend pas
local function register(ped)
    for _, start in ipairs({ RegisterPedheadshot_3, RegisterPedheadshot }) do
        local handle = start(ped)
        local limit = GetGameTimer() + 2500
        repeat
            if IsPedheadshotReady(handle) and IsPedheadshotValid(handle) then return handle end
            Wait(50)
        until GetGameTimer() > limit
        UnregisterPedheadshot(handle)
    end
end

local function shoot(ped)
    local handle = register(ped)
    if not handle then return end

    local request = promise.new()
    waiting = request
    SendNUIMessage({ action = 'headshot', data = GetPedheadshotTxdString(handle) })
    SetTimeout(3000, function() request:resolve(false) end)

    local image = Citizen.Await(request)
    UnregisterPedheadshot(handle)
    return image or nil
end

---Une photo ratée ne bloque jamais le geste : la fiche est créée sans elle.
---@return string? image JPEG encodée
function Photo.take(ped)
    if not ped or not DoesEntityExist(ped) or busy then return end
    busy = true
    local ok, image = pcall(shoot, ped)
    busy, waiting = false, nil
    if not ok then print(('photo impossible : %s'):format(image)) end
    return ok and image or nil
end

RegisterNUICallback('headshot', function(body, reply)
    reply(true)
    if waiting then waiting:resolve(type(body) == 'table' and body.image or false) end
end)

return Photo
