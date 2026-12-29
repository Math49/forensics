-- Moteur commun à l'ADN et aux empreintes. Aucun accès au jeu ni à la base.
local config = require 'config.server'.markers
local Random = require 'server.core.random'

local Markers = {}

function Markers.newProfile()
    local out = {}
    for i = 1, config.length do
        local n = math.random(#config.values)
        out[i] = config.values:sub(n, n)
    end
    return table.concat(out)
end

---Ordre de lecture, un chiffre par marqueur (0 désigne le dixième).
---Les derniers de l'ordre sont les premiers à disparaître.
function Markers.newOrder()
    local order = Random.shuffled(config.length)
    for i = 1, #order do order[i] = order[i] % 10 end
    return table.concat(order)
end

---@return number marqueurs lisibles à cette qualité
function Markers.readable(quality)
    if quality < config.minQuality then return 0 end
    return math.min(config.maxRead, math.floor(quality / 10))
end

---@return string par exemple « A__BB__C__ »
function Markers.read(profile, order, quality, lost)
    local visible, out = {}, {}

    for i = 1, math.max(0, Markers.readable(quality) - (lost or 0)) do
        local index = tonumber(order:sub(i, i))
        visible[index == 0 and 10 or index] = true
    end

    for i = 1, #profile do
        out[i] = visible[i] and profile:sub(i, i) or '_'
    end

    return table.concat(out)
end

---Compare une lecture aux personnes enregistrées.
---@param people { citizenId: string, name: string, profile: string }[]
---@return { citizenId: string, name: string, percent: number }[]?, string?
function Markers.findSuspects(markers, people)
    local best, near = {}, {}
    local read = #markers:gsub('_', '')

    if read == 0 then return nil, 'unreadable' end

    for _, person in ipairs(people) do
        local matching = 0

        for i = 1, #markers do
            local marker = markers:byte(i)
            if marker ~= 95 and marker == person.profile:byte(i) then
                matching = matching + 1
            end
        end

        if matching >= read - 1 then
            local list = matching == read and best or near
            list[#list + 1] = {
                citizenId = person.citizenId,
                name = person.name,
                percent = matching * 100 // config.length
            }
        end
    end

    if #best > config.maxNames then return nil, 'too_many_matches' end

    if #best + #near <= config.maxNames then
        for _, entry in ipairs(near) do best[#best + 1] = entry end
    end

    table.sort(best, function(a, b)
        if a.percent ~= b.percent then return a.percent > b.percent end
        if a.name ~= b.name then return a.name < b.name end
        return a.citizenId < b.citizenId
    end)

    return best
end

---Une lettre par marqueur : 1 concorde, 0 diffère ou illisible. Le profil complet n'est jamais montré.
function Markers.compare(markers, profile)
    local match = {}
    for i = 1, #markers do match[i] = markers:byte(i) == profile:byte(i) and '1' or '0' end
    return table.concat(match)
end

return Markers
