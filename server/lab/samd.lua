-- Labo du SAMD, sans lien avec celui de la police : le soignant tape le code à la main.
local config = require 'config.server'.samd
local Audit = require 'server.core.audit'
local Guard = require 'server.core.guard'
local Inventory = require 'bridge.inventory.ox'
local Markers = require 'server.core.markers'
local Registry = require 'server.registry.registry'
local Scenes = require 'server.staff.scenes'
local Stations = require 'server.registry.stations'

local Samd = {}

local TUBE, REPORT_ITEM = 'blood_tube', 'medical_report'

local function enter(source, stationId, action)
    local station = Stations.get(stationId, 'samd')
    if not station then return nil, 'invalid_target' end
    return Guard.check(source, action or 'samd', station.coords)
end

---Cherche les patients qui correspondent. La liste d'origine est figée en base.
---@return table? result, string? reason
function Samd.search(medic, code)
    local analysis = MySQL.single.await([[
        SELECT a.id, a.result, s.scene FROM forensic_analyses a JOIN forensic_samples s ON s.id = a.sample_id
        WHERE a.code = ? AND a.state = 'done'
    ]], { code })
    if not analysis then return nil, 'unknown_code' end

    local markers = json.decode(analysis.result).markers
    local suspects, reason = Markers.findSuspects(markers, Registry.list('dna'))

    local original = {}
    for i, suspect in ipairs(suspects or {}) do
        local person = Registry.get('dna', suspect.citizenId)
        original[i] = Registry.card(person)
        original[i].percent = suspect.percent
        original[i].match = Markers.compare(markers, person.profile)
    end

    local id = MySQL.insert.await('INSERT INTO forensic_samd_requests (analysis_id, code, medic, medic_name, original) VALUES (?, ?, ?, ?, ?)', {
        analysis.id, code, medic.citizenId, medic.name, json.encode({ markers = markers, reason = reason, people = original })
    })
    Scenes.named(analysis.scene, #original)
    return { request = id, code = code, markers = markers, reason = reason, people = original }
end

---Compte rendu. Le soignant ne peut que retirer des lignes.
---@param removed any numéros de lignes envoyés par le client
---@return string? number, string? reason
function Samd.print(medic, requestId, removed)
    local request = type(requestId) == 'number' and MySQL.single.await(
        'SELECT id, original FROM forensic_samd_requests WHERE id = ? AND medic = ? AND report_number IS NULL', { requestId, medic.citizenId })
    if not request then return nil, 'invalid_target' end

    local people = json.decode(request.original).people
    local out, rows, names = {}, {}, {}
    for _, index in ipairs(type(removed) == 'table' and removed or {}) do
        if math.type(index) == 'integer' and people[index] and not out[index] then
            out[index] = true
            rows[#rows + 1] = index
            names[#names + 1] = people[index].name
        end
    end

    local number = ('CR-%s-%06d'):format(os.date('%Y'), request.id)
    local changed = MySQL.update.await(
        'UPDATE forensic_samd_requests SET report_number = ?, removed = ?, printed_at = NOW() WHERE id = ? AND report_number IS NULL',
        { number, json.encode(rows), request.id })
    if changed ~= 1 then return nil, 'invalid_target' end

    Audit.log('samd_report', medic.citizenId, number, { listed = #people, removed = names })
    return number
end

---Compte rendu tel qu'un joueur le lit : rien n'indique que des noms ont été retirés.
function Samd.report(number)
    local row = MySQL.single.await([[
        SELECT report_number AS number, code, medic_name AS medic, DATE_FORMAT(printed_at, '%d/%m/%Y %H:%i') AS at, original, removed
        FROM forensic_samd_requests WHERE report_number = ?
    ]], { number })
    if not row then return end

    local removed = {}
    for _, index in ipairs(json.decode(row.removed)) do removed[index] = true end

    local people = {}
    for index, person in ipairs(json.decode(row.original).people) do
        if not removed[index] then
            people[#people + 1] = { name = person.name, photo = person.photo, percent = person.percent }
        end
    end
    row.original, row.removed, row.people = nil, nil, people
    return row
end

---Tube enregistré : le patient entre dans la base médicale.
---@return table? card
function Samd.register(medic, number)
    -- Marqué avant l'enregistrement : un tube ne sert qu'une fois.
    local changed = MySQL.update.await('UPDATE forensic_tubes SET registered = 1 WHERE tube_number = ? AND registered = 0', { number })
    if changed ~= 1 then return nil, 'invalid_target' end

    local tube = MySQL.single.await('SELECT citizen_id, person FROM forensic_tubes WHERE tube_number = ?', { number })
    local person = json.decode(tube.person)
    person.citizenId = tube.citizen_id
    Registry.save('dna', person, medic.citizenId, person.photo)

    -- La fiche suffit : on ne garde pas une seconde copie des données du patient.
    MySQL.update.await("UPDATE forensic_tubes SET person = '{}' WHERE tube_number = ?", { number })
    Audit.log('registry_dna', medic.citizenId, tube.citizen_id, { tube = number })
    return Registry.card(Registry.get('dna', tube.citizen_id))
end

local function carriedTube(source, number)
    for _, item in ipairs(Inventory.slots(source, TUBE)) do
        if item.metadata.tube == number then return item.slot end
    end
end

lib.callback.register('forensics:samd:state', function(source, stationId)
    local medic, reason = enter(source, stationId)
    if not medic then return nil, reason end

    local tubes = {}
    for _, item in ipairs(Inventory.slots(source, TUBE)) do
        local row = item.metadata.tube and MySQL.single.await('SELECT person FROM forensic_tubes WHERE tube_number = ? AND registered = 0', { item.metadata.tube })
        if row then tubes[#tubes + 1] = { number = item.metadata.tube, name = json.decode(row.person).name } end
    end

    return {
        medic = medic.name, people = Registry.count('dna'), capacity = config.capacity, tubes = tubes,
        recent = MySQL.query.await([[
            SELECT code, DATE_FORMAT(created_at, '%d/%m %H:%i') AS at FROM forensic_samd_requests
            WHERE medic = ? ORDER BY id DESC LIMIT ?
        ]], { medic.citizenId, config.recentSearches })
    }
end)

lib.callback.register('forensics:samd:search', function(source, stationId, code)
    local medic, reason = enter(source, stationId, 'samd_search')
    if not medic then return nil, reason end
    if type(code) ~= 'string' or not code:match('^%w%w%w%w%w%w$') then return nil, 'unknown_code' end

    local result, why = Samd.search(medic, code:upper())
    if not result then Audit.log('samd_wrong_code', medic.citizenId, code) end
    return result, why
end)

lib.callback.register('forensics:samd:print', function(source, stationId, requestId, removed)
    local medic, reason = enter(source, stationId)
    if not medic then return nil, reason end

    local number, why = Samd.print(medic, requestId, removed)
    if not number then return nil, why end
    Inventory.addOrDrop(source, REPORT_ITEM, { report = number, description = number })
    return Samd.report(number)
end)

lib.callback.register('forensics:samd:register', function(source, stationId, number)
    local medic, reason = enter(source, stationId)
    if not medic then return nil, reason end

    local slot = type(number) == 'string' and carriedTube(source, number)
    if not slot or not Inventory.remove(source, TUBE, slot) then return nil, 'invalid_target' end
    return Samd.register(medic, number)
end)

lib.callback.register('forensics:samd:report', function(source, number)
    for _, item in ipairs(Inventory.slots(source, REPORT_ITEM)) do
        if item.metadata.report == number then return Samd.report(number) end
    end
    return nil, 'invalid_target'
end)

return Samd
