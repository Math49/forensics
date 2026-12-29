-- Scènes : regroupe les traces d'un même moment et d'un même lieu, pour mesurer l'équilibrage.
-- Rien ici ne change le jeu, et aucun joueur ne reçoit ces données.
local config = require 'config.server'.measure
local Database = require 'server.core.database'

local Scenes = {}

---@class ForensicScene
---@field id number
---@field opened_at number
---@field last_at number dernier dépôt
---@field visited_at number? premier prélèvement de la police
---@field cleaned_at number? premier passage d'un nettoyeur sur une trace
---@field suspects number? liste de noms la plus courte obtenue
---@field analyses number analyses terminées
---@field work number secondes de gestes et de machines

local COLUMNS = { 'id', 'x', 'y', 'z', 'bucket', 'opened_at', 'last_at', 'visited_at', 'cleaned_at', 'suspects', 'analyses', 'work' }
local ROWS_PER_QUERY = 200

local scenes = {}
local active = {}   -- scènes assez récentes pour être reliées à un lieu
local pending = {}
local lastId = 0

local function nearest(coords, bucket, maxAge)
    local now, found, distance = os.time(), nil, config.sceneRadius
    for id, scene in pairs(active) do
        if now - scene.last_at > config.linkHours * 3600 then
            active[id] = nil
        elseif scene.bucket == bucket and now - scene.last_at <= maxAge then
            local away = #(vec3(scene.x, scene.y, scene.z) - coords)
            if away <= distance then found, distance = scene, away end
        end
    end
    return found
end

---Scène à laquelle rattacher un nouveau dépôt. Créée au besoin.
---@return number id
function Scenes.at(coords, bucket)
    local now = os.time()
    local scene = nearest(coords, bucket or 0, config.sceneMinutes * 60)
    if not scene then
        lastId = lastId + 1
        scene = {
            id = lastId, x = coords.x + 0.0, y = coords.y + 0.0, z = coords.z + 0.0, bucket = bucket or 0,
            opened_at = now, last_at = now, analyses = 0, work = 0
        }
        scenes[scene.id], active[scene.id] = scene, scene
    end
    scene.last_at = now
    pending[scene.id] = true
    return scene.id
end

---Scène récente autour d'un point, pour une trace qui n'en porte pas : portière, meuble…
---@return number? id
function Scenes.near(coords, bucket)
    local scene = nearest(coords, bucket or 0, config.linkHours * 3600)
    return scene and scene.id
end

function Scenes.get(id)
    return id and scenes[id] or nil
end

local function change(id, handler)
    local scene = Scenes.get(id)
    if not scene then return end
    handler(scene)
    pending[id] = true
end

function Scenes.visited(id)
    change(id, function(scene) scene.visited_at = scene.visited_at or os.time() end)
end

function Scenes.cleaned(id)
    change(id, function(scene) scene.cleaned_at = scene.cleaned_at or os.time() end)
end

---Temps passé par la police : geste sur place, geste au labo, machine
function Scenes.work(id, seconds)
    change(id, function(scene) scene.work = scene.work + math.floor(math.max(0, seconds)) end)
end

function Scenes.analysed(id)
    change(id, function(scene) scene.analyses = scene.analyses + 1 end)
end

---Liste de noms obtenue. Seule la plus courte compte.
function Scenes.named(id, count)
    if count < 1 then return end
    change(id, function(scene) scene.suspects = math.min(scene.suspects or count, count) end)
end

function Scenes.list()
    local list = {}
    for _, scene in pairs(scenes) do list[#list + 1] = scene end
    return list
end

-- Base ------------------------------------------------------------------

function Scenes.load()
    MySQL.update.await('DELETE FROM forensic_scenes WHERE opened_at < ?', { os.time() - config.keepDays * 86400 })
    scenes, active = {}, {}
    for _, row in ipairs(MySQL.query.await('SELECT ' .. table.concat(COLUMNS, ',') .. ' FROM forensic_scenes')) do
        scenes[row.id], active[row.id] = row, row
        lastId = math.max(lastId, row.id)
    end
    -- Un numéro effacé ne doit pas resservir : d'anciens scellés le portent encore.
    lastId = math.max(lastId, tonumber(MySQL.scalar.await('SELECT MAX(scene) FROM forensic_samples')) or 0,
        tonumber(MySQL.scalar.await('SELECT MAX(scene) FROM forensic_traces')) or 0)
end

function Scenes.hasChanges()
    return next(pending) ~= nil
end

---Retire les changements en attente et les rend avec leurs requêtes
function Scenes.take()
    local taken, rows, queries = pending, {}, {}
    pending = {}
    for id in pairs(taken) do rows[#rows + 1] = scenes[id] end

    for from = 1, #rows, ROWS_PER_QUERY do
        local lines, params = Database.values(table.move(rows, from, math.min(#rows, from + ROWS_PER_QUERY - 1), 1, {}), COLUMNS)
        queries[#queries + 1] = {
            query = 'INSERT INTO forensic_scenes (' .. table.concat(COLUMNS, ',') .. ') VALUES ' .. lines
                .. ' ON DUPLICATE KEY UPDATE last_at = VALUES(last_at), visited_at = VALUES(visited_at), cleaned_at = VALUES(cleaned_at),'
                .. ' suspects = VALUES(suspects), analyses = VALUES(analyses), work = VALUES(work)',
            values = params
        }
    end
    return taken, queries
end

function Scenes.giveBack(taken)
    for id in pairs(taken) do pending[id] = true end
end

---Retire les scènes d'une dimension, pour les contrôles automatiques
function Scenes.forget(bucket)
    for id, scene in pairs(scenes) do
        if scene.bucket == bucket then scenes[id], active[id], pending[id] = nil, nil, nil end
    end
    MySQL.update.await('DELETE FROM forensic_scenes WHERE bucket = ?', { bucket })
end

return Scenes
