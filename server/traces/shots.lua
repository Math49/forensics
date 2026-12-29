-- Tirs. FiveM ne prévient pas le serveur de chaque tir : le joueur les déclare, le serveur vérifie
-- l'arme en main, les munitions et la cadence. On ne peut donc déclarer que les siens.
local config = require 'config.server'.casings
local Inventory = require 'bridge.inventory.ox'

local Shots = {}

local shooters = {}   -- source = { weapon, ammo, left, lastAt }
local handlers = {}

---Balles que cette arme peut encore avoir tirées. Une recharge en ajoute, un tir en retire.
---@param shooter table
---@return number balles acceptées
function Shots.accept(shooter, weapon, ammo, count, now)
    if type(count) ~= 'number' or count ~= count or count < 1 then return 0 end
    count = math.floor(math.min(count, config.maxBatch))

    if shooter.weapon ~= weapon then
        shooter.weapon, shooter.ammo, shooter.left = weapon, ammo, ammo
    elseif ammo > shooter.ammo then
        shooter.left = math.min(shooter.left + ammo - shooter.ammo, config.maxPending)
    end
    shooter.ammo = ammo

    local pace = math.floor((now - (shooter.lastAt or now - 1000)) / config.fastestShot) + 2
    count = math.min(count, shooter.left, pace)
    if count < 1 then return 0 end
    shooter.left, shooter.lastAt = shooter.left - count, now
    return count
end

---Appelé pour chaque rafale vérifiée : handler(source, gun, count)
function Shots.onFired(handler)
    handlers[#handlers + 1] = handler
end

RegisterNetEvent('forensics:shots', function(count)
    local source = source
    local ped = GetPlayerPed(source)
    local gun = ped ~= 0 and Inventory.currentGun(source)
    if not gun or (GetSelectedPedWeapon(ped) & 0xFFFFFFFF) ~= (joaat(gun.name) & 0xFFFFFFFF) then return end

    shooters[source] = shooters[source] or {}
    count = Shots.accept(shooters[source], ('%s:%s:%s'):format(gun.slot, gun.name, gun.serial or ''), gun.ammo, count, GetGameTimer())
    if count == 0 then return end
    for _, handler in ipairs(handlers) do handler(source, gun, count) end
end)

AddEventHandler('playerDropped', function()
    shooters[source] = nil
end)

return Shots
