-- Une seule transaction pour les horloges, les traces, les scènes et le journal : ils restent cohérents.
local Audit = require 'server.core.audit'
local Clock = require 'server.core.clock'
local Scenes = require 'server.staff.scenes'
local Store = require 'server.traces.store'

local Saver = {}

local busy = false

local function collect()
    local changes, queries = Store.take()
    local scenes, sceneQueries = Scenes.take()
    for _, query in ipairs(sceneQueries) do queries[#queries + 1] = query end
    local rows, auditQuery = Audit.take()
    if auditQuery then queries[#queries + 1] = auditQuery end
    queries[#queries + 1] = Clock.saveQuery()
    return changes, rows, queries, scenes
end

function Saver.hasChanges()
    return Store.hasChanges() or Scenes.hasChanges() or Audit.hasChanges()
end

function Saver.save()
    if busy then return false end
    busy = true

    local changes, rows, queries, scenes = collect()
    local ok, saved = pcall(MySQL.transaction.await, queries)
    busy = false

    if ok and saved then return true end

    Store.giveBack(changes)
    Scenes.giveBack(scenes)
    if rows then Audit.giveBack(rows) end
    lib.print.error('sauvegarde refusée par la base, nouvel essai dans quelques secondes', not ok and saved or '')
    return false
end

---À l'arrêt, on ne peut plus attendre la réponse : si la base se ferme avant, l'écriture est perdue.
---C'est pourquoi les changements sont écrits très vite en temps normal.
function Saver.saveNow()
    local _, _, queries = collect()
    MySQL.transaction(queries, function() end)
end

return Saver
