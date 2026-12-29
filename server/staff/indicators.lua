-- Les cinq indicateurs d'équilibrage de la conception, comparés à leur cible.
local config = require 'config.server'.measure
local Audit = require 'server.core.audit'
local Scenes = require 'server.staff.scenes'

local Indicators = {}

local ORDER = { 'names', 'unusable', 'cleaned', 'registry', 'work' }
local RESET = 'measure_reset'

local since = 0   -- début de la mesure

function Indicators.load()
    since = tonumber(MySQL.scalar.await([[
        SELECT GREATEST(
            COALESCE((SELECT MAX(UNIX_TIMESTAMP(created_at)) FROM forensic_audit WHERE action = ?), 0),
            COALESCE((SELECT UNIX_TIMESTAMP(applied_at) FROM forensic_migrations WHERE name = '005_reglage'), 0))
    ]], { RESET })) or 0
end

---Repart de zéro après un changement de réglage. Aucune donnée n'est effacée.
function Indicators.reset(staffId)
    since = os.time()
    Audit.log(RESET, staffId)
end

local function median(list)
    if #list == 0 then return end
    table.sort(list)
    local middle = #list // 2
    return #list % 2 == 1 and list[middle + 1] or (list[middle] + list[middle + 1]) / 2
end

---Indicateurs tirés des scènes, entre deux dates
---@return table<string, { value: number?, count: number, total: number }>
function Indicators.fromScenes(list, from, to, now)
    local visited, named, treated, cleaned, waiting, times = 0, 0, 0, 0, 0, {}
    local settled = now - config.settleHours * 3600

    for _, scene in ipairs(list) do
        local at = scene.visited_at
        if at and at >= from and at < to then
            -- Une visite récente n'a peut-être pas encore tous ses rapports.
            if at > settled then
                waiting = waiting + 1
            else
                visited = visited + 1
                if scene.suspects and scene.suspects <= config.maxSuspects then named = named + 1 end
                if scene.analyses > 0 then times[#times + 1] = scene.work / 60 end
            end
        end

        local first = math.min(at or math.huge, scene.cleaned_at or math.huge)
        if first >= from and first < to then
            treated = treated + 1
            if scene.cleaned_at and scene.cleaned_at < (at or math.huge) then cleaned = cleaned + 1 end
        end
    end

    return {
        names = { value = visited > 0 and named * 100 / visited or nil, count = named, total = visited, waiting = waiting },
        cleaned = { value = treated > 0 and cleaned * 100 / treated or nil, count = cleaned, total = treated },
        work = { value = median(times), count = #times, total = #times, waiting = waiting }
    }
end

---Analyses sans piste : trop peu de marqueurs lus, ou trop de noms possibles
local function unusable(from, to)
    local row = MySQL.single.await([[
        SELECT COUNT(*) AS total, SUM(
            JSON_EXTRACT(a.result, '$.read') = 0
            OR COALESCE(JSON_UNQUOTE(JSON_EXTRACT(a.result, '$.reason')), '') = 'too_many_matches'
            OR EXISTS (SELECT 1 FROM forensic_samd_requests r WHERE r.analysis_id = a.id
                AND COALESCE(JSON_UNQUOTE(JSON_EXTRACT(r.original, '$.reason')), '') = 'too_many_matches')
        ) AS bad
        FROM forensic_analyses a JOIN forensic_samples s ON s.id = a.sample_id
        WHERE a.state = 'done' AND s.kind IN ('blood', 'print') AND a.created_at >= FROM_UNIXTIME(?) AND a.created_at < FROM_UNIXTIME(?)
    ]], { from, to })
    local total, bad = tonumber(row.total) or 0, math.floor(tonumber(row.bad) or 0)
    return { value = total > 0 and bad * 100 / total or nil, count = bad, total = total }
end

---Personnages connectés depuis cette date et présents dans l'une des deux bases
local function registry(from)
    local row = MySQL.single.await([[
        SELECT COUNT(*) AS total, SUM(EXISTS (
            SELECT 1 FROM forensic_registry r WHERE r.citizen_id = p.citizen_id AND r.revoked_at IS NULL)) AS known
        FROM forensic_profiles p WHERE p.last_seen >= ?
    ]], { from })
    local total, known = tonumber(row.total) or 0, math.floor(tonumber(row.known) or 0)
    return { value = total > 0 and known * 100 / total or nil, count = known, total = total }
end

---@param value number?
---@return 'few' | 'low' | 'ok' | 'high'
function Indicators.status(key, value, total)
    if not value or total < config.minSample then return 'few' end
    local target = config.targets[key]
    if value < target[1] then return 'low' end
    -- « Moins de 15 min » : 15 est déjà trop long.
    if value > target[2] or key == 'work' and value >= target[2] then return 'high' end
    return 'ok'
end

---@param days number
function Indicators.read(days)
    local now = os.time()
    local from = math.max(now - days * 86400, since)
    local list = Scenes.list()

    local current = Indicators.fromScenes(list, from, now + 1, now)
    current.unusable, current.registry = unusable(from, now + 1), registry(from)

    -- La période d'avant n'est comparable que si aucun réglage n'a changé entre les deux.
    local before = {}
    if from - days * 86400 >= since then
        before = Indicators.fromScenes(list, from - days * 86400, from, now)
        before.unusable = unusable(from - days * 86400, from)
    end

    local result = { days = days, measured = (now - from) / 86400, since = os.date('%d/%m/%Y', from), list = {} }
    for i, key in ipairs(ORDER) do
        local item, old = current[key], before[key]
        result.list[i] = {
            key = key, value = item.value, count = item.count, total = item.total, waiting = item.waiting,
            min = config.targets[key][1], max = config.targets[key][2],
            status = Indicators.status(key, item.value, item.total),
            before = old and old.total >= config.minSample and old.value or nil
        }
    end
    return result
end

return Indicators
