-- Déclare les tirs du joueur, par petites rafales. Le serveur vérifie l'arme et les munitions.
local Wash = require 'client.wash'

local function send(count)
    TriggerServerEvent('forensics:shots', count)
    Wash.fired()
end

local function watch(weapon)
    local ammo = GetAmmoInPedWeapon(cache.ped, weapon)
    local count, firstAt, lastAt, firedAt = 0, 0, 0, -1000

    while cache.weapon == weapon do
        local now, left = GetGameTimer(), GetAmmoInPedWeapon(cache.ped, weapon)
        if IsPedShooting(cache.ped) then firedAt = now end

        -- Une baisse sans tir est un rechargement ou un rangement.
        if left < ammo and now - firedAt < 250 then
            if count == 0 then firstAt = now end
            count, lastAt = count + ammo - left, now
        end
        ammo = left

        if count > 0 and (now - lastAt > 120 or now - firstAt > 400) then
            send(count)
            count = 0
        end
        Wait(0)
    end
    if count > 0 then send(count) end
end

local function start(weapon)
    if weapon and GetWeaponDamageType(weapon) == 3 then CreateThread(function() watch(weapon) end) end
end

lib.onCache('weapon', function(weapon) SetTimeout(0, function() start(weapon) end) end)
start(cache.weapon)
