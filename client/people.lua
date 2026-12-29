-- Personne la plus proche.
local People = {}

---@return number? serverId, number? ped
function People.nearest()
    local player, ped = lib.getClosestPlayer(GetEntityCoords(cache.ped), 3.0, false)
    if player then return GetPlayerServerId(player), ped end
end

return People
