-- Profils cachés : un ADN et une empreinte par personnage. Rien de ceci ne va chez un joueur.
local Markers = require 'server.core.markers'

local Profiles = {}

local MAX_TRIES = 20
local cached = {}

---Rend le profil d'un personnage et le crée au besoin.
---@return { dna: string, print: string }
function Profiles.get(citizenId)
    if cached[citizenId] then return cached[citizenId] end

    for _ = 1, MAX_TRIES do
        local row = MySQL.single.await('SELECT dna, print FROM forensic_profiles WHERE citizen_id = ?', { citizenId })
        if row then
            cached[citizenId] = row
            return row
        end

        -- IGNORE : profil déjà pris, ou créé au même moment. On relit, puis on retente.
        MySQL.update.await('INSERT IGNORE INTO forensic_profiles (citizen_id, dna, print) VALUES (?, ?, ?)', {
            citizenId, Markers.newProfile(), Markers.newProfile()
        })
    end

    error(('aucun profil libre pour %s'):format(citizenId))
end

---Dernière connexion, pour compter les personnages actifs
function Profiles.seen(citizenId)
    MySQL.update('UPDATE forensic_profiles SET last_seen = ? WHERE citizen_id = ?', { os.time(), citizenId })
end

---Oublie un profil retiré de la base
function Profiles.forget(citizenId)
    cached[citizenId] = nil
end

return Profiles
