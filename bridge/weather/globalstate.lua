-- Lit GlobalState.weather, rempli par la plupart des scripts de météo.
-- Sans script de météo, il ne pleut jamais.
local WET = { RAIN = true, THUNDER = true, CLEARING = true }

local Weather = {}

function Weather.isRaining()
    local weather = GlobalState.weather
    if type(weather) == 'table' then weather = weather.weather or weather.name end
    return type(weather) == 'string' and WET[weather:upper()] == true
end

return Weather
