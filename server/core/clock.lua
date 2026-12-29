-- Horloges d'usure. Une unité vaut une demi-vie.
-- Elles n'avancent que serveur allumé : une trace ne s'abîme pas pendant un arrêt.
local config = require 'config.server'.clocks
local Weather = require 'bridge.weather.globalstate'

local Clock = {}

local values = {}
local raining = false
local lastTick = 0

function Clock.exists(name)
    return config[name] ~= nil
end

local function rate(name)
    local clock = config[name]
    return 1 / ((raining and clock.rain or clock.dry) * 60000)
end

---@return number demi-vies écoulées depuis la création de l'horloge
function Clock.now(name)
    return values[name] + (GetGameTimer() - lastTick) * rate(name)
end

function Clock.tick()
    local now = GetGameTimer()
    for name in pairs(config) do
        values[name] = values[name] + (now - lastTick) * rate(name)
    end
    lastTick = now
    raining = Weather.isRaining()
end

function Clock.isRaining()
    return raining
end

function Clock.load()
    for name in pairs(config) do values[name] = 0.0 end

    for _, row in ipairs(MySQL.query.await('SELECT name, value FROM forensic_clocks')) do
        if values[row.name] then values[row.name] = row.value + 0.0 end
    end

    lastTick = GetGameTimer()
    raining = Weather.isRaining()
end

---@return { query: string, values: table }
function Clock.saveQuery()
    Clock.tick()

    local lines, params = {}, {}
    for name, value in pairs(values) do
        lines[#lines + 1] = '(?,?)'
        params[#params + 1] = name
        params[#params + 1] = value
    end

    return {
        query = 'INSERT INTO forensic_clocks (name, value) VALUES ' .. table.concat(lines, ',')
            .. ' ON DUPLICATE KEY UPDATE value = VALUES(value)',
        values = params
    }
end

return Clock
