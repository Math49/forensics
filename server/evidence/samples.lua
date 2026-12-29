-- Scellés : marqueurs figés au prélèvement, et passages de main.
local Inventory = require 'bridge.inventory.ox'
local Framework = require 'bridge.framework.esx'
local Markers = require 'server.core.markers'
local Profiles = require 'server.core.profiles'
local Scenes = require 'server.staff.scenes'
local Store = require 'server.traces.store'

local Samples = {}

Samples.ITEM = 'evidence_seal'

function Samples.custody(seal, actor, name, action)
    MySQL.insert('INSERT INTO forensic_custody (seal_number, actor, actor_name, action) VALUES (?, ?, ?, ?)', {
        seal, actor or '', name or '', action:sub(1, 120)
    })
end

---Texte libre d'un agent, réduit aux lettres, chiffres et signes simples
function Samples.cleanText(text, length)
    if type(text) ~= 'string' then return end
    text = text:gsub('[%c<>"\\]', ''):match('^%s*(.-)%s*$')
    -- Coupe entre deux caractères, jamais au milieu d'une lettre accentuée
    if #text > length then text = text:sub(1, (utf8.offset(text, 0, length + 1) or 1) - 1) end
    return text ~= '' and text or nil
end

---Remet le scellé à l'agent. L'objet ne porte que son numéro.
function Samples.give(source, seal)
    Inventory.addOrDrop(source, Samples.ITEM, { seal = seal, description = seal })
end

---Transforme une trace en scellé. La trace disparaît de la scène.
---@param officer { citizenId: string, name: string }
---@param options { score: number, origin: string, contaminated: boolean, caseRef: string?, scene: number? }
---@return string? sealNumber, number? scene
function Samples.collect(trace, officer, options)
    -- Retirée avant toute attente de la base : deux agents ne peuvent pas l'obtenir.
    local quality = Store.quality(trace) * options.score
    if not Store.remove(trace.id) then return end

    local markers
    if trace.kind ~= 'casing' then
        local profile = Profiles.get(trace.citizen_id)
        markers = Markers.read(trace.kind == 'blood' and profile.dna or profile.print, trace.marker_order, quality)
    end

    local scene = trace.scene or options.scene
    Scenes.visited(scene)

    local id = MySQL.insert.await([[
        INSERT INTO forensic_samples
            (kind, citizen_id, markers, quality, origin, contaminated_by, case_ref, collected_by, collector_name, payload, scene)
        VALUES (?, NULLIF(?, ''), ?, ?, ?, NULLIF(?, ''), NULLIF(?, ''), ?, ?, NULLIF(?, ''), NULLIF(?, 0))
    ]], {
        trace.kind, trace.citizen_id or '', markers or '', math.floor(quality), options.origin:sub(1, 120),
        options.contaminated and officer.name or '', options.caseRef or '', officer.citizenId, officer.name,
        trace.payload and json.encode(trace.payload) or '', scene or 0
    })

    local seal = ('SC-%s-%06d'):format(os.date('%Y'), id)
    MySQL.update.await('UPDATE forensic_samples SET seal_number = ? WHERE id = ?', { seal, id })
    Samples.custody(seal, officer.citizenId, officer.name, locale('custody_collected', options.origin))
    return seal, scene
end

---Scellés que l'agent a sur lui
function Samples.carried(source)
    local seals = {}
    for _, item in ipairs(Inventory.slots(source, Samples.ITEM)) do
        if item.metadata.seal then seals[#seals + 1] = item.metadata.seal end
    end
    if #seals == 0 then return {} end

    return MySQL.query.await(([[
        SELECT s.id, s.seal_number AS seal, s.kind, s.quality, s.origin, s.state, s.case_ref AS caseRef,
               DATE_FORMAT(s.collected_at, '%%d/%%m/%%Y %%H:%%i') AS at, a.report_number AS report
        FROM forensic_samples s LEFT JOIN forensic_analyses a ON a.sample_id = s.id
        WHERE s.seal_number IN (%s) ORDER BY s.id DESC
    ]]):format(('?,'):rep(#seals):sub(1, -2)), seals)
end

function Samples.isCarried(source, seal)
    for _, item in ipairs(Inventory.slots(source, Samples.ITEM)) do
        if item.metadata.seal == seal then return true end
    end
    return false
end

function Samples.history(seal)
    return MySQL.query.await([[
        SELECT DATE_FORMAT(created_at, '%d/%m/%Y %H:%i') AS at, actor_name AS name, action
        FROM forensic_custody WHERE seal_number = ? ORDER BY id
    ]], { seal })
end

function Samples.start()
    Inventory.onMoved(function(source, item, move)
        if item.name ~= Samples.ITEM or not item.metadata.seal then return end

        local actor = Framework.getPlayer(source)
        local receiver = move.toType == 'player' and Framework.getPlayer(tonumber(move.to))
        Samples.custody(item.metadata.seal, actor and actor.citizenId, actor and actor.name,
            receiver and locale('custody_given', receiver.name) or locale('custody_stored', tostring(move.to)))
    end)
end

return Samples
