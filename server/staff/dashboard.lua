-- Tableau de bord du staff : indicateurs, comptes rendus du SAMD et journal.
-- Les identifiants des joueurs sont remplacés par leur nom avant l'envoi.
local settings = require 'config.server'
local Audit = require 'server.core.audit'
local Framework = require 'bridge.framework.esx'
local Indicators = require 'server.staff.indicators'
local Registry = require 'server.registry.registry'
local Samples = require 'server.evidence.samples'
local Store = require 'server.traces.store'
local Supplier = require 'server.cleaner.supplier'

local Dashboard = {}

local PERIODS = { [7] = true, [14] = true, [30] = true }
local PAGE = 40

-- Filtres du journal
local GROUPS = {
    scene = { 'collect_print', 'collect_blood', 'collect_casing', 'residue_test', 'casings_removed', 'hands_washed' },
    lab = { 'lab_print', 'lab_blood', 'lab_casing', 'report', 'report_printed' },
    samd = { 'samd_report', 'samd_wrong_code', 'blood_draw', 'registry_dna' },
    registry = { 'registry_add', 'registry_remove', 'scanner' },
    cleaner = {
        'cleaned', 'contract_created', 'contract_price', 'contract_accepted', 'contract_left', 'contract_cancelled',
        'contract_done', 'supply_bought', 'lot_traced'
    },
    staff = { 'measure_reset', 'station_added', 'test_trace', 'test_cleared' }
}

-- Pour ces actions, la cible est un personnage.
local AIMS_AT_PERSON = {
    registry_add = true, registry_remove = true, registry_dna = true, scanner = true, blood_draw = true, residue_test = true
}

local PERSON_ACTIONS = {}
for action in pairs(AIMS_AT_PERSON) do PERSON_ACTIONS[#PERSON_ACTIONS + 1] = "'" .. action .. "'" end
PERSON_ACTIONS = table.concat(PERSON_ACTIONS, ',')

---Même droit que la commande /forensics
function Dashboard.isStaff(source)
    return IsPlayerAceAllowed(source, 'command.forensics')
end

function Dashboard.state(days)
    local data = Indicators.read(PERIODS[days] and days or settings.measure.days)
    local _, ground = Store.count()

    local stock = {}
    for _, product in ipairs(settings.supplier.products) do
        if product.weekly then
            stock[#stock + 1] = { item = product.item, left = Supplier.left(product.item, Supplier.week()), weekly = product.weekly }
        end
    end

    data.live = {
        ground = ground, maxGround = settings.traces.maxGround,
        prints = Registry.count('print'), dna = Registry.count('dna'), capacity = settings.samd.capacity,
        contracts = tonumber(MySQL.scalar.await("SELECT COUNT(*) FROM forensic_contracts WHERE status IN ('open', 'working')")) or 0,
        stock = stock
    }
    return data
end

---Recherches du SAMD, imprimées ou non, les plus récentes d'abord
---@param before number? numéro de la dernière ligne déjà reçue
function Dashboard.reports(before)
    local rows = MySQL.query.await([[
        SELECT id, report_number AS number, code, medic_name AS medic, DATE_FORMAT(created_at, '%d/%m/%Y %H:%i') AS at,
               JSON_LENGTH(original, '$.people') AS listed, COALESCE(JSON_LENGTH(removed), 0) AS removed
        FROM forensic_samd_requests WHERE id < ? ORDER BY id DESC LIMIT ?
    ]], { before or 4294967295, PAGE + 1 })
    local more = #rows > PAGE
    rows[PAGE + 1] = nil
    for _, row in ipairs(rows) do row.listed, row.removed = tonumber(row.listed) or 0, tonumber(row.removed) or 0 end
    return { rows = rows, more = more }
end

---Liste d'origine, avec les noms que le soignant a retirés
function Dashboard.report(id)
    local row = MySQL.single.await([[
        SELECT r.id, r.report_number AS number, r.code, r.medic_name AS medic, DATE_FORMAT(r.created_at, '%d/%m/%Y %H:%i') AS at,
               r.original, r.removed, a.report_number AS analysis, a.officer_name AS officer
        FROM forensic_samd_requests r JOIN forensic_analyses a ON a.id = r.analysis_id WHERE r.id = ?
    ]], { id })
    if not row then return end

    local original, removed = json.decode(row.original), {}
    for _, index in ipairs(row.removed and json.decode(row.removed) or {}) do removed[index] = true end

    row.people = {}
    for index, person in ipairs(original.people) do
        row.people[index] = { name = person.name, photo = person.photo, percent = person.percent, removed = removed[index] == true }
    end
    row.reason, row.original, row.removed = original.reason, nil, nil
    return row
end

---@param filter string? groupe d'actions
---@param text string? nom d'un personnage, numéro de scellé, de rapport ou de lot
---@param before number? numéro de la dernière ligne déjà reçue
function Dashboard.journal(filter, text, before)
    local where, params = { 'id < ?' }, { before or 9007199254740991 }

    local group = GROUPS[filter]
    if group then
        where[#where + 1] = 'action IN (' .. ('?,'):rep(#group):sub(1, -2) .. ')'
        for _, action in ipairs(group) do params[#params + 1] = action end
    end

    text = Samples.cleanText(text, 40)
    if text then
        local like = '%' .. text:gsub('[%%_]', '') .. '%'
        local ids = Framework.findByName(like)
        -- Une recherche ne doit pas servir à deviner un identifiant.
        local either = { '(target LIKE ? AND action NOT IN (' .. PERSON_ACTIONS .. '))' }
        params[#params + 1] = like
        if #ids > 0 then
            local marks = ('?,'):rep(#ids):sub(1, -2)
            either[2], either[3] = 'actor IN (' .. marks .. ')', 'target IN (' .. marks .. ')'
            for _ = 1, 2 do
                for _, id in ipairs(ids) do params[#params + 1] = id end
            end
        end
        where[#where + 1] = '(' .. table.concat(either, ' OR ') .. ')'
    end

    params[#params + 1] = PAGE + 1
    local rows = MySQL.query.await("SELECT id, DATE_FORMAT(created_at, '%d/%m %H:%i:%s') AS at, action, actor, target, data FROM forensic_audit WHERE "
        .. table.concat(where, ' AND ') .. ' ORDER BY id DESC LIMIT ?', params)
    local more = #rows > PAGE
    rows[PAGE + 1] = nil

    local ids = {}
    for _, row in ipairs(rows) do
        if row.actor then ids[row.actor] = true end
        if row.target and AIMS_AT_PERSON[row.action] then ids[row.target] = true end
    end
    local names = Framework.names(ids)

    for _, row in ipairs(rows) do
        if row.target and AIMS_AT_PERSON[row.action] then row.target = names[row.target] or locale('unknown_person') end
        row.actor = row.actor and (names[row.actor] or locale('unknown_person')) or nil
        row.data = row.data and json.decode(row.data) or nil
    end
    return { rows = rows, more = more }
end

local function number(value)
    return math.type(value) == 'integer' and value > 0 and value or nil
end

local function register(name, handler)
    lib.callback.register('forensics:staff:' .. name, function(source, ...)
        if not Dashboard.isStaff(source) then return nil, 'staff_only' end
        return handler(source, ...)
    end)
end

register('state', function(_, days) return Dashboard.state(days) end)
register('reports', function(_, before) return Dashboard.reports(number(before)) end)
register('report', function(_, id)
    local report = number(id) and Dashboard.report(id)
    if not report then return nil, 'invalid_target' end
    return report
end)
register('journal', function(_, filter, text, before) return Dashboard.journal(filter, text, number(before)) end)
register('reset', function(source, days)
    Indicators.reset(Framework.getPlayer(source)?.citizenId)
    return Dashboard.state(days)
end)

return Dashboard
