-- Prélèvement d'une tache de sang : agenouillé devant la vraie tache, coton-tige à la souris.
local Nui = require 'client.nui'
local Scene = require 'client.scene'

local Swab = {}

---@param id string trace
---@param after function appelé à la fin, quoi qu'il arrive
function Swab.run(id, point, seat, after)
    local start, reason = lib.callback.await('forensics:swab:start', false, id)
    if not start then
        Nui.refuse(reason)
        return after()
    end

    local finished = false
    local street = GetStreetNameFromHashKey(GetStreetNameAtCoord(point.x, point.y, point.z))

    Scene.start({
        point = point, anim = seat and 'dust' or 'kneel',
        from = not seat and point + vec3(0.0, 0.0, 1.0) - GetEntityForwardVector(cache.ped) * 0.45 or nil,
        onStop = Nui.close
    })

    Nui.open('swab', { seed = joaat(id) & 0xFFFF, gloves = LocalPlayer.state.forensicGloves == true }, {
        onEvent = {
            finish = function(score, caseRef)
                finished = true
                return lib.callback.await('forensics:swab:finish', false, start.token, score, caseRef, street)
            end
        },
        onClose = function()
            Scene.stop()
            if not finished then TriggerServerEvent('forensics:cancel') end
            after()
        end
    })
end

return Swab
