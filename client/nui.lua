-- Échanges avec l'interface. Une seule fenêtre à la fois.
local Nui = {}

local current   -- { name, onEvent, onClose }

---@param name string? écran précis, sinon n'importe lequel
function Nui.isOpen(name)
    return current ~= nil and (not name or current.name == name)
end

local function strings()
    local texts = {}
    for key, text in pairs(lib.getLocales()) do
        if key:sub(1, 3) == 'ui_' then texts[key:sub(4)] = text end
    end
    return texts
end

---@param name string écran à afficher
---@param handlers { onEvent: table<string, function>, onClose: function? }
function Nui.open(name, data, handlers)
    if current then return false end
    current = { name = name, onEvent = handlers.onEvent or {}, onClose = handlers.onClose }
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open', screen = name, data = data, texts = strings() })
    return true
end

function Nui.send(action, data)
    SendNUIMessage({ action = action, data = data })
end

function Nui.close()
    if not current then return end
    local closing = current
    current = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    if closing.onClose then closing.onClose() end
end

RegisterNUICallback('event', function(body, reply)
    if not current or type(body) ~= 'table' then return reply(false) end
    if body.name == 'close' then
        reply(true)
        return Nui.close()
    end

    local handler = current.onEvent[body.name]
    if not handler then return reply(false) end

    -- Sans réponse, l'écran attendrait sans fin : une panne se dit toujours.
    local ok, result, reason = pcall(handler, table.unpack(body.args or {}, 1, 4))
    if not ok then
        print(('^1%s : %s^7'):format(body.name, result))
        result, reason = nil, 'default'
    end
    reply({ result = result, error = result == nil and reason and Nui.reason(reason) or nil })
end)

---Traduit un refus du serveur
function Nui.reason(code)
    local key = 'error_' .. tostring(code)
    local text = locale(key)
    return text ~= key and text or locale('error_default')
end

function Nui.refuse(code)
    lib.notify({ type = 'error', title = locale('title'), description = Nui.reason(code) })
end

return Nui
