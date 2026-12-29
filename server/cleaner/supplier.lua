-- Fournisseur des nettoyeurs : stock limité par semaine, un numéro de lot par bidon.
local config = require 'config.server'.supplier
local Audit = require 'server.core.audit'
local Framework = require 'bridge.framework.esx'
local Guard = require 'server.core.guard'
local Inventory = require 'bridge.inventory.ox'
local Stations = require 'server.registry.stations'

local Supplier = {}

local products = {}
for _, product in ipairs(config.products) do products[product.item] = product end

local LETTERS = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'
local sold = {}   -- semaine = { objet = nombre }

---Numéro de semaine, du lundi au dimanche
function Supplier.week(at)
    return ((at or os.time()) + 3 * 86400) // 604800
end

function Supplier.left(item, week)
    local product = products[item]
    if not product or not product.weekly then return end
    week = week or Supplier.week()
    return math.max(0, product.weekly - (sold[week] and sold[week][item] or 0))
end

local function count(item, week, change)
    sold[week] = sold[week] or {}
    sold[week][item] = (sold[week][item] or 0) + change
end

---Réserve un bidon sur le stock de la semaine et lui donne son numéro de lot
function Supplier.reserve(item, buyer, at)
    at = at or os.time()
    local week = Supplier.week(at)
    if Supplier.left(item, week) == 0 then return nil, 'out_of_stock' end
    count(item, week, 1)

    for _ = 1, 5 do
        local lot = {}
        for i = 1, 6 do
            local n = math.random(#LETTERS)
            lot[i] = LETTERS:sub(n, n)
        end
        lot = 'L-' .. table.concat(lot)
        local ok, id = pcall(MySQL.insert.await, 'INSERT INTO forensic_supplies (lot, product, buyer, week, sold_at) VALUES (?, ?, ?, ?, ?)', { lot, item, buyer, week, at })
        if ok and id then return lot end
    end
    count(item, week, -1)
    return nil, 'default'
end

---Annule une réservation non payée
function Supplier.release(lot, item, week)
    MySQL.update.await('DELETE FROM forensic_supplies WHERE lot = ?', { lot })
    count(item, week, -1)
end

---Ce que le fournisseur accepte de dire à la police : le produit et la date, jamais l'acheteur
function Supplier.trace(lot)
    if type(lot) ~= 'string' then return end
    lot = lot:upper():gsub('[^A-Z0-9]', '')
    if #lot == 7 then lot = lot:sub(2) end
    local row = #lot == 6 and MySQL.single.await('SELECT lot, product, sold_at FROM forensic_supplies WHERE lot = ?', { 'L-' .. lot })
    if not row then return end
    return { lot = row.lot, product = row.product, at = os.date('%d/%m/%Y %H:%M', row.sold_at) }
end

function Supplier.load()
    for _, row in ipairs(MySQL.query.await('SELECT product, COUNT(*) AS total FROM forensic_supplies WHERE week = ? GROUP BY product', { Supplier.week() })) do
        count(row.product, Supplier.week(), row.total)
    end
end

local function check(source, action, station)
    station = Stations.get(station, 'supplier')
    if not station then return nil, 'invalid_target' end
    return Guard.check(source, action, station.coords)
end

local function shelf()
    local list = {}
    for i, product in ipairs(config.products) do
        list[i] = { item = product.item, label = Inventory.label(product.item), price = product.price, weekly = product.weekly, left = Supplier.left(product.item), uses = product.uses }
    end
    return list
end

lib.callback.register('forensics:supplier:state', function(source, station)
    local player, reason = check(source, 'supplier', station)
    if player then return { name = config.label, products = shelf() } end
    if reason ~= 'wrong_job' then return nil, reason end
    player, reason = check(source, 'supplier_lot', station)
    if not player then return nil, reason end
    return { name = config.label, police = true }
end)

lib.callback.register('forensics:supplier:buy', function(source, station, item)
    local player, reason = check(source, 'supplier', station)
    if not player then return nil, reason end
    local product = type(item) == 'string' and products[item]
    if not product then return nil, 'invalid_target' end
    if not Inventory.canCarry(source, item) then return nil, 'pockets_full' end

    local metadata, lot, refused
    local week = Supplier.week()
    if product.weekly then
        lot, refused = Supplier.reserve(item, player.citizenId)
        if not lot then return nil, refused end
        metadata = { lot = lot, durability = 100, description = locale('lot_description', lot, config.label) }
    end

    if not Framework.charge(player.citizenId, config.account, product.price) then
        if lot then Supplier.release(lot, item, week) end
        return nil, 'no_money'
    end
    if not Inventory.add(source, item, metadata) then
        if lot then Supplier.release(lot, item, week) end
        Framework.pay(player.citizenId, config.account, product.price)
        return nil, 'pockets_full'
    end

    Audit.log('supply_bought', player.citizenId, lot, { item = item, price = product.price })
    return { products = shelf(), lot = lot }
end)

lib.callback.register('forensics:supplier:lot', function(source, station, lot)
    local player, reason = check(source, 'supplier_lot', station)
    if not player then return nil, reason end
    local found = Supplier.trace(lot)
    if not found then return nil, 'unknown_lot' end
    found.product = Inventory.label(found.product)
    Audit.log('lot_traced', player.citizenId, found.lot)
    return found
end)

return Supplier
