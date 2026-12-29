-- Ce que l'écran du labo SAPD peut demander.
local config = require 'config.server'.lab
local Analyses = require 'server.lab.analyses'
local Audit = require 'server.core.audit'
local Framework = require 'bridge.framework.esx'
local Guard = require 'server.core.guard'
local Inventory = require 'bridge.inventory.ox'
local Registry = require 'server.registry.registry'
local Samples = require 'server.evidence.samples'
local Scenes = require 'server.staff.scenes'
local Sessions = require 'server.core.sessions'
local Stations = require 'server.registry.stations'

local REPORT_ITEM = 'forensic_report'

local function enter(source, stationId)
    local station = Stations.get(stationId, 'lab')
    if not station then return nil, 'invalid_target' end
    local officer, reason = Guard.check(source, 'lab', station.coords)
    if not officer then return nil, reason end
    return officer, station
end

local function machine(stationId, kind)
    local analysis = Analyses.current(stationId, kind)
    if not analysis then return end
    -- Durées restantes : l'horloge du joueur peut être décalée.
    return {
        seal = analysis.seal,
        left = math.max(0, analysis.readyAt - os.time()),
        total = math.max(1, analysis.readyAt - analysis.startedAt)
    }
end

lib.callback.register('forensics:lab:state', function(source, stationId)
    local officer, reason = enter(source, stationId)
    if not officer then return nil, reason end

    return {
        officer = officer.name,
        time = os.date('%H:%M'),
        seals = Samples.carried(source),
        machines = { print = machine(stationId, 'print'), blood = machine(stationId, 'blood'), casing = machine(stationId, 'casing') },
        reports = Analyses.recent(),
        week = Analyses.week(),
        people = Registry.count('print')
    }
end)

lib.callback.register('forensics:lab:start', function(source, stationId, sealNumber)
    local officer, station = enter(source, stationId)
    if not officer then return nil, station end
    if type(sealNumber) ~= 'string' or not Samples.isCarried(source, sealNumber) then return nil, 'missing_seal' end
    local sample = MySQL.single.await('SELECT id, kind, markers, state, payload, scene FROM forensic_samples WHERE seal_number = ?', { sealNumber })
    if not sample or not config.seconds[sample.kind] or sample.state ~= 'sealed' then return nil, 'already_analysed' end
    if Analyses.isBusy(station.id, sample.kind) then return nil, 'machine_busy' end

    local lot = sample.kind == 'casing' and json.decode(sample.payload)
    local read = lot and 1 or #sample.markers:gsub('_', '')
    if read == 0 then
        -- Rien à chercher : le rapport sort tout de suite.
        local analysis = Analyses.begin({ id = sample.id, seal = sealNumber, kind = sample.kind }, station.id, officer, 0, 0)
        if not analysis then return nil, 'machine_busy' end
        return { unusable = true, kind = sample.kind, report = Analyses.close(analysis) }
    end

    local token, busy = Sessions.start(source, 'lab', 'sample:' .. sample.id, {
        minMs = config.minGesture, ttl = config.gestureTtl,
        data = { sample = { id = sample.id, seal = sealNumber, kind = sample.kind }, stationId = station.id, lot = lot, scene = sample.scene }
    })
    if not token then return nil, busy end

    -- La gravure est ce que l'agent lit au microscope. Sans numéro, il voit un métal limé.
    if lot then return { token = token, kind = 'casing', serial = lot.serial, caliber = lot.caliber, seed = sample.id } end

    -- Le client apprend quels marqueurs sont lisibles, pas leur valeur.
    return { token = token, kind = sample.kind, need = read, mask = sample.markers:gsub('%a', 'X'), seed = sample.id }
end)

lib.callback.register('forensics:lab:finish', function(source, token, answer)
    local session, reason = Sessions.finish(source, 'lab', token, 1)
    if not session then return nil, reason end

    local officer, station = enter(source, session.data.stationId)
    if not officer then return nil, station end
    if not Samples.isCarried(source, session.data.sample.seal) then return nil, 'missing_seal' end

    local lot, lost = session.data.lot, answer
    if lot then
        -- Une erreur ne coûte rien : l'agent recommence.
        local right = answer == false and not lot.serial
        if lot.serial then right = Analyses.plainSerial(answer) == Analyses.plainSerial(lot.serial) end
        if not right then return nil, 'wrong_serial' end
        lost = 0
    end

    lost = type(lost) == 'number' and lost == lost and math.floor(math.max(0, math.min(config.maxLost, lost))) or config.maxLost
    local analysis = Analyses.begin(session.data.sample, station.id, officer, lost, config.seconds[session.data.sample.kind])
    if not analysis then return nil, 'machine_busy' end
    local number = Analyses.close(analysis)

    Scenes.work(session.data.scene, Sessions.seconds(session) + config.seconds[session.data.sample.kind])
    Audit.log('lab_' .. session.data.sample.kind, officer.citizenId, session.data.sample.seal, { lost = lost })
    return number and { report = number } or machine(station.id, session.data.sample.kind) or true
end)

local function carriesReport(source, number)
    for _, item in ipairs(Inventory.slots(source, REPORT_ITEM)) do
        if item.metadata.report == number then return true end
    end
    return false
end

---Au poste du labo, ou avec le rapport papier en poche
lib.callback.register('forensics:report', function(source, number, stationId)
    if type(number) ~= 'string' then return nil, 'invalid_target' end
    if not carriesReport(source, number) then
        local officer, reason = enter(source, stationId)
        if not officer then return nil, reason end
    end
    local report = Analyses.report(number)
    if not report then return nil, 'invalid_target' end
    return report
end)

lib.callback.register('forensics:report:print', function(source, stationId, number)
    local officer, reason = enter(source, stationId)
    if not officer then return nil, reason end
    if type(number) ~= 'string' or not Analyses.report(number) then return nil, 'invalid_target' end
    if carriesReport(source, number) then return nil, 'already_printed' end
    if not Inventory.add(source, REPORT_ITEM, { report = number, description = number }) then return nil, 'inventory_full' end

    Audit.log('report_printed', officer.citizenId, number)
    return true
end)

Analyses.onFinished(function(analysis, number)
    for _, source in ipairs(Framework.getSources()) do
        local player = Framework.getPlayer(source)
        if player and player.citizenId == analysis.startedBy then
            Framework.notify(source, 'success', locale('report_ready', number))
            TriggerClientEvent('forensics:lab:ready', source, number, analysis.seal)
        end
    end
end)
