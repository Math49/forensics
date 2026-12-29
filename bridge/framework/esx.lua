-- Adaptateur ESX. Pour un autre framework, réécrire ce fichier avec les mêmes fonctions.
local ESX = exports.es_extended:getSharedObject()

local Framework = {}

---@class ForensicPlayer
---@field source number
---@field citizenId string
---@field name string
---@field job string
---@field grade number
---@field onDuty boolean
---@field birthdate string?
---@field height string?
---@field phone string?

---@return ForensicPlayer?
function Framework.getPlayer(source)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer then return end

    local job = xPlayer.getJob()

    return {
        source = source,
        citizenId = xPlayer.identifier,
        name = xPlayer.getName(),
        job = job.name,
        grade = tonumber(job.grade) or 0,
        onDuty = job.onDuty == true,
        birthdate = xPlayer.get('dateofbirth'),
        height = tostring(xPlayer.get('height') or ''),
        phone = tostring(xPlayer.get('phoneNumber') or xPlayer.get('phone_number') or '')
    }
end

---@return number[]
function Framework.getSources()
    local sources = {}
    for _, xPlayer in pairs(ESX.GetExtendedPlayers()) do
        sources[#sources + 1] = xPlayer.source
    end
    return sources
end

---@param kind 'success' | 'error' | 'inform'
function Framework.notify(source, kind, text)
    TriggerClientEvent('ox_lib:notify', source, { type = kind, title = locale('title'), description = text })
end

---@return number? source, seulement si ce personnage est connecté
function Framework.sourceOf(citizenId)
    local xPlayer = ESX.GetPlayerFromIdentifier(citizenId)
    return xPlayer and xPlayer.source or nil
end

---Noms de personnages, connectés ou non
---@param ids table<string, any> identifiants en clés
---@return table<string, string>
function Framework.names(ids)
    local list, names = {}, {}
    for id in pairs(ids) do list[#list + 1] = id end
    if #list == 0 then return names end
    local rows = MySQL.query.await('SELECT identifier, firstname, lastname FROM users WHERE identifier IN (' .. ('?,'):rep(#list):sub(1, -2) .. ')', list)
    for _, row in ipairs(rows) do
        local name = ((row.firstname or '') .. ' ' .. (row.lastname or '')):match('^%s*(.-)%s*$')
        if name ~= '' then names[row.identifier] = name end
    end
    return names
end

---@param like string motif SQL
---@return string[] identifiants, 50 au plus
function Framework.findByName(like)
    local ids = {}
    for i, row in ipairs(MySQL.query.await("SELECT identifier FROM users WHERE CONCAT_WS(' ', firstname, lastname) LIKE ? LIMIT 50", { like })) do
        ids[i] = row.identifier
    end
    return ids
end

---@return boolean paid, string? reason 'away' ou 'broke'
function Framework.charge(citizenId, account, amount)
    local xPlayer = ESX.GetPlayerFromIdentifier(citizenId)
    if not xPlayer then return false, 'away' end
    if (xPlayer.getAccount(account)?.money or 0) < amount then return false, 'broke' end
    xPlayer.removeAccountMoney(account, amount, 'forensics')
    return true
end

---@return boolean vrai si l'argent a été versé
function Framework.pay(citizenId, account, amount)
    local xPlayer = ESX.GetPlayerFromIdentifier(citizenId)
    if not xPlayer then return false end
    xPlayer.addAccountMoney(account, amount, 'forensics')
    return true
end

---Crée le métier s'il manque. Un métier existant n'est jamais modifié.
function Framework.ensureJob(name, label, grades)
    if ESX.DoesJobExist(name, 0) then return end
    ESX.CreateJob(name, label, grades)
end

---@return boolean vrai si ce véhicule appartient à un joueur ou à un métier
function Framework.isVehicleOwned(plate)
    return MySQL.scalar.await('SELECT 1 FROM owned_vehicles WHERE TRIM(plate) = ? LIMIT 1', { plate }) ~= nil
end

function Framework.onLoaded(handler)
    AddEventHandler('esx:playerLoaded', function(source)
        handler(source)
    end)
end

return Framework
