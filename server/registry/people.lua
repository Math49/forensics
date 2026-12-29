-- Contrôles communs au recensement, au lecteur portable et à la prise de sang.
local config = require 'config.server'.registry

local People = {}

local PHOTO = '^data:image/jpeg;base64,[A-Za-z0-9+/]+=*$'

function People.areClose(source, target)
    if source == target or type(target) ~= 'number' then return false end
    local a, b = GetPlayerPed(source), GetPlayerPed(target)
    return a ~= 0 and b ~= 0 and GetPlayerRoutingBucket(source) == GetPlayerRoutingBucket(target)
        and #(GetEntityCoords(a) - GetEntityCoords(b)) <= 3.5
end

---@param text string clé de traduction de la demande
function People.consents(target, asker, text)
    return lib.callback.await('forensics:consent', target, text, asker.name, config.consentSeconds) == true
end

---@return string? photo, seulement si elle a la forme attendue
function People.cleanPhoto(photo)
    if type(photo) == 'string' and #photo <= config.maxPhoto and photo:find(PHOTO) then return photo end
end

return People
