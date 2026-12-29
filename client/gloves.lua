-- Gants visibles sur le personnage. Leur effet est décidé par le serveur.
local config = require 'config.client'.gloves

local bare   -- bras d'origine

local function show(worn)
    local ped = cache.ped
    LocalPlayer.state:set('forensicGloves', worn, false)

    if not worn then
        -- Rien à remettre si la tenue a changé entre-temps
        if bare and GetPedDrawableVariation(ped, 3) == bare.gloves then
            SetPedComponentVariation(ped, 3, bare.drawable, bare.texture, 0)
        end
        bare = nil
        return
    end

    local model = GetEntityModel(ped)
    local set = model == `mp_m_freemode_01` and config.male or model == `mp_f_freemode_01` and config.female
    local drawable = GetPedDrawableVariation(ped, 3)
    local gloves = set and set[drawable]
    if not gloves or not IsPedComponentVariationValid(ped, 3, gloves, config.texture) then return end

    bare = { drawable = drawable, texture = GetPedTextureVariation(ped, 3), gloves = gloves }
    SetPedComponentVariation(ped, 3, gloves, config.texture, 0)
end

RegisterNetEvent('forensics:gloves', function(worn)
    if cache.vehicle == false or cache.vehicle == nil then
        if DoesAnimDictExist('nmt_3_rcm-10') then
            lib.requestAnimDict('nmt_3_rcm-10')
            TaskPlayAnim(cache.ped, 'nmt_3_rcm-10', 'cs_nigel_dual-10', 4.0, -4.0, 1200, 49, 0.0, false, false, false)
            RemoveAnimDict('nmt_3_rcm-10')
            Wait(900)
        end
    end
    show(worn)
end)
