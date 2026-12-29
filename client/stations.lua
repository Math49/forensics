-- Postes placés par le staff : labo, fichier, SAMD, fournisseur.
local config = require 'config.client'
local Job = require 'client.job'
local Nui = require 'client.nui'
local People = require 'client.people'
local Photo = require 'client.photo'
local Prompt = require 'client.prompt'
local Scene = require 'client.scene'

local zones, places = {}, {}
local running = false
local locked, revealed = 0, 0   -- heures de fin, en millisecondes

---Appel au serveur, avec le numéro du poste ajouté ici
local function ask(name, ...)
    return lib.callback.await('forensics:' .. name, false, ...)
end

local function sit(station, point)
    Scene.start({ point = point, anim = 'type', distance = 0.95, onStop = Nui.close })
end

local function openLab(station, point)
    if Nui.isOpen() then return end
    local state, reason = ask('lab:state', station.id)
    if not state then return Nui.refuse(reason) end

    sit(station, point)
    Nui.open('lab', state, {
        onEvent = {
            state = function() return ask('lab:state', station.id) end,
            start = function(seal) return ask('lab:start', station.id, seal) end,
            finish = function(token, answer) return ask('lab:finish', token, answer) end,
            report = function(number) return ask('report', number, station.id) end,
            print = function(number) return ask('report:print', station.id, number) end
        },
        onClose = function()
            TriggerServerEvent('forensics:cancel')
            Scene.stop()
        end
    })
end

local function openRegistry(station, point)
    if Nui.isOpen() then return end

    sit(station, point)
    Nui.open('registry', {}, {
        onEvent = {
            search = function(text) return ask('registry:search', station.id, text) end,
            remove = function(id) return ask('registry:remove', station.id, id) end,
            add = function()
                local target, ped = People.nearest()
                if not target then return nil, 'nobody_near' end

                local start, reason = ask('registry:start', station.id, target)
                if not start then return nil, reason end
                if not Nui.isOpen() then
                    TriggerServerEvent('forensics:cancel')
                    return
                end

                Nui.send('photo')
                local photo = Photo.take(ped)
                Wait(1500)   -- lecture des doigts
                return ask('registry:finish', start.token, photo)
            end
        },
        onClose = function()
            TriggerServerEvent('forensics:cancel')
            Scene.stop()
        end
    })
end

local function openSamd(station, point)
    if Nui.isOpen() then return end
    local state, reason = ask('samd:state', station.id)
    if not state then return Nui.refuse(reason) end

    sit(station, point)
    Nui.open('samd', state, {
        onEvent = {
            state = function() return ask('samd:state', station.id) end,
            search = function(code) return ask('samd:search', station.id, code) end,
            print = function(request, removed) return ask('samd:print', station.id, request, removed) end,
            register = function(tube) return ask('samd:register', station.id, tube) end
        },
        onClose = Scene.stop
    })
end

local function openSupplier(station)
    if Nui.isOpen() then return end
    local state, reason = ask('supplier:state', station.id)
    if not state then return Nui.refuse(reason) end

    Nui.open('supplier', state, {
        onEvent = {
            state = function() return ask('supplier:state', station.id) end,
            buy = function(item) return ask('supplier:buy', station.id, item) end,
            lot = function(lot) return ask('supplier:lot', station.id, lot) end
        }
    })
end

-- La police peut interroger le fournisseur sur un numéro de lot.
local supplierJobs = {}
for _, list in ipairs({ config.cleanerJobs, config.policeJobs }) do
    for _, job in ipairs(list) do supplierJobs[#supplierJobs + 1] = job end
end

-- jobs : métiers qui peuvent s'en servir. seen : métiers qui voient le cercle au sol.
local KINDS = {
    lab = { label = 'target_lab', icon = 'microscope', jobs = config.policeJobs, open = openLab },
    registry = { label = 'target_registry', icon = 'address-card', jobs = config.policeJobs, open = openRegistry },
    samd = { label = 'target_samd', icon = 'dna', jobs = config.medicJobs, open = openSamd },
    -- La police peut parler au fournisseur, mais doit le trouver elle-même.
    supplier = { label = 'target_supplier', icon = 'flask', jobs = supplierJobs, seen = config.cleanerJobs, open = openSupplier }
}

local function use(place)
    if GetGameTimer() < locked or Nui.isOpen() then return end
    locked = GetGameTimer() + 1000
    place.kind.open(place.station, place.point)
end

local function drawRing(place, away)
    local settings = config.stations
    local color = settings.colors[place.station.kind]
    local alpha = math.floor(180 * math.min(1.0, (settings.range - away) / 3.0))
    DrawMarker(27, place.floor.x, place.floor.y, place.floor.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
        settings.size, settings.size, settings.size, color[1], color[2], color[3], alpha, false, false, 2, true, nil, nil, false)
end

---Cercle au sol et invite « [E] », même sans meuble à viser
local function run()
    local shown

    while #places > 0 do
        local wait = 500
        local feet = GetEntityCoords(cache.ped)
        local reveal = GetGameTimer() < revealed
        local near, nearest

        for _, place in ipairs(places) do
            local away = #(place.station.coords - feet)
            if away < config.stations.range then
                local allowed = Job.isIn(place.kind.jobs)
                if reveal or allowed and (not place.kind.seen or Job.isIn(place.kind.seen)) then
                    wait = 0
                    drawRing(place, away)
                end
                if allowed and away < config.stations.reach then
                    wait = 0
                    if not nearest or away < nearest then near, nearest = place, away end
                end
            end
        end

        if near and (cache.vehicle or Nui.isOpen() or IsEntityDead(cache.ped) or LocalPlayer.state.isHandcuffed) then near = nil end
        if near ~= shown then
            Prompt.set('stations')
            shown = near
        end
        if near and Prompt.set('stations', locale('station_prompt', locale(near.kind.label)), near.kind.icon) and IsControlJustPressed(0, 38) then
            CreateThread(function() use(near) end)
        end
        Wait(wait)
    end

    Prompt.set('stations')
    running = false
end

RegisterNetEvent('forensics:stations', function(list)
    for _, zone in ipairs(zones) do exports.ox_target:removeZone(zone, true) end
    zones, places = {}, {}

    for _, station in ipairs(list) do
        local kind = KINDS[station.kind]
        if kind then
            -- Le staff se tient devant le meuble : l'écran est juste devant lui.
            local angle = math.rad(station.heading)
            local place = {
                station = station, kind = kind,
                point = station.coords + vec3(-math.sin(angle) * 0.7, math.cos(angle) * 0.7, 0.25),
                floor = station.coords - vec3(0.0, 0.0, 0.95)
            }
            places[#places + 1] = place

            zones[#zones + 1] = exports.ox_target:addSphereZone({
                coords = place.point, radius = config.stationRadius, drawSprite = kind.seen == nil,
                options = {
                    name = 'forensics:station', label = locale(kind.label), icon = 'fa-solid fa-' .. kind.icon,
                    groups = kind.jobs, distance = 2.0,
                    onSelect = function() use(place) end
                }
            })
        end
    end

    if #places > 0 and not running then
        running = true
        CreateThread(run)
    end
end)

---Le staff vient de placer un poste ou demande à les voir : tous les cercles, quel que soit son métier
RegisterNetEvent('forensics:stations:reveal', function(seconds)
    revealed = GetGameTimer() + seconds * 1000
end)

RegisterNetEvent('forensics:lab:ready', function(number, seal)
    Nui.send('ready', { number = number, seal = seal })
end)

-- Rapport papier, lisible partout
exports('openReport', function(_, slot)
    if Nui.isOpen() or not slot.metadata.report then return end
    local report, reason = ask('report', slot.metadata.report)
    if not report then return Nui.refuse(reason) end
    exports.ox_inventory:closeInventory()
    Nui.open('report', report, {})
end)

-- Compte rendu du SAMD, lisible par celui qui l'a en poche
exports('openMedicalReport', function(_, slot)
    if Nui.isOpen() or not slot.metadata.report then return end
    local report, reason = ask('samd:report', slot.metadata.report)
    if not report then return Nui.refuse(reason) end
    exports.ox_inventory:closeInventory()
    Nui.open('medical', report, {})
end)

-- Lecteur portable
local function scan(target)
    if Nui.isOpen() then return end
    lib.notify({ type = 'inform', title = locale('ui_scanner'), description = locale('scanner_waiting') })

    local card, reason = ask('scanner', target)
    if card == nil then return Nui.refuse(reason) end
    if card == false then
        return lib.notify({ type = 'inform', title = locale('ui_scanner'), description = locale('scanner_unknown') })
    end
    Nui.open('card', card, {})
end

exports('useScanner', function()
    exports.ox_inventory:closeInventory()
    local target = People.nearest()
    if not target then return Nui.refuse('nobody_near') end
    scan(target)
end)

exports.ox_target:addGlobalPlayer({
    name = 'forensics:scan', label = locale('target_scanner'), icon = 'fa-solid fa-fingerprint',
    groups = config.policeJobs, items = 'print_scanner', distance = 2.5,
    onSelect = function(data) scan(GetPlayerServerId(NetworkGetPlayerIndexFromPed(data.entity))) end
})

-- Accord de la personne
local CONSENT_TITLES = { consent_draw = 'draw_title', consent_residue = 'residue_title' }
lib.callback.register('forensics:consent', function(text, officer, seconds)
    -- Sans réponse à temps, la fenêtre rejette la demande : c'est un refus.
    local ok, answer = pcall(lib.alertDialog, {
        header = locale(CONSENT_TITLES[text] or 'consent_title'), content = locale(text, officer), centered = true, cancel = true,
        labels = { confirm = locale('accept'), cancel = locale('refuse') }
    }, seconds * 1000)
    return ok and answer == 'confirm'
end)
