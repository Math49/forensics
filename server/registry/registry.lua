-- Personnes enregistrées, gardées en mémoire pour les comparaisons.
local Profiles = require 'server.core.profiles'

local Registry = {}

local COLUMN = { print = 'print', dna = 'dna' }
local people = { print = {}, dna = {} }

function Registry.load()
    local rows = MySQL.query.await([[
        SELECT r.id, r.citizen_id AS citizenId, r.kind, r.display_name AS name, r.birthdate, r.height, r.phone, r.photo, p.dna, p.print
        FROM forensic_registry r JOIN forensic_profiles p ON p.citizen_id = r.citizen_id
        WHERE r.revoked_at IS NULL
    ]])
    people = { print = {}, dna = {} }
    for _, row in ipairs(rows) do
        row.profile = row[COLUMN[row.kind]]
        row.dna, row.print = nil, nil
        people[row.kind][row.citizenId] = row
    end
end

function Registry.get(kind, citizenId)
    return people[kind][citizenId]
end

function Registry.list(kind)
    local list = {}
    for _, person in pairs(people[kind]) do list[#list + 1] = person end
    return list
end

function Registry.count(kind)
    local total = 0
    for _ in pairs(people[kind]) do total = total + 1 end
    return total
end

---Ajoute ou met à jour une fiche
---@param person { citizenId: string, name: string, birthdate: string?, height: string?, phone: string? }
function Registry.save(kind, person, officerId, photo)
    local profile = Profiles.get(person.citizenId)

    MySQL.update.await([[
        INSERT INTO forensic_registry (citizen_id, kind, display_name, birthdate, height, phone, photo, created_by)
        VALUES (?, ?, ?, ?, ?, ?, NULLIF(?, ''), ?)
        ON DUPLICATE KEY UPDATE display_name = VALUES(display_name), birthdate = VALUES(birthdate), height = VALUES(height),
            phone = VALUES(phone), photo = COALESCE(VALUES(photo), photo), created_by = VALUES(created_by),
            created_at = CURRENT_TIMESTAMP, revoked_at = NULL
    ]], {
        person.citizenId, kind, person.name:sub(1, 100), (person.birthdate or ''):sub(1, 20), (person.height or ''):sub(1, 10),
        (person.phone or ''):sub(1, 30), photo or '', officerId
    })

    local id = MySQL.scalar.await('SELECT id FROM forensic_registry WHERE citizen_id = ? AND kind = ?', { person.citizenId, kind })
    local before = people[kind][person.citizenId]
    people[kind][person.citizenId] = {
        id = id, citizenId = person.citizenId, kind = kind, name = person.name, birthdate = person.birthdate, height = person.height,
        phone = person.phone, photo = photo or (before and before.photo), profile = profile[COLUMN[kind]]
    }
end

---@param id number numéro de fiche
---@return string? citizenId
function Registry.revoke(kind, id)
    local citizenId
    for key, person in pairs(people[kind]) do
        if person.id == id then citizenId = key end
    end
    if not citizenId then return end

    people[kind][citizenId] = nil
    MySQL.update.await('UPDATE forensic_registry SET revoked_at = NOW() WHERE citizen_id = ? AND kind = ?', { citizenId, kind })
    return citizenId
end

---Partie d'une fiche qu'un agent peut voir
function Registry.card(person)
    return { id = person.id, name = person.name, birthdate = person.birthdate, height = person.height, phone = person.phone, photo = person.photo }
end

return Registry
