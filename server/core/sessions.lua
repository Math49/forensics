-- Un geste = une session à usage unique, liée à un joueur et à une cible verrouillée.
local config = require 'config.server'.sessions
local Random = require 'server.core.random'

local Sessions = {}

local byToken = {}
local byTarget = {}
local bySource = {}

local function close(session)
    byToken[session.token] = nil
    if byTarget[session.target] == session then byTarget[session.target] = nil end
    if bySource[session.source] == session then bySource[session.source] = nil end
end

local function expired(session)
    return GetGameTimer() > session.expiresAt
end

function Sessions.isLocked(target)
    local session = byTarget[target]
    if session and expired(session) then
        close(session)
        return false
    end
    return session ~= nil
end

---@param target string identifiant de la trace, du scellé ou de la personne
---@param options { minMs: number, ttl: number?, data: any }
---@return string? token, string? reason
function Sessions.start(source, action, target, options)
    if Sessions.isLocked(target) then
        if byTarget[target].source ~= source then return nil, 'busy' end
    end

    -- Un joueur ne fait qu'un geste à la fois : le nouveau remplace l'ancien.
    if bySource[source] then close(bySource[source]) end

    local now = GetGameTimer()
    local session = {
        token = Random.hex(24),
        source = source,
        action = action,
        target = target,
        data = options.data,
        startedAt = now,
        readyAt = now + options.minMs,
        expiresAt = now + (options.ttl or config.ttl) * 1000
    }

    byToken[session.token] = session
    byTarget[target] = session
    bySource[source] = session

    return session.token
end

---Termine un geste. La session est consommée, même en cas de refus.
---@param score any note envoyée par le client, de 0 à 1
---@return table? session, number|string scoreOrReason
function Sessions.finish(source, action, token, score)
    local session = type(token) == 'string' and byToken[token]
    if not session or session.source ~= source or session.action ~= action then
        return nil, 'invalid_session'
    end

    close(session)

    if expired(session) then return nil, 'expired' end
    if GetGameTimer() < session.readyAt then return nil, 'too_fast' end

    -- « score ~= score » écarte NaN, que le client pourrait envoyer.
    if type(score) ~= 'number' or score ~= score then score = 0 end

    return session, math.max(config.minScore, math.min(1.0, score))
end

---@return number secondes depuis le début du geste
function Sessions.seconds(session)
    return (GetGameTimer() - session.startedAt) / 1000
end

---Geste en cours d'un joueur
function Sessions.current(source)
    return bySource[source]
end

function Sessions.cancel(source)
    if bySource[source] then close(bySource[source]) end
end

function Sessions.sweep()
    for _, session in pairs(byToken) do
        if expired(session) then close(session) end
    end
end

AddEventHandler('playerDropped', function()
    Sessions.cancel(source)
end)

return Sessions
