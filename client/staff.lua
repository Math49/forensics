-- Tableau de bord du staff, ouvert par /forensics tableau. Le serveur vérifie le droit à chaque appel.
local Nui = require 'client.nui'

local function ask(name, ...)
    return lib.callback.await('forensics:staff:' .. name, false, ...)
end

RegisterNetEvent('forensics:staff:open', function()
    if Nui.isOpen() then return end
    local state, reason = ask('state')
    if not state then return Nui.refuse(reason) end

    local events = {}
    for _, name in ipairs({ 'state', 'reports', 'report', 'journal', 'reset' }) do
        events[name] = function(...) return ask(name, ...) end
    end
    Nui.open('staff', state, { onEvent = events })
end)
