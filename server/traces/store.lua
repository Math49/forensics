-- Toutes les traces actives, gardées en mémoire et recopiées en base par lots.
local config = require 'config.server'.traces
local Clock = require 'server.core.clock'
local Database = require 'server.core.database'
local Markers = require 'server.core.markers'
local Random = require 'server.core.random'

local Store = {}

local KINDS = { blood = true, print = true, casing = true, chemical = true }
-- Ni usure, ni porteur : intactes jusqu'à la fin d'une demi-vie de leur horloge, puis supprimées.
local LASTING = { casing = true, chemical = true }
local COLUMNS = {
    'id', 'kind', 'citizen_id', 'support', 'support_ref', 'zone', 'x', 'y', 'z', 'bucket',
    'initial_quality', 'clock', 'clock_at_deposit', 'marker_order', 'wiped', 'payload', 'scene'
}
local ROWS_PER_QUERY = 200

local traces = {}
local grid = {}
local supports = {}
local groundCount = 0
local pending = {}   -- id = 'save' | 'delete'

-- Index -----------------------------------------------------------------

local function cellKey(bucket, cx, cy)
    return ('%d:%d:%d'):format(bucket, cx, cy)
end

local function indexOf(trace)
    if trace.support == 'ground' then
        return grid, cellKey(trace.bucket, trace.x // config.cellSize, trace.y // config.cellSize)
    end
    return supports, trace.support .. ':' .. trace.support_ref
end

local function addToIndex(trace)
    local index, key = indexOf(trace)
    index[key] = index[key] or {}
    index[key][trace.id] = trace
    traces[trace.id] = trace
    if trace.support == 'ground' then groundCount = groundCount + 1 end
end

local function removeFromIndex(trace)
    local index, key = indexOf(trace)
    index[key][trace.id] = nil
    if not next(index[key]) then index[key] = nil end
    traces[trace.id] = nil
    if trace.support == 'ground' then groundCount = groundCount - 1 end
end

-- Lecture ---------------------------------------------------------------

---Qualité actuelle, calculée à la demande.
function Store.quality(trace)
    -- Jamais négatif : après une coupure brutale, l'horloge peut avoir quelques secondes de retard.
    local wear = math.max(0, Clock.now(trace.clock) - trace.clock_at_deposit)
    if LASTING[trace.kind] then return wear < 1 and 100.0 or 0.0 end
    return trace.initial_quality * 0.5 ^ wear
end

---Temps restant d'une trace sans usure, de 100 à 0
function Store.left(trace)
    return math.max(0, 100 * (1 - Clock.now(trace.clock) + trace.clock_at_deposit))
end

function Store.get(id)
    return traces[id]
end

---Traces au sol autour d'un point
function Store.near(coords, radius, bucket, kind)
    local found = {}
    local size = config.cellSize

    for cx = (coords.x - radius) // size, (coords.x + radius) // size do
        for cy = (coords.y - radius) // size, (coords.y + radius) // size do
            for _, trace in pairs(grid[cellKey(bucket, cx, cy)] or {}) do
                if (not kind or trace.kind == kind) and #(vec3(trace.x, trace.y, trace.z) - coords) <= radius then
                    found[#found + 1] = trace
                end
            end
        end
    end

    return found
end

---Traces d'un véhicule ou d'un objet
function Store.on(support, ref, kind)
    local found = {}
    for _, trace in pairs(supports[support .. ':' .. ref] or {}) do
        if not kind or trace.kind == kind then found[#found + 1] = trace end
    end
    return found
end

function Store.each(handler)
    for _, trace in pairs(traces) do handler(trace) end
end

function Store.count()
    local total = 0
    for _ in pairs(traces) do total = total + 1 end
    return total, groundCount
end

-- Écriture --------------------------------------------------------------

function Store.remove(id)
    local trace = traces[id]
    if not trace then return false end
    removeFromIndex(trace)
    pending[id] = 'delete'
    return true
end

local function evictWorst()
    local list = {}
    for _, trace in pairs(traces) do
        if trace.support == 'ground' then
            -- Une trace sans usure est classée selon le temps qu'il lui reste.
            local quality = LASTING[trace.kind] and Store.left(trace) or Store.quality(trace)
            list[#list + 1] = { id = trace.id, quality = quality }
        end
    end
    table.sort(list, function(a, b) return a.quality < b.quality end)
    for i = 1, math.min(config.evictBatch, #list) do Store.remove(list[i].id) end
end

---Dépose une trace. À n'appeler qu'avec des valeurs établies par le serveur.
---@param data { kind: string, citizenId: string?, support: string, ref: string?, zone: string?, coords: vector3?, bucket: number?, quality: number, clock: string, payload: table?, scene: number? }
function Store.add(data)
    assert(KINDS[data.kind], 'type de trace inconnu')
    assert(Clock.exists(data.clock), 'horloge inconnue')
    assert(LASTING[data.kind] or data.citizenId, 'porteur manquant')

    if data.support == 'ground' then
        assert(data.coords, 'position manquante')
        if groundCount >= config.maxGround then evictWorst() end
    else
        assert(data.support == 'vehicle' or data.support == 'item', 'support inconnu')
        assert(data.ref, 'référence du support manquante')
    end

    local coords = data.coords
    local trace = {
        id = Random.hex(16),
        kind = data.kind,
        citizen_id = data.citizenId,
        support = data.support,
        support_ref = data.ref,
        zone = data.zone,
        x = coords and coords.x + 0.0,
        y = coords and coords.y + 0.0,
        z = coords and coords.z + 0.0,
        bucket = data.bucket or 0,
        initial_quality = math.max(0, math.min(100, data.quality)) + 0.0,
        clock = data.clock,
        clock_at_deposit = Clock.now(data.clock),
        marker_order = not LASTING[data.kind] and Markers.newOrder() or nil,
        wiped = false,
        payload = data.payload,
        scene = data.scene
    }

    addToIndex(trace)
    pending[trace.id] = 'save'
    return trace
end

---Multiplie la qualité : chiffon, nouveau porteur sur un objet…
function Store.scale(id, factor)
    local trace = traces[id]
    if not trace then return false end
    trace.initial_quality = trace.initial_quality * factor
    pending[id] = 'save'
    return true
end

---Fixe la qualité actuelle : nettoyage raté
function Store.setQuality(id, quality)
    local trace = traces[id]
    if not trace then return false end
    trace.initial_quality, trace.clock_at_deposit = quality + 0.0, Clock.now(trace.clock)
    pending[id] = 'save'
    return true
end

---Change d'horloge sans changer la qualité actuelle : sang finalement à l'abri
function Store.setClock(id, clock)
    local trace = traces[id]
    if not trace or trace.clock == clock then return end
    trace.initial_quality = Store.quality(trace)
    trace.clock, trace.clock_at_deposit = clock, Clock.now(clock)
    pending[id] = 'save'
end

---À appeler après avoir modifié wiped ou payload
function Store.touch(id)
    if traces[id] then pending[id] = 'save' end
end

function Store.sweep()
    for id, trace in pairs(traces) do
        if Store.quality(trace) < config.removeBelow then Store.remove(id) end
    end
end

---Efface les traces posées par /forensics trace
function Store.removeTests()
    local removed = 0
    for id, trace in pairs(traces) do
        if trace.payload and trace.payload.test and Store.remove(id) then removed = removed + 1 end
    end
    return removed
end

-- Base ------------------------------------------------------------------

function Store.load()
    local rows = MySQL.query.await('SELECT ' .. table.concat(COLUMNS, ',') .. ' FROM forensic_traces')

    for _, row in ipairs(rows) do
        row.wiped = row.wiped == true or row.wiped == 1
        if type(row.payload) == 'string' then row.payload = json.decode(row.payload) end

        if Clock.exists(row.clock) then
            addToIndex(row)
        else
            lib.print.warn(('trace %s ignorée : horloge %s absente des réglages'):format(row.id, row.clock))
        end
    end

    Store.sweep()
end

function Store.hasChanges()
    return next(pending) ~= nil
end

---Retire les changements en attente et les rend avec leurs requêtes
function Store.take()
    local taken, saves, deletes, queries = pending, {}, {}, {}
    pending = {}

    for id, change in pairs(taken) do
        local trace = traces[id]
        if change == 'save' and trace then
            local row = {}
            for _, column in ipairs(COLUMNS) do row[column] = trace[column] end
            row.payload = trace.payload and json.encode(trace.payload) or nil
            saves[#saves + 1] = row
        elseif change == 'delete' then
            deletes[#deletes + 1] = id
        end
    end

    for from = 1, #saves, ROWS_PER_QUERY do
        local lines, params = Database.values(table.move(saves, from, math.min(#saves, from + ROWS_PER_QUERY - 1), 1, {}), COLUMNS)
        queries[#queries + 1] = {
            query = 'INSERT INTO forensic_traces (' .. table.concat(COLUMNS, ',') .. ') VALUES ' .. lines
                .. ' ON DUPLICATE KEY UPDATE initial_quality = VALUES(initial_quality), wiped = VALUES(wiped), clock = VALUES(clock), clock_at_deposit = VALUES(clock_at_deposit), payload = VALUES(payload), scene = VALUES(scene)',
            values = params
        }
    end

    for from = 1, #deletes, ROWS_PER_QUERY do
        local ids = table.move(deletes, from, math.min(#deletes, from + ROWS_PER_QUERY - 1), 1, {})
        queries[#queries + 1] = {
            query = 'DELETE FROM forensic_traces WHERE id IN (' .. ('?,'):rep(#ids):sub(1, -2) .. ')',
            values = ids
        }
    end

    return taken, queries
end

---Remet des changements dont l'écriture a échoué, sans écraser les plus récents
function Store.giveBack(taken)
    for id, change in pairs(taken) do
        pending[id] = pending[id] or change
    end
end

return Store
