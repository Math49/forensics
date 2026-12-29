-- Journal du staff, écrit par lots avec les traces.
local config = require 'config.server'.audit
local Database = require 'server.core.database'

local Audit = {}

local COLUMNS = { 'action', 'actor', 'target', 'data' }
local pending = {}

---@param action string
---@param actor string? citizen_id, vide pour le serveur
---@param target string?
---@param data table?
function Audit.log(action, actor, target, data)
    pending[#pending + 1] = {
        action = action,
        actor = actor,
        target = target,
        data = data and json.encode(data) or nil
    }
end

function Audit.hasChanges()
    return #pending > 0
end

---Retire les lignes en attente et les rend avec leur requête
function Audit.take()
    if #pending == 0 then return end
    local rows = pending
    pending = {}

    local lines, params = Database.values(rows, COLUMNS)
    return rows, {
        query = 'INSERT INTO forensic_audit (action, actor, target, data) VALUES ' .. lines,
        values = params
    }
end

---Remet des lignes dont l'écriture a échoué
function Audit.giveBack(rows)
    for _, row in ipairs(pending) do rows[#rows + 1] = row end
    pending = rows
end

function Audit.purge()
    MySQL.update.await('DELETE FROM forensic_audit WHERE created_at < NOW() - INTERVAL ? DAY', { config.keepDays })
end

function Audit.latest(limit)
    return MySQL.query.await(
        "SELECT DATE_FORMAT(created_at, '%d/%m %H:%i:%s') AS at, action, actor, target, data FROM forensic_audit ORDER BY id DESC LIMIT ?",
        { limit }
    )
end

return Audit
