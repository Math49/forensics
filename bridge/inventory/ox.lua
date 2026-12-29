-- Adaptateur ox_inventory.
local Random = require 'server.core.random'
local ox = exports.ox_inventory

local Inventory = {}

function Inventory.count(source, item)
    return ox:Search(source, 'count', item) or 0
end

function Inventory.has(source, item)
    return Inventory.count(source, item) > 0
end

---@return { slot: number, name: string, label: string, metadata: table }[]
function Inventory.slots(source, item)
    local found = {}
    for _, data in pairs(ox:Search(source, 'slots', item) or {}) do found[#found + 1] = data end
    return found
end

function Inventory.slot(inventory, slot)
    return ox:GetSlot(inventory, slot)
end

function Inventory.add(source, item, metadata)
    return ox:AddItem(source, item, 1, metadata) and true or false
end

function Inventory.remove(source, item, slot)
    return ox:RemoveItem(source, item, 1, nil, slot) and true or false
end

---Ajoute l'objet, ou le pose au sol si les poches sont pleines.
function Inventory.addOrDrop(source, item, metadata)
    if Inventory.add(source, item, metadata) then return end
    ox:CustomDrop(locale('drop'), { { item, 1, metadata } }, GetEntityCoords(GetPlayerPed(source)))
end

function Inventory.setDurability(source, slot, value)
    ox:SetDurability(source, slot, value)
end

function Inventory.canCarry(source, item)
    return ox:CanCarryItem(source, item, 1) and true or false
end

function Inventory.label(name)
    local item = ox:Items(name)
    return item and item.label or name
end

---Objets d'un joueur dont le nom passe le test
function Inventory.matching(source, accepts)
    local list = {}
    for _, item in pairs(ox:GetInventoryItems(source) or {}) do
        if item and accepts(item.name) then list[#list + 1] = item end
    end
    table.sort(list, function(a, b) return a.slot < b.slot end)
    return list
end

---Seuls les objets non empilables peuvent porter un identifiant.
function Inventory.isUnique(name)
    local item = ox:Items(name)
    return item ~= nil and not item.stack
end

---Identifiant caché d'un objet, créé au premier besoin. Il ne dit rien de ses porteurs.
function Inventory.objectId(inventory, slot)
    local item = ox:GetSlot(inventory, slot)
    if not item or not Inventory.isUnique(item.name) then return end

    local metadata = item.metadata or {}
    if not metadata.fid then
        metadata.fid = Random.hex(16)
        ox:SetMetadata(inventory, slot, metadata)
    end

    return metadata.fid, item
end

---Case d'un objet reçu, retrouvé par son identifiant puis par sa case la plus récente
local function findReceived(inventory, item)
    local last
    for _, data in pairs(ox:Search(inventory, 'slots', item.name) or {}) do
        if item.metadata.fid and data.metadata.fid == item.metadata.fid then return data.slot end
        if not data.metadata.fid and (not last or data.slot > last) then last = data.slot end
    end
    return last
end

---Arme à feu en main, telle que le serveur la connaît
---@return { slot: number, name: string, label: string, serial: string?, ammo: number, ammoName: string }?
function Inventory.currentGun(source)
    local item = ox:GetCurrentWeapon(source)
    local data = item and ox:Items(item.name)
    if not data or not data.ammoname then return end
    return {
        slot = item.slot, name = item.name:upper(), label = data.label, serial = item.metadata.serial,
        ammo = tonumber(item.metadata.ammo) or 0, ammoName = data.ammoname
    }
end

---Armes à munitions, en majuscules
function Inventory.guns()
    local names = {}
    for name, item in pairs(ox:Items()) do
        if item.weapon and item.ammoname then names[#names + 1] = name:upper() end
    end
    return names
end

local function listen(event, handler)
    AddEventHandler(ox:registerHook(event, {}), function(success, payload)
        if success then handler(payload) end
    end)
end

---Objet utilisé ou arme prise en main : handler(source, slot, name)
function Inventory.onUsed(handler)
    listen('usingItem', function(data)
        if data.item then handler(data.source, data.item.slot, data.item.name) end
    end)
end

---Objet passé d'un inventaire à un autre : handler(source, item, move)
function Inventory.onMoved(handler)
    listen('swapItems', function(data)
        if data.fromInventory == data.toInventory or type(data.fromSlot) ~= 'table' then return end

        local toSlot = type(data.toSlot) == 'table' and data.toSlot.slot or data.toSlot
        if not toSlot and data.toType == 'player' then toSlot = findReceived(data.toInventory, data.fromSlot) end

        handler(data.source, data.fromSlot, {
            from = data.fromInventory, fromType = data.fromType,
            to = data.toInventory, toType = data.toType, toSlot = toSlot
        })

        -- Un échange déplace aussi l'objet d'en face.
        if data.action == 'swap' and type(data.toSlot) == 'table' then
            handler(data.source, data.toSlot, {
                from = data.toInventory, fromType = data.toType,
                to = data.fromInventory, toType = data.fromType, toSlot = data.fromSlot.slot
            })
        end
    end)
end

---Coffre de véhicule ouvert : handler(source)
function Inventory.onTrunkOpened(handler)
    listen('openInventory', function(data)
        if data.inventoryType == 'trunk' then handler(data.source) end
    end)
end

return Inventory
