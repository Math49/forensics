-- Postes placés en jeu par le staff : labo, fichier, SAMD, fournisseur.
local Stations = {}

Stations.KINDS = { labo = 'lab', fichier = 'registry', samd = 'samd', fournisseur = 'supplier' }

local stations = {}

local function sync(target)
    local list = {}
    for _, station in pairs(stations) do list[#list + 1] = station end
    TriggerClientEvent('forensics:stations', target or -1, list)
end

function Stations.load()
    for _, row in ipairs(MySQL.query.await('SELECT id, kind, x, y, z, h FROM forensic_stations')) do
        stations[row.id] = { id = row.id, kind = row.kind, coords = vec3(row.x + 0.0, row.y + 0.0, row.z + 0.0), heading = row.h + 0.0 }
    end
    sync()
end

---@return table? station
function Stations.get(id, kind)
    local station = stations[id]
    return station and station.kind == kind and station or nil
end

function Stations.add(kind, coords, heading)
    local id = MySQL.insert.await('INSERT INTO forensic_stations (kind, x, y, z, h) VALUES (?, ?, ?, ?, ?)', { kind, coords.x, coords.y, coords.z, heading })
    stations[id] = { id = id, kind = kind, coords = coords, heading = heading }
    sync()
    return id
end

function Stations.removeNearest(coords)
    local best, distance = nil, 3.0
    for _, station in pairs(stations) do
        local away = #(station.coords - coords)
        if away < distance then best, distance = station, away end
    end
    if not best then return end

    stations[best.id] = nil
    MySQL.update.await('DELETE FROM forensic_stations WHERE id = ?', { best.id })
    sync()
    return best
end

---Postes rangés du plus proche au plus lointain
function Stations.list(coords)
    local list = {}
    for _, station in pairs(stations) do
        list[#list + 1] = { id = station.id, kind = station.kind, away = #(station.coords - coords) }
    end
    table.sort(list, function(a, b) return a.away < b.away end)
    return list
end

RegisterNetEvent('forensics:ready', function()
    sync(source)
end)

return Stations
