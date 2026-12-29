-- Contrats de nettoyage : demande, négociation, argent bloqué, équipe, paiement.
-- Le client ne voit jamais les nettoyeurs, et eux ne connaissent pas son nom.
local config = require 'config.server'.contracts
local access = require 'config.server'.access
local Audit = require 'server.core.audit'
local Framework = require 'bridge.framework.esx'
local Guard = require 'server.core.guard'
local Samples = require 'server.evidence.samples'

local Contracts = {}

Contracts.ROLES = { lookout = true, floor = true, vehicle = true, casings = true }

local contracts = {}   -- demandes ouvertes, chantiers en cours, et argent encore dû
local COLUMNS = 'client, street, x, y, z, details, price, price_by, negotiator, status, team, due, created_at, accepted_at, closed_at'

local function save(contract)
    MySQL.update.await('UPDATE forensic_contracts SET price = ?, price_by = ?, negotiator = NULLIF(?, \'\'), status = ?, team = ?, due = ?, accepted_at = NULLIF(?, 0), closed_at = NULLIF(?, 0) WHERE id = ?', {
        contract.price, contract.priceBy, contract.negotiator or '', contract.status, json.encode(contract.team), json.encode(contract.due),
        contract.acceptedAt or 0, contract.closedAt or 0, contract.id
    })
end

local function isCleaner(player)
    local grade = access.contracts.jobs[player.job]
    return grade ~= nil and player.grade >= grade
end

---Prévient les personnes concernées que leur écran a changé
local function changed(contract, text, kind)
    for _, source in ipairs(Framework.getSources()) do
        local player = Framework.getPlayer(source)
        if player then
            if player.citizenId == contract.client then
                TriggerClientEvent('forensics:contracts', source)
                if text and kind ~= 'cleaners' then Framework.notify(source, 'inform', text) end
            elseif isCleaner(player) then
                TriggerClientEvent('forensics:contracts', source)
                if text and kind == 'cleaners' then Framework.notify(source, 'inform', text) end
            end
        end
    end
end

local function member(contract, citizenId)
    for i, person in ipairs(contract.team) do
        if person.id == citizenId then return person, i end
    end
end

---Verse ce qui est dû aux personnes connectées. Le reste attend leur retour.
local function settle(contract)
    local paid = {}
    for citizenId, amount in pairs(contract.due) do
        if Framework.sourceOf(citizenId) then paid[citizenId] = amount end
    end
    if not next(paid) then return end

    -- Écrit avant de payer : une coupure ne peut pas verser deux fois.
    for citizenId in pairs(paid) do contract.due[citizenId] = nil end
    save(contract)
    for citizenId, amount in pairs(paid) do
        if Framework.pay(citizenId, config.account, amount) then
            Framework.notify(Framework.sourceOf(citizenId), 'success', locale('contract_paid', amount))
        else
            contract.due[citizenId] = (contract.due[citizenId] or 0) + amount
            save(contract)
        end
    end
end

local function close(contract, status, due)
    contract.status, contract.closedAt, contract.due = status, os.time(), due or {}
    save(contract)
    settle(contract)
    if not next(contract.due) then contracts[contract.id] = nil end
end

---@param player ForensicPlayer
---@param request { coords: vector3, street: string?, details: string?, price: number }
function Contracts.create(player, request)
    local price = math.tointeger(tonumber(request.price))
    if not price or price < config.minPrice or price > config.maxPrice then return nil, 'bad_price' end
    for _, contract in pairs(contracts) do
        if contract.client == player.citizenId and (contract.status == 'open' or contract.status == 'working' or contract.status == 'creating') then return nil, 'contract_exists' end
    end

    local contract = {
        client = player.citizenId, coords = request.coords, street = Samples.cleanText(request.street, 60) or '-',
        details = Samples.cleanText(request.details, 200) or '', price = price, priceBy = 'client', status = 'creating',
        team = {}, due = {}, createdAt = os.time()
    }
    -- Réservé avant l'écriture : un double clic ne crée pas deux demandes.
    contracts[contract] = contract
    local ok, id = pcall(MySQL.insert.await, 'INSERT INTO forensic_contracts (client, street, x, y, z, details, price, price_by, status, team, due, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)', {
        contract.client, contract.street, contract.coords.x, contract.coords.y, contract.coords.z, contract.details, price, 'client', 'open', '[]', '{}', contract.createdAt
    })
    contracts[contract] = nil
    if not ok or not id then return nil, 'default' end

    contract.id, contract.status = id, 'open'
    contracts[id] = contract
    Audit.log('contract_created', player.citizenId, tostring(id), { price = price, street = contract.street })
    changed(contract, locale('contract_new', contract.street), 'cleaners')
    return contract
end

local function open(id)
    local contract = contracts[id]
    if not contract or contract.status ~= 'open' or contract.busy then return nil end
    return contract
end

---@param side 'client' | 'cleaner'
local function maySpeak(contract, player, side)
    if side == 'client' then return contract.client == player.citizenId end
    return contract.client ~= player.citizenId
end

function Contracts.propose(player, side, id, price)
    local contract = open(id)
    if not contract or not maySpeak(contract, player, side) then return nil, 'contract_gone' end
    price = math.tointeger(tonumber(price))
    if not price or price < config.minPrice or price > config.maxPrice then return nil, 'bad_price' end

    contract.price, contract.priceBy = price, side
    if side == 'cleaner' then contract.negotiator = player.citizenId end
    save(contract)
    Audit.log('contract_price', player.citizenId, tostring(id), { price = price })
    changed(contract, locale('contract_offer', price), side == 'client' and 'cleaners' or nil)
    return true
end

local function join(contract, player, role)
    contract.team[#contract.team + 1] = { id = player.citizenId, name = player.name, role = Contracts.ROLES[role] and role or 'floor' }
end

---Accepte le dernier prix de l'autre partie. L'argent quitte le compte du client et reste bloqué.
function Contracts.accept(player, side, id, price)
    local contract = open(id)
    if not contract or not maySpeak(contract, player, side) then return nil, 'contract_gone' end
    -- Le prix affiché a pu changer entre-temps.
    if contract.priceBy == side or contract.price ~= price then return nil, 'price_changed' end

    contract.busy = true
    local paid, reason = Framework.charge(contract.client, config.account, contract.price)
    contract.busy = nil
    if not paid then
        return nil, side == 'client' and 'no_money' or reason == 'away' and 'client_away' or 'client_broke'
    end

    contract.status, contract.acceptedAt = 'working', os.time()
    if side == 'cleaner' then join(contract, player) end
    save(contract)
    Audit.log('contract_accepted', player.citizenId, tostring(id), { price = contract.price })
    changed(contract, locale('contract_accepted', contract.price), side == 'client' and 'cleaners' or nil)
    return true
end

function Contracts.join(player, id, role)
    local contract = contracts[id]
    if not contract or contract.status ~= 'working' or contract.client == player.citizenId then return nil, 'contract_gone' end

    local person = member(contract, player.citizenId)
    if person then
        person.role = Contracts.ROLES[role] and role or person.role
    else
        if #contract.team >= config.maxTeam then return nil, 'team_full' end
        join(contract, player, role)
    end
    save(contract)
    changed(contract)
    return true
end

---Quitter l'équipe. Si personne ne reste, le client est remboursé.
function Contracts.leave(player, id)
    local contract = contracts[id]
    if not contract or contract.status ~= 'working' then return nil, 'contract_gone' end
    local _, index = member(contract, player.citizenId)
    if not index then return nil, 'contract_gone' end

    table.remove(contract.team, index)
    Audit.log('contract_left', player.citizenId, tostring(id))
    if #contract.team == 0 then
        close(contract, 'cancelled', { [contract.client] = contract.price })
        changed(contract, locale('contract_dropped'))
    else
        save(contract)
        changed(contract)
    end
    return true
end

function Contracts.cancel(player, id)
    local contract = open(id)
    if not contract or contract.client ~= player.citizenId then return nil, 'contract_gone' end
    close(contract, 'cancelled')
    Audit.log('contract_cancelled', player.citizenId, tostring(id))
    changed(contract)
    return true
end

local function isNear(contract, coords, distance)
    return #(vec2(contract.coords.x, contract.coords.y) - vec2(coords.x, coords.y)) <= distance
end

---Fin déclarée par l'équipe, sur place. Rien n'est dit au client de ce qu'il reste.
function Contracts.finish(player, id, coords)
    local contract = contracts[id]
    if not contract or contract.status ~= 'working' or not member(contract, player.citizenId) then return nil, 'contract_gone' end
    if #contract.team < config.minTeam then return nil, 'team_small' end
    if not isNear(contract, coords, config.radius) then return nil, 'too_far' end

    local share, due = contract.price // #contract.team, {}
    for i, person in ipairs(contract.team) do
        due[person.id] = share + (i == 1 and contract.price % #contract.team or 0)
    end
    close(contract, 'done', due)
    Audit.log('contract_done', player.citizenId, tostring(id), { price = contract.price, team = #contract.team })
    changed(contract, locale('contract_done'))
    return true
end

---Ce nettoyeur a-t-il un chantier en cours ici ?
function Contracts.covers(citizenId, coords)
    for _, contract in pairs(contracts) do
        if contract.status == 'working' and #contract.team >= config.minTeam and member(contract, citizenId) and isNear(contract, coords, config.radius) then
            return true
        end
    end
    return false
end

---Ce qu'un joueur a le droit de voir
function Contracts.view(player, side)
    local list = {}
    for _, contract in pairs(contracts) do
        local own = contract.client == player.citizenId
        local running = contract.status == 'open' or contract.status == 'working'
        if running and (side == 'client') == own then
            local mine = member(contract, player.citizenId) ~= nil
            local entry = {
                id = contract.id, street = contract.street, details = contract.details, price = contract.price,
                status = contract.status, priceBy = contract.priceBy, at = os.date('%d/%m %H:%M', contract.createdAt), mine = mine
            }
            if side == 'cleaner' then
                entry.team = {}
                for i, person in ipairs(contract.team) do
                    entry.team[i] = { name = person.name, role = person.role, me = person.id == player.citizenId }
                end
                -- Le point exact n'est donné qu'à l'équipe engagée.
                if mine then entry.coords = { x = contract.coords.x, y = contract.coords.y } end
            end
            list[#list + 1] = entry
        end
    end
    table.sort(list, function(a, b) return a.id > b.id end)
    return list
end

function Contracts.sweep()
    local now, late = os.time(), {}
    for _, contract in pairs(contracts) do
        if contract.id and not contract.busy then late[#late + 1] = contract end
    end
    for _, contract in ipairs(late) do
        if contract.status == 'open' and now - contract.createdAt > config.openMinutes * 60 then
            close(contract, 'expired')
            changed(contract, locale('contract_expired'))
        elseif contract.status == 'working' and now - contract.acceptedAt > config.workMinutes * 60 then
            close(contract, 'expired', { [contract.client] = contract.price })
            changed(contract, locale('contract_refunded'))
        end
    end
end

function Contracts.load()
    MySQL.update.await('DELETE FROM forensic_contracts WHERE closed_at < ? AND due IN (\'{}\', \'[]\')', { os.time() - config.keepDays * 86400 })
    for _, row in ipairs(MySQL.query.await('SELECT id, ' .. COLUMNS .. ' FROM forensic_contracts WHERE closed_at IS NULL OR due NOT IN (\'{}\', \'[]\')')) do
        contracts[row.id] = {
            id = row.id, client = row.client, street = row.street, coords = vec3(row.x + 0.0, row.y + 0.0, row.z + 0.0), details = row.details,
            price = row.price, priceBy = row.price_by, negotiator = row.negotiator, status = row.status,
            team = json.decode(row.team), due = json.decode(row.due),
            createdAt = row.created_at, acceptedAt = row.accepted_at, closedAt = row.closed_at
        }
    end
end

---Verse à un joueur qui revient ce qui l'attendait
function Contracts.payBack(citizenId)
    for _, contract in pairs(contracts) do
        if contract.due[citizenId] then
            SetTimeout(0, function()
                settle(contract)
                if contract.closedAt and not next(contract.due) then contracts[contract.id] = nil end
            end)
        end
    end
end

function Contracts.start()
    CreateThread(function()
        while true do
            Wait(60000)
            Contracts.sweep()
        end
    end)
end

-- Écran ------------------------------------------------------------------

---@return ForensicPlayer? player, string sideOrReason
local function enter(source)
    local player, reason = Guard.check(source, 'contracts')
    if player then return player, 'cleaner' end
    if reason ~= 'wrong_job' and reason ~= 'off_duty' then return nil, reason end
    player, reason = Guard.check(source, 'contract_client')
    return player, player and 'client' or reason
end

lib.callback.register('forensics:contracts:state', function(source)
    local player, side = enter(source)
    if not player then return nil, side end
    return { side = side, list = Contracts.view(player, side), minPrice = config.minPrice, maxPrice = config.maxPrice, minTeam = config.minTeam, maxTeam = config.maxTeam }
end)

lib.callback.register('forensics:contracts:create', function(source, request)
    local player, side = enter(source)
    if not player then return nil, side end
    if side ~= 'client' or type(request) ~= 'table' then return nil, 'invalid_target' end

    -- « Ici » est lu par le serveur. Un repère de carte ne donne que le lieu du rendez-vous.
    local coords = GetEntityCoords(GetPlayerPed(source))
    local at = request.coords
    if at ~= nil then
        if type(at) ~= 'vector3' or #at ~= #at or #at > 20000.0 then return nil, 'invalid_target' end
        coords = at
    end
    local contract, reason = Contracts.create(player, { coords = coords, street = request.street, details = request.details, price = request.price })
    if not contract then return nil, reason end
    return true
end)

for name, action in pairs({
    propose = function(player, side, id, price) return Contracts.propose(player, side, id, price) end,
    accept = function(player, side, id, price) return Contracts.accept(player, side, id, price) end,
    cancel = function(player, _, id) return Contracts.cancel(player, id) end,
    join = function(player, side, id, role)
        if side ~= 'cleaner' then return nil, 'wrong_job' end
        return Contracts.join(player, id, role)
    end,
    leave = function(player, _, id) return Contracts.leave(player, id) end,
    finish = function(player, _, id) return Contracts.finish(player, id, GetEntityCoords(GetPlayerPed(player.source))) end
}) do
    lib.callback.register('forensics:contracts:' .. name, function(source, id, value)
        local player, side = enter(source)
        if not player then return nil, side end
        return action(player, side, id, value)
    end)
end

return Contracts
