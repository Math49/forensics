-- Métier du joueur, pour n'afficher que ce qui le concerne. Le serveur refait toujours le contrôle.
local Job = {}

local current

local function read(job)
    current = job and job.name
end

RegisterNetEvent('esx:setJob', read)
RegisterNetEvent('esx:playerLoaded', function(player) read(player.job) end)
read(exports.es_extended:getSharedObject().GetPlayerData().job)

---@param list string[]
function Job.isIn(list)
    return current ~= nil and lib.table.contains(list, current)
end

return Job
