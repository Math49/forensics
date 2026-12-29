-- Analyses et rapports. Un rapport terminé n'est plus jamais recalculé.
local config = require 'config.server'
local Audit = require 'server.core.audit'
local Markers = require 'server.core.markers'
local Registry = require 'server.registry.registry'
local Samples = require 'server.evidence.samples'
local Scenes = require 'server.staff.scenes'

local Analyses = {}

local CODE_LETTERS = 'ACDEFGHJKLMNPQRTUVWXY346789'

local running = {}   -- poste et type de machine = analyse en cours
local finished       -- appelé quand un rapport est prêt

---Chaque poste a une machine par type de trace
local function machine(stationId, kind)
    return ('%d:%s'):format(stationId, kind)
end

function Analyses.isBusy(stationId, kind)
    return running[machine(stationId, kind)] ~= nil
end

function Analyses.current(stationId, kind)
    local analysis = running[machine(stationId, kind)]
    return type(analysis) == 'table' and analysis or nil
end

---Retire les derniers marqueurs lus, perdus au mini-jeu
local function drop(markers, lost)
    for _ = 1, lost do
        local at = markers:match('.*()[^_]')
        if not at then break end
        markers = markers:sub(1, at - 1) .. '_' .. markers:sub(at + 1)
    end
    return markers
end

local function compute(sample, lost)
    -- Une douille donne l'arme, rien d'autre. Le lien entre affaires revient aux enquêteurs.
    if sample.kind == 'casing' then
        local lot = json.decode(sample.payload)
        return { read = 0, lost = 0, suspects = {}, weapon = lot.label, serial = lot.serial, count = lot.count }
    end

    local markers = drop(sample.markers, lost)
    local read = #markers:gsub('_', '')
    local result = { markers = markers, read = read, lost = lost, suspects = {} }

    if read > 0 then result.rarity = math.floor((#config.markers.values) ^ read) end

    -- La police lit le sang, mais seul le SAMD peut y associer des noms.
    if sample.kind == 'blood' then
        if read == 0 then result.reason = 'unreadable' end
        return result
    end

    local suspects, reason = Markers.findSuspects(markers, Registry.list('print'))
    if not suspects then
        result.reason = reason
        return result
    end

    for i, suspect in ipairs(suspects) do
        local person = Registry.get('print', suspect.citizenId)
        local entry = Registry.card(person)
        entry.citizenId = suspect.citizenId   -- reste en base, retiré avant l'envoi à un joueur
        entry.percent = suspect.percent
        entry.match = Markers.compare(markers, person.profile)
        result.suspects[i] = entry
    end

    if #suspects == 0 then result.reason = 'no_match' end
    return result
end

---Numéro tel qu'on le recopie : O et 0, I et 1 se confondent sur le métal
function Analyses.plainSerial(text)
    return type(text) == 'string' and text:upper():gsub('[^%w]', ''):gsub('O', '0'):gsub('I', '1') or nil
end

---Code à donner au SAMD, sans lettres ni chiffres qui se confondent
local function newCode()
    for _ = 1, 20 do
        local code = {}
        for i = 1, 6 do
            local n = math.random(#CODE_LETTERS)
            code[i] = CODE_LETTERS:sub(n, n)
        end
        code = table.concat(code)
        if not MySQL.scalar.await('SELECT 1 FROM forensic_analyses WHERE code = ?', { code }) then return code end
    end
    error('aucun code libre')
end

local function complete(analysis)
    local sample = MySQL.single.await('SELECT * FROM forensic_samples WHERE id = ?', { analysis.sampleId })
    if not sample then error('scellé absent de la base') end

    local result = compute(sample, analysis.lost)
    local number = ('RA-%s-%06d'):format(os.date('%Y'), analysis.id)

    local code = sample.kind == 'blood' and result.read > 0 and newCode() or ''

    local saved = MySQL.transaction.await({
        { query = "UPDATE forensic_analyses SET state = 'done', report_number = ?, result = ?, code = NULLIF(?, '') WHERE id = ?", values = { number, json.encode(result), code, analysis.id } },
        { query = "UPDATE forensic_samples SET state = 'analysed' WHERE id = ?", values = { analysis.sampleId } }
    })
    if not saved then return end

    local key = machine(analysis.stationId, analysis.kind)
    if running[key] == analysis then running[key] = nil end
    Scenes.analysed(sample.scene)
    Scenes.named(sample.scene, #result.suspects)
    Audit.log('report', analysis.startedBy, number, { seal = sample.seal_number, read = result.read, suspects = #result.suspects })
    TriggerEvent('forensics:reportReady', number, sample.case_ref)
    if finished then finished(analysis, number) end
    return number
end

---@param sample { id: number, seal: string, kind: string }
---@param officer { citizenId: string, name: string }
---@param seconds number
---@return table? analysis
function Analyses.begin(sample, stationId, officer, lost, seconds)
    local key = machine(stationId, sample.kind)
    if running[key] then return end
    running[key] = true   -- réservé avant d'attendre la base

    local readyAt = os.time() + seconds
    local ok, id = pcall(MySQL.insert.await, [[
        INSERT INTO forensic_analyses (sample_id, station_id, lost, started_by, officer_name, ready_at) VALUES (?, ?, ?, ?, ?, ?)
    ]], { sample.id, stationId, lost, officer.citizenId, officer.name, readyAt })

    if not ok or not id then
        running[key] = nil
        return
    end

    MySQL.update.await("UPDATE forensic_samples SET state = 'analysing' WHERE id = ?", { sample.id })
    Samples.custody(sample.seal, officer.citizenId, officer.name, locale('custody_analysed'))

    local analysis = {
        id = id, sampleId = sample.id, seal = sample.seal, kind = sample.kind, stationId = stationId, lost = lost,
        startedBy = officer.citizenId, startedAt = os.time(), readyAt = readyAt
    }
    running[key] = analysis
    return analysis
end

---Termine une analyse arrivée à son heure. En cas d'échec, elle sera retentée.
---@return string? number
function Analyses.close(analysis)
    if analysis.closing or analysis.readyAt > os.time() then return end
    analysis.closing = true
    local ok, number = pcall(complete, analysis)
    if ok and number then return number end
    analysis.closing = nil
    lib.print.error('analyse non terminée, nouvel essai', analysis.id, not ok and number or '')
end

function Analyses.tick()
    -- Copie : une analyse peut commencer pendant que l'on en termine une autre.
    local list = {}
    for _, analysis in pairs(running) do
        if type(analysis) == 'table' then list[#list + 1] = analysis end
    end
    for _, analysis in ipairs(list) do Analyses.close(analysis) end
end

function Analyses.onFinished(handler)
    finished = handler
end

function Analyses.load()
    for _, row in ipairs(MySQL.query.await([[
        SELECT a.id, a.sample_id AS sampleId, a.station_id AS stationId, a.lost, a.started_by AS startedBy,
               a.ready_at AS readyAt, UNIX_TIMESTAMP(a.created_at) AS startedAt, s.seal_number AS seal, s.kind
        FROM forensic_analyses a JOIN forensic_samples s ON s.id = a.sample_id WHERE a.state = 'running'
    ]])) do
        row.readyAt, row.startedAt = tonumber(row.readyAt), tonumber(row.startedAt)
        running[machine(row.stationId, row.kind)] = row
    end
end

function Analyses.start()
    CreateThread(function()
        while true do
            Wait(1000)
            Analyses.tick()
        end
    end)
end

---Rapport complet, sans les identifiants internes
function Analyses.report(number)
    local row = MySQL.single.await([[
        SELECT a.report_number AS number, a.officer_name AS officer, a.result, a.code,
               DATE_FORMAT(a.created_at, '%d/%m/%Y %H:%i') AS at,
               s.seal_number AS seal, s.kind, s.origin, s.quality, s.contaminated_by AS contaminatedBy, s.case_ref AS caseRef,
               s.collector_name AS collector, DATE_FORMAT(s.collected_at, '%d/%m/%Y %H:%i') AS collectedAt
        FROM forensic_analyses a JOIN forensic_samples s ON s.id = a.sample_id
        WHERE a.report_number = ? AND a.state = 'done'
    ]], { number })
    if not row then return end

    row.result = json.decode(row.result)
    for _, suspect in ipairs(row.result.suspects) do suspect.citizenId = nil end
    row.history = Samples.history(row.seal)
    return row
end

function Analyses.recent()
    return MySQL.query.await([[
        SELECT a.report_number AS number, a.officer_name AS officer, DATE_FORMAT(a.created_at, '%d/%m/%Y %H:%i') AS at,
               s.kind, s.origin, s.case_ref AS caseRef
        FROM forensic_analyses a JOIN forensic_samples s ON s.id = a.sample_id
        WHERE a.state = 'done' ORDER BY a.id DESC LIMIT ?
    ]], { config.lab.recentReports })
end

---Analyses des sept derniers jours, aujourd'hui en dernier
function Analyses.week()
    local counts = {}
    for _, row in ipairs(MySQL.query.await([[
        SELECT DATEDIFF(CURDATE(), DATE(created_at)) AS ago, COUNT(*) AS total FROM forensic_analyses
        WHERE created_at >= CURDATE() - INTERVAL 6 DAY GROUP BY ago
    ]])) do counts[tonumber(row.ago)] = tonumber(row.total) end

    local week = {}
    for ago = 6, 0, -1 do
        week[#week + 1] = { day = tonumber(os.date('%w', os.time() - ago * 86400)), total = counts[ago] or 0 }
    end
    return week
end

exports('GetReport', Analyses.report)

return Analyses
