lib.locale()

local config = require 'config.server'.traces
local Analyses = require 'server.lab.analyses'
local Audit = require 'server.core.audit'
local Blood = require 'server.traces.blood'
local Casings = require 'server.traces.casings'
local Clock = require 'server.core.clock'
local Contracts = require 'server.cleaner.contracts'
local Database = require 'server.core.database'
local Framework = require 'bridge.framework.esx'
local Gloves = require 'server.cleaner.gloves'
local Indicators = require 'server.staff.indicators'
local Prints = require 'server.traces.prints'
local Profiles = require 'server.core.profiles'
local Registry = require 'server.registry.registry'
local Residue = require 'server.traces.residue'
local Samples = require 'server.evidence.samples'
local Saver = require 'server.core.saver'
local Scenes = require 'server.staff.scenes'
local Sessions = require 'server.core.sessions'
local Stations = require 'server.registry.stations'
local Store = require 'server.traces.store'
local Supplier = require 'server.cleaner.supplier'
local Uv = require 'server.evidence.uv'
local Vehicles = require 'server.traces.vehicles'

local cleanerJob = require 'config.server'.cleaning.job

local ready = false

local function ensureProfile(source)
    local player = Framework.getPlayer(source)
    if not player then return end
    Profiles.get(player.citizenId)
    Profiles.seen(player.citizenId)
end

Framework.onLoaded(function(source)
    if not ready then return end
    ensureProfile(source)
    local player = Framework.getPlayer(source)
    if player then Contracts.payBack(player.citizenId) end
end)

local function start()
    Database.migrate()
    Audit.purge()
    Clock.load()
    Scenes.load()
    Indicators.load()
    Store.load()
    Registry.load()
    Stations.load()
    Analyses.load()
    Contracts.load()
    Supplier.load()
    if cleanerJob then Framework.ensureJob(cleanerJob.name, cleanerJob.label, cleanerJob.grades) end
    ready = true

    Vehicles.start()
    Gloves.start()
    Prints.start()
    Blood.start()
    Casings.start()
    Residue.start()
    Uv.start()
    Samples.start()
    Analyses.start()
    Contracts.start()

    require 'server.evidence.collect'
    require 'server.evidence.swab'
    require 'server.evidence.casings'
    require 'server.cleaner.cleaning'
    require 'server.registry.draw'
    require 'server.registry.enrol'
    require 'server.lab.lab'
    require 'server.lab.samd'
    require 'server.staff.dashboard'

    require 'server.dev.commands'
    require 'server.dev.selftest'

    -- Joueurs déjà connectés quand la ressource redémarre
    for _, source in ipairs(Framework.getSources()) do ensureProfile(source) end

    local total, ground = Store.count()
    print(('socle prêt : %d traces, dont %d au sol'):format(total, ground))

    CreateThread(function()
        local elapsed = 0
        while true do
            Wait(config.saveInterval * 1000)
            elapsed = elapsed + config.saveInterval

            if elapsed >= config.clockInterval or Saver.hasChanges() then
                Saver.save()
                elapsed = 0
            end
        end
    end)

    CreateThread(function()
        while true do
            Wait(config.sweepInterval * 1000)
            Store.sweep()
            Sessions.sweep()
        end
    end)
end

MySQL.ready(function()
    local ok, message = pcall(start)
    if not ok then lib.print.error('le socle n\'a pas démarré :', message) end
end)

local function saveBeforeStop()
    if ready then Saver.saveNow() end
end

AddEventHandler('onResourceStop', function(resource)
    if resource == cache.resource then saveBeforeStop() end
end)

AddEventHandler('txAdmin:events:serverShuttingDown', saveBeforeStop)
