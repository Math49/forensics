-- Adaptateur lation_247robbery. On écoute ses événements, sans modifier son code.
local RESOURCE = 'lation_247robbery'

local Robbery = {}

function Robbery.places()
    local file = GetResourceState('cfx-gabz-247') == 'started' and 'gabz'
        or GetResourceState('cfx-fm-supermarkets') == 'started' and 'fmshop'
        or 'default'
    local source = LoadResourceFile(RESOURCE, ('data/%s.lua'):format(file))
    local chunk = source and load(source, '@' .. RESOURCE, 't', { vec3 = vec3, vector3 = vector3 })
    local ok, data = pcall(chunk or error)
    if not ok or type(data) ~= 'table' then return {} end

    local places = {}
    for kind, list in pairs(data) do places[kind:lower()] = list end
    return places
end

---@param handler fun(source: number, place: string, coords: vector3)
function Robbery.onTouched(handler)
    if GetResourceState(RESOURCE) == 'missing' then return end

    local places = Robbery.places()

    -- Le client peut envoyer ces événements sans braquer : il ne ferait que laisser ses propres
    -- empreintes, et seulement s'il est devant la caisse ou le coffre.
    local function listen(event, kind, place)
        RegisterNetEvent(event, function()
            local source = source
            local ped = GetPlayerPed(source)
            if ped == 0 then return end

            local position = GetEntityCoords(ped)
            for _, coords in ipairs(places[kind] or {}) do
                if #(position - coords) <= 2.5 then return handler(source, place, coords) end
            end
        end)
    end

    listen(RESOURCE .. ':CompleteRegisterRobbery', 'registers', 'place_register')
    listen(RESOURCE .. ':CompleteSafeRobbery', 'safes', 'place_safe')
end

return Robbery
