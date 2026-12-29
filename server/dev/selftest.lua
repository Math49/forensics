-- Contrôles automatiques du socle. Console du serveur uniquement : forensics_selftest
-- N'écrit rien dans les traces réelles : les siennes sont retirées à la fin.
local Stations = require 'server.registry.stations'
local Analyses = require 'server.lab.analyses'
local Blood = require 'server.traces.blood'
local Casings = require 'server.traces.casings'
local Cleaning = require 'server.cleaner.cleaning'
local Clock = require 'server.core.clock'
local Contracts = require 'server.cleaner.contracts'
local Dashboard = require 'server.staff.dashboard'
local Database = require 'server.core.database'
local Framework = require 'bridge.framework.esx'
local Indicators = require 'server.staff.indicators'
local Inventory = require 'bridge.inventory.ox'
local Markers = require 'server.core.markers'
local Prints = require 'server.traces.prints'
local Profiles = require 'server.core.profiles'
local Registry = require 'server.registry.registry'
local Robbery = require 'bridge.robbery.lation'
local Residue = require 'server.traces.residue'
local Samd = require 'server.lab.samd'
local Samples = require 'server.evidence.samples'
local Saver = require 'server.core.saver'
local Scenes = require 'server.staff.scenes'
local Sessions = require 'server.core.sessions'
local Shots = require 'server.traces.shots'
local Store = require 'server.traces.store'
local Supplier = require 'server.cleaner.supplier'
local Surface = require 'server.evidence.surface'
local Uv = require 'server.evidence.uv'
local Vehicles = require 'server.traces.vehicles'

local tests = {}

function tests.lecture()
    local profile, order = 'ABCDABCDAB', '1234567890'
    assert(Markers.read(profile, order, 100) == 'ABCDABCD__', 'plafond de 8')
    assert(Markers.read(profile, order, 59.9) == 'ABCDA_____', 'dizaine inférieure')
    assert(Markers.read(profile, order, 59.9, 2) == 'ABC_______', 'marqueurs perdus au mini-jeu')
    assert(Markers.read(profile, order, 19.9) == '__________', 'inexploitable sous 20')
    assert(Markers.read(profile, '0987654321', 20) == '________AB', 'dixième marqueur')

    for _ = 1, 200 do
        local seen, new = {}, Markers.newOrder()
        for digit in new:gmatch('%d') do seen[digit] = true end
        local count = 0
        for _ in pairs(seen) do count = count + 1 end
        assert(#new == 10 and count == 10, 'ordre incomplet')
        assert(Markers.newProfile():match('^[ABCD]+$'), 'profil invalide')
    end
end

function tests.comparaison()
    local people = {
        { citizenId = '1', name = 'Zoé', profile = 'AAAAAAAAAA' },
        { citizenId = '2', name = 'Abel', profile = 'AAAAABBBBB' },
        { citizenId = '3', name = 'Marc', profile = 'BAAAAAAAAA' },
        { citizenId = '4', name = 'Loin', profile = 'BBAAAAAAAA' }
    }
    local list = assert(Markers.findSuspects('AAAAA_____', people))
    assert(#list == 3, 'trois noms attendus')
    assert(list[1].name == 'Abel' and list[1].percent == 50, 'égalité classée par nom')
    assert(list[2].name == 'Zoé' and list[2].percent == 50, 'égalité au meilleur score')
    assert(list[3].name == 'Marc' and list[3].percent == 40, 'un marqueur près')

    local crowd = {}
    for i = 1, 9 do crowd[i] = { citizenId = tostring(i), name = 'P' .. i, profile = 'AAAAAAAAAA' } end
    local none, reason = Markers.findSuspects('AAA_______', crowd)
    assert(none == nil and reason == 'too_many_matches', 'liste trop longue refusée')

    crowd[9].profile = 'BAAAAAAAAA'
    assert(#Markers.findSuspects('AAA_______', crowd) == 8, 'les noms proches ne débordent pas')
    assert(select(2, Markers.findSuspects('__________', crowd)) == 'unreadable', 'lecture vide refusée')
end

function tests.sessions()
    local A, B = -101, -102
    local token = assert(Sessions.start(A, 'geste', 'cible', { minMs = 60 }))
    assert(select(2, Sessions.start(B, 'geste', 'cible', { minMs = 0 })) == 'busy', 'cible verrouillée')
    assert(select(2, Sessions.finish(B, 'geste', token, 1)) == 'invalid_session', 'jeton d\'un autre joueur')
    assert(select(2, Sessions.finish(A, 'autre', token, 1)) == 'invalid_session', 'jeton d\'une autre action')
    assert(select(2, Sessions.finish(A, 'geste', token, 1)) == 'too_fast', 'geste trop rapide')
    assert(select(2, Sessions.finish(A, 'geste', token, 1)) == 'invalid_session', 'jeton déjà utilisé')

    local function score(value)
        local session, result = Sessions.finish(A, 'geste', Sessions.start(A, 'geste', 'cible', { minMs = 0 }), value)
        assert(session, result)
        return result
    end
    assert(score(5) == 1.0, 'note bornée à 100 %')
    assert(score(-3) == 0.7, 'note bornée à 70 %')
    assert(score(0 / 0) == 0.7, 'NaN')
    assert(score('1') == 0.7, 'note qui n\'est pas un nombre')

    token = Sessions.start(A, 'geste', 'cible', { minMs = 0, ttl = 0.05 })
    Wait(150)
    assert(not Sessions.isLocked('cible'), 'verrou libéré à l\'expiration')
    assert(not Sessions.finish(A, 'geste', token, 1), 'session expirée')

    Sessions.start(A, 'geste', 'cible', { minMs = 0 })
    Sessions.cancel(A)
    assert(not Sessions.isLocked('cible'), 'verrou libéré au départ du joueur')
end

function tests.profils()
    local id = 'test:selftest'
    local first = Profiles.get(id)
    local row = MySQL.single.await('SELECT dna, print FROM forensic_profiles WHERE citizen_id = ?', { id })
    assert(row.dna == first.dna and row.print == first.print, 'profil relu')
    MySQL.update.await('DELETE FROM forensic_profiles WHERE citizen_id = ?', { id })
end

function tests.traces()
    -- Loin de la carte et dans une instance à part : jamais mélangées à de vraies traces.
    local at, bucket = vec3(-9000.0, 9000.0, 10.0), 987654
    local function add(offset, extra)
        local data = {
            kind = 'blood', citizenId = 'test:selftest', support = 'ground', coords = at + offset,
            bucket = bucket, quality = 80, clock = 'blood_outdoor', payload = { test = true }
        }
        for key, value in pairs(extra or {}) do data[key] = value end
        return Store.add(data)
    end

    local near = add(vec3(1.0, 0.0, 0.0))
    local other = add(vec3(-14.0, 0.0, 0.0))
    local far = add(vec3(40.0, 0.0, 0.0))
    local casing = add(vec3(0.0, 1.0, 0.0), { kind = 'casing', clock = 'casing', payload = { test = true, serial = 'X"\'é' } })
    local item = add(vec3(0.0, 0.0, 0.0), { kind = 'print', support = 'item', ref = 'selftest', clock = 'print_object' })

    assert(#Store.near(at, 15.0, bucket) == 3, 'recherche à 15 m, entre deux cases')
    assert(#Store.near(at, 15.0, bucket, 'casing') == 1, 'recherche par type')
    assert(#Store.near(at, 15.0, 0) == 0, 'instances séparées')
    assert(#Store.on('item', 'selftest') == 1, 'recherche par objet')
    assert(Store.quality(casing) == 100, 'une douille ne s\'abîme pas')
    assert(casing.marker_order == nil, 'une douille n\'a pas de marqueurs')

    near.clock_at_deposit = Clock.now('blood_outdoor') - 1
    assert(math.abs(Store.quality(near) - 40) < 0.01, 'moitié après une demi-vie')
    near.clock_at_deposit = Clock.now('blood_outdoor') + 5
    assert(Store.quality(near) == 80, 'jamais au-dessus du dépôt')
    casing.clock_at_deposit = Clock.now('casing') - 1
    assert(Store.quality(casing) == 0, 'douille retirée après 12 h')

    Store.scale(other.id, 0.5)
    assert(math.abs(Store.quality(other) - 40) < 0.1, 'qualité divisée par deux')

    while not Saver.save() do Wait(50) end
    local rows = MySQL.query.await('SELECT id, payload, citizen_id FROM forensic_traces WHERE bucket = ?', { bucket })
    assert(#rows == 5, 'cinq traces en base, trouvé ' .. #rows)
    for _, row in ipairs(rows) do
        if row.id == casing.id then
            assert(json.decode(row.payload).serial == 'X"\'é', 'contenu conservé')
        end
    end

    Store.sweep()
    assert(not Store.get(casing.id) and Store.get(far.id), 'balayage des traces usées')
    for _, trace in ipairs({ near, other, far, item }) do Store.remove(trace.id) end
    while not Saver.save() do Wait(50) end
    local left = MySQL.scalar.await('SELECT COUNT(*) FROM forensic_traces WHERE bucket = ?', { bucket })
    assert(left == 0, 'traces effacées de la base')
end

function tests.valeurs_vides()
    local lines, params = Database.values({ { a = 1, c = false }, { b = 'x' } }, { 'a', 'b', 'c' })
    assert(lines == '(?,NULL,?),(NULL,?,NULL)' and #params == 3 and params[2] == false, lines)
end

-- Personnages fictifs, retirés à la fin.
local PEOPLE = { 'test:p1', 'test:p2', 'test:p3', 'test:p4', 'test:p5', 'test:p6' }
local OFFICER = { citizenId = 'test:agent', name = 'Agent Test' }

local function cleanPeople()
    MySQL.query.await("DELETE FROM forensic_samd_requests WHERE medic LIKE 'test:%'")
    MySQL.query.await("DELETE FROM forensic_tubes WHERE medic LIKE 'test:%'")
    MySQL.query.await("DELETE a FROM forensic_analyses a JOIN forensic_samples s ON s.id = a.sample_id WHERE s.collected_by = 'test:agent'")
    MySQL.query.await("DELETE c FROM forensic_custody c JOIN forensic_samples s ON s.seal_number = c.seal_number WHERE s.collected_by = 'test:agent'")
    MySQL.query.await("DELETE FROM forensic_samples WHERE collected_by = 'test:agent'")
    MySQL.query.await("DELETE FROM forensic_registry WHERE citizen_id LIKE 'test:p%'")
    MySQL.query.await("DELETE FROM forensic_profiles WHERE citizen_id LIKE 'test:p%'")
    for _, id in ipairs(PEOPLE) do Profiles.forget(id) end
    Registry.load()
    for _, trace in ipairs(Store.on('item', 'selftest-gun')) do Store.remove(trace.id) end
end

local function record(id, name, kind)
    Registry.save(kind or 'print', { citizenId = id, name = name, birthdate = '01/01/1990', height = '180', phone = '' }, OFFICER.citizenId, nil)
end

local function analyse(seal, lost, kind)
    kind = kind or 'print'
    local id = MySQL.scalar.await('SELECT id FROM forensic_samples WHERE seal_number = ?', { seal })
    local analysis = assert(Analyses.begin({ id = id, seal = seal, kind = kind }, 987654, OFFICER, lost, 0), 'station libre')
    assert(Analyses.isBusy(987654, kind), 'station occupée')
    assert(not Analyses.isBusy(987654, kind == 'print' and 'blood' or 'print'), 'l\'autre machine reste libre')
    assert(not Analyses.begin({ id = id, seal = seal, kind = kind }, 987654, OFFICER, 0, 0), 'une seule analyse par station')

    -- Sans durée d'attente, le rapport sort tout de suite et libère la machine.
    local number = assert(Analyses.close(analysis), 'rapport immédiat attendu')
    assert(not Analyses.isBusy(987654, kind) and not Analyses.close(analysis), 'un seul rapport')
    return Analyses.report(number)
end

---Une arme passée par des porteurs successifs, comme en jeu
local function passGun(holders)
    local surface = Prints.itemSurface('selftest-gun')
    for i = 1, #holders do
        Prints.depositFor(holders[i], surface, { 88, 88 })
        Wait(20)   -- deux porteurs n'ont jamais l'arme au même instant
    end
    return Prints.on(surface)
end

-- Critère du lot 2 : une arme passée par 3 joueurs fait ressortir les porteurs enregistrés.
function tests.arme_trois_porteurs()
    cleanPeople()
    record('test:p1', 'Porteur Un')
    record('test:p3', 'Porteur Trois')

    local prints = passGun({ 'test:p1', 'test:p2', 'test:p3' })
    assert(#prints == 3, 'une empreinte par porteur')

    local quality = {}
    for _, trace in ipairs(prints) do quality[trace.citizen_id] = Store.quality(trace) end
    assert(math.abs(quality['test:p3'] - 88) < 0.1, 'dernier porteur intact')
    assert(math.abs(quality['test:p2'] - 66) < 0.1, 'avant-dernier usé une fois')
    assert(math.abs(quality['test:p1'] - 49.5) < 0.1, 'premier usé deux fois')

    local named = {}
    for _, trace in ipairs(prints) do
        local owner = trace.citizen_id
        local seal = assert(Samples.collect(trace, OFFICER, { score = 1, origin = 'Pistolet', contaminated = owner == 'test:p2', caseRef = 'T-1' }))
        assert(seal:match('^SC%-%d%d%d%d%-%d+$'), 'numéro de scellé')
        assert(not Samples.collect(trace, OFFICER, { score = 1, origin = 'Pistolet' }), 'une trace, un seul prélèvement')

        local report = analyse(seal, 0)
        local top = report.result.suspects[1]
        if owner == 'test:p2' then
            assert(report.contaminatedBy == OFFICER.name, 'contamination notée')
            for _, suspect in ipairs(report.result.suspects) do
                assert(suspect.name ~= 'Porteur Deux', 'personne non enregistrée jamais nommée')
            end
        else
            local wanted = owner == 'test:p1' and 'Porteur Un' or 'Porteur Trois'
            local found
            for _, suspect in ipairs(report.result.suspects) do
                if suspect.name == wanted then found = suspect end
            end
            assert(found and found.percent == top.percent, 'porteur enregistré en tête : ' .. wanted)
            assert(found.percent == report.result.read * 10, 'pourcentage')
            named[wanted] = found.percent
            assert(report.caseRef == 'T-1' and not report.contaminatedBy, 'dossier et propreté')
        end

        assert(#report.history == 2, 'historique du scellé')
        assert(not json.encode(report):find('test:p'), 'aucun identifiant de personnage dans le rapport')
    end

    assert(named['Porteur Un'] == 40 and named['Porteur Trois'] == 80, 'scores 40 et 80')
    assert(#Prints.on(Prints.itemSurface('selftest-gun')) == 0, 'arme vide après le relevé')
    cleanPeople()
end

function tests.porteurs_limite()
    cleanPeople()
    local prints = passGun(PEOPLE)
    assert(#prints == 5, 'cinq derniers porteurs, trouvé ' .. #prints)
    for _, trace in ipairs(prints) do assert(trace.citizen_id ~= 'test:p1', 'le plus ancien disparaît') end

    prints = passGun({ 'test:p6', 'test:p6' })
    assert(#prints == 5, 'reprendre son arme n\'ajoute rien')
    for _, trace in ipairs(prints) do
        if trace.citizen_id == 'test:p5' then assert(math.abs(Store.quality(trace) - 66) < 0.1, 'ni n\'use les autres') end
    end
    cleanPeople()
end

function tests.rapport_fige()
    cleanPeople()
    record('test:p1', 'Porteur Un')
    local seal = Samples.collect(passGun({ 'test:p1' })[1], OFFICER, { score = 1, origin = 'Pistolet' })
    local report = analyse(seal, 2)
    assert(report.result.read == 6 and report.result.lost == 2, 'deux marqueurs perdus')
    assert(report.result.rarity == 4096, 'rareté 4^6')

    Registry.revoke('print', Registry.get('print', 'test:p1').id)
    assert(#Analyses.report(report.number).result.suspects == 1, 'rapport conservé après retrait du fichier')
    assert(Registry.get('print', 'test:p1') == nil, 'fiche retirée')

    local weak = passGun({ 'test:p1' })[1]
    Store.scale(weak.id, 0.2)
    report = analyse(Samples.collect(weak, OFFICER, { score = 0.7, origin = 'Pistolet' }), 0)
    assert(report.result.reason == 'unreadable' and #report.result.suspects == 0, 'trace inexploitable')
    cleanPeople()
end

function tests.reprise_analyse()
    cleanPeople()
    record('test:p1', 'Porteur Un')
    local seal = Samples.collect(passGun({ 'test:p1' })[1], OFFICER, { score = 1, origin = 'Pistolet' })
    local id = MySQL.scalar.await('SELECT id FROM forensic_samples WHERE seal_number = ?', { seal })
    assert(Analyses.begin({ id = id, seal = seal, kind = 'print' }, 987654, OFFICER, 0, 3), 'station libre')

    Analyses.load()   -- ce que fait un redémarrage
    local resumed = Analyses.current(987654, 'print')
    assert(resumed and resumed.seal == seal and resumed.readyAt - resumed.startedAt == 3, 'analyse retrouvée')
    Wait(5500)
    assert(not Analyses.isBusy(987654, 'print'), 'station libérée')
    assert(MySQL.scalar.await("SELECT COUNT(*) FROM forensic_analyses WHERE sample_id = ? AND state = 'done'", { id }) == 1, 'un seul rapport')
    cleanPeople()
end

-- Loin de la carte et dans une instance à part
local SCENE, BUCKET = vec3(-9000.0, 9000.0, 10.0), 987655
local MEDIC = { citizenId = 'test:medic', name = 'Dr Test' }

local function cleanScene()
    for _, trace in ipairs(Store.near(SCENE, 200.0, BUCKET)) do Store.remove(trace.id) end
    cleanPeople()
end

-- Critère du lot 3 : une fusillade avec un blessé en fuite aboutit à un compte rendu du SAMD.
function tests.fusillade_samd()
    cleanScene()
    record('test:p1', 'Blesse En Fuite', 'dna')
    record('test:p3', 'Autre Patient', 'dna')
    record('test:p1', 'Blesse En Fuite')

    -- Le blessé saigne sur place, puis 40 m plus loin. Une victime inconnue de la base saigne aussi.
    local first = assert(Blood.dropOnGround('test:p1', SCENE, BUCKET), 'tache sur place')
    local escape = assert(Blood.dropOnGround('test:p1', SCENE + vec3(40.0, 0.0, 0.0), BUCKET), 'tache dans la fuite')
    assert(Blood.dropOnGround('test:p2', SCENE + vec3(3.0, 0.0, 0.0), BUCKET), 'tache de la victime')
    escape.initial_quality = 85

    -- La lampe UV ne montre que ce qui est proche, sans nom ni qualité exacte.
    local seen = Uv.visible(SCENE, BUCKET, {})
    assert(#seen == 2, 'deux taches proches, trouvé ' .. #seen)
    for _, entry in ipairs(seen) do
        for key in pairs(entry) do assert(key == 'id' or key == 'glow' or key == 'coords', 'donnée en trop : ' .. key) end
    end
    assert(not json.encode(seen):find('test:'), 'aucun identifiant de personnage')

    local seal = assert(Samples.collect(escape, OFFICER, { score = 1, origin = 'Tache au sol' }))
    assert(#Store.near(SCENE + vec3(40.0, 0.0, 0.0), 5.0, BUCKET) == 0, 'tache prélevée')
    local report = analyse(seal, 1, 'blood')
    assert(report.result.read == 7 and #report.result.suspects == 0, 'la police lit 7 marqueurs, sans nom')
    assert(report.code and report.code:match('^[A-Z0-9]+$') and #report.code == 6, 'code à 6 caractères')
    assert(not json.encode(report):find('Blesse'), 'aucun nom dans le rapport de police')

    assert(select(2, Samd.search(MEDIC, 'AAAAAA')) == 'unknown_code', 'code inventé refusé')
    local answer = assert(Samd.search(MEDIC, report.code))
    assert(answer.people[1].name == 'Blesse En Fuite' and answer.people[1].percent == 70, 'blessé en tête à 70 %')
    assert(not json.encode(answer):find('test:p'), 'aucun identifiant de personnage chez le soignant')

    local other = { citizenId = 'test:medic2', name = 'Dr Autre' }
    assert(not Samd.print(other, answer.request, {}), 'recherche d\'un autre soignant refusée')
    local number = assert(Samd.print(MEDIC, answer.request, { 99, 'x', 1.5 }), 'lignes inventées ignorées')
    assert(not Samd.print(MEDIC, answer.request, {}), 'un seul compte rendu par recherche')
    local paper = Samd.report(number)
    assert(paper.people[1].name == 'Blesse En Fuite' and paper.medic == 'Dr Test', 'compte rendu nominatif')

    -- Soignant corrompu : le nom disparaît du papier, pas de la base.
    answer = Samd.search(MEDIC, report.code)
    number = Samd.print(MEDIC, answer.request, { 1, 1 })
    paper = Samd.report(number)
    assert(not json.encode(paper):find('Blesse') and paper.removed == nil and paper.original == nil, 'nom retiré sans trace visible')
    local row = MySQL.single.await('SELECT original, removed FROM forensic_samd_requests WHERE report_number = ?', { number })
    assert(row.original:find('Blesse En Fuite') and json.decode(row.removed)[1] == 1, 'liste d\'origine gardée pour le staff')

    assert(Store.get(first.id), 'la première tache reste sur place')
    cleanScene()
end

function tests.sang_limites()
    cleanScene()
    for i = 1, 6 do assert(Blood.dropOnGround('test:p1', SCENE + vec3(i * 1.0, 0.0, 0.0), BUCKET), 'tache ' .. i) end
    assert(not Blood.dropOnGround('test:p2', SCENE, BUCKET), 'pas plus de 6 taches en 15 m')
    assert(Blood.dropOnGround('test:p2', SCENE + vec3(60.0, 0.0, 0.0), BUCKET), 'plus loin, oui')
    assert(not Blood.dropOnGround('test:p1', vec3(299.0, -1440.0, 29.8), BUCKET), 'rien à l\'hôpital')

    assert(Blood.isBleedingWeapon('WEAPON_PISTOL') and Blood.isBleedingWeapon(joaat('WEAPON_KNIFE')), 'balle et lame')
    assert(not Blood.isBleedingWeapon('WEAPON_STUNGUN') and not Blood.isBleedingWeapon('WEAPON_NIGHTSTICK')
        and not Blood.isBleedingWeapon('WEAPON_UNARMED'), 'ni taser, ni matraque, ni poings')

    local trace = Store.near(SCENE, 1.5, BUCKET)[1]
    trace.clock_at_deposit = Clock.now('blood_outdoor') - 1
    local before = Store.quality(trace)
    Store.setClock(trace.id, 'blood_sheltered')
    assert(trace.clock == 'blood_sheltered' and math.abs(Store.quality(trace) - before) < 0.1, 'mise à l\'abri sans saut de qualité')

    Store.scale(trace.id, 0.1)
    local report = analyse(Samples.collect(trace, OFFICER, { score = 1, origin = 'Tache au sol' }), 0, 'blood')
    assert(report.result.reason == 'unreadable' and not report.code, 'sang trop vieux : pas de code')
    cleanScene()
end

function tests.tube_de_sang()
    cleanScene()
    local number = 'TB-TEST-1'
    MySQL.insert.await('INSERT INTO forensic_tubes (tube_number, citizen_id, person, medic, medic_name) VALUES (?, ?, ?, ?, ?)',
        { number, 'test:p1', json.encode({ name = 'Patient Test', birthdate = '01/01/1990', height = '180', phone = '555' }), MEDIC.citizenId, MEDIC.name })
    local card = assert(Samd.register(MEDIC, number), 'tube enregistré')
    assert(card.name == 'Patient Test' and card.citizenId == nil, 'fiche sans identifiant')
    assert(Registry.get('dna', 'test:p1') and not Registry.get('print', 'test:p1'), 'base médicale seulement')
    assert(Registry.get('dna', 'test:p1').profile == Profiles.get('test:p1').dna, 'profil ADN, pas empreinte')
    assert(not Samd.register(MEDIC, number), 'un tube ne sert qu\'une fois')
    cleanScene()
end

-- Critère du lot 4 : un lot donne le bon numéro de série, et un tireur récent est positif au test.
function tests.douilles()
    cleanScene()
    local gun = { slot = 1, name = 'WEAPON_PISTOL', label = 'Pistol', serial = '123456POL654321', ammo = 12, ammoName = 'ammo-9' }
    local other = { slot = 1, name = 'WEAPON_PISTOL', label = 'Pistol', serial = '999999ABC111111', ammo = 12, ammoName = 'ammo-9' }
    local filed = { slot = 1, name = 'WEAPON_MICROSMG', label = 'Micro SMG', ammo = 30, ammoName = 'ammo-45' }

    local lot = assert(Casings.eject(gun, 3, SCENE, BUCKET), 'douilles au sol')
    for _ = 1, 11 do assert(Casings.eject(gun, 1, SCENE + vec3(2.0, 0.0, 0.0), BUCKET).id == lot.id, 'même lot à 2 m') end
    assert(lot.payload.count == 14, 'compteur à 14')
    assert(Casings.eject(gun, 1, SCENE + vec3(4.0, 0.0, 0.0), BUCKET).id ~= lot.id, 'autre lot à 4 m')
    assert(Casings.eject(other, 2, SCENE, BUCKET).id ~= lot.id, 'une autre arme fait un autre lot')
    local noNumber = assert(Casings.eject(filed, 5, SCENE, BUCKET), 'arme limée')

    -- Revolver, taser, lance-roquettes : rien. Stand de tir : rien.
    assert(not Casings.eject({ name = 'WEAPON_REVOLVER', ammoName = 'ammo-44' }, 1, SCENE, BUCKET), 'revolver')
    assert(not Casings.eject({ name = 'WEAPON_RPG', ammoName = 'ammo-rocket' }, 1, SCENE, BUCKET), 'lance-roquettes')
    assert(not Casings.eject(gun, 1, vec3(13.0, -1097.0, 29.8), BUCKET), 'stand de tir')

    -- Le joueur reçoit une position, sans arme, ni numéro, ni quantité.
    local seen = Casings.visible(SCENE, BUCKET)
    assert(#seen == 4, 'quatre lots visibles, trouvé ' .. #seen)
    for _, entry in ipairs(seen) do
        for key in pairs(entry) do assert(key == 'id' or key == 'coords', 'donnée en trop : ' .. key) end
    end
    assert(#Uv.visible(SCENE, BUCKET, {}) == 0, 'les douilles ne passent pas par la lampe UV')

    -- Un compteur modifié survit à la sauvegarde.
    while not Saver.save() do Wait(50) end
    local saved = json.decode(MySQL.scalar.await('SELECT payload FROM forensic_traces WHERE id = ?', { lot.id }))
    assert(saved.count == 14 and saved.serial == gun.serial, 'lot enregistré')
    assert(MySQL.scalar.await('SELECT citizen_id FROM forensic_traces WHERE id = ?', { lot.id }) == nil, 'tireur jamais noté')

    -- Un criminel en retire deux, la police ramasse le reste.
    for _ = 1, 2 do
        local ok, more = Casings.takeOne(lot.id)
        assert(ok and more, 'il en reste')
    end
    local seal = assert(Samples.collect(lot, OFFICER, { score = 1, origin = '12 douilles' }))
    assert(not Casings.takeOne(lot.id), 'lot déjà ramassé')
    local report = analyse(seal, 0, 'casing')
    assert(report.kind == 'casing' and report.result.serial == gun.serial, 'bon numéro de série')
    assert(report.result.weapon == 'Pistol' and report.result.count == 12, 'modèle et quantité')
    assert(#report.result.suspects == 0 and not report.code, 'ni nom, ni code')

    report = analyse(Samples.collect(noNumber, OFFICER, { score = 1, origin = '5 douilles' }), 0, 'casing')
    assert(report.result.serial == nil and report.result.weapon == 'Micro SMG', 'numéro limé')

    local single = Casings.eject(filed, 1, SCENE + vec3(20.0, 0.0, 0.0), BUCKET)
    local ok, more = Casings.takeOne(single.id)
    assert(ok and not more and not Store.get(single.id), 'dernière douille retirée')

    assert(Analyses.plainSerial('12o-Ib') == '1201B', 'O et 0, I et 1 confondus')
    assert(Analyses.plainSerial(nil) == nil and Analyses.plainSerial(false) == nil, 'réponse absente')
    cleanScene()
end

function tests.tirs_declares()
    local shooter, now = {}, 100000
    assert(Shots.accept(shooter, 'a', 12, 5, now) == 5, 'rafale normale')
    assert(Shots.accept(shooter, 'a', 12, 40, now + 5000) == 7, 'pas plus que le chargeur')
    assert(Shots.accept(shooter, 'a', 0, 1, now + 6000) == 0, 'chargeur vide')
    assert(Shots.accept(shooter, 'a', 12, 12, now + 9000) == 12, 'après un rechargement')
    assert(Shots.accept(shooter, 'b', 30, 40, now + 9010) == 2, 'cadence impossible')
    for _, bad in ipairs({ -1, 0, 0 / 0, '5', {}, false }) do
        assert(Shots.accept(shooter, 'c', 30, bad, now + 20000) == 0, 'valeur refusée')
    end
    assert(GetSelectedPedWeapon and GetVehicleType, 'fonctions du serveur présentes')
    assert(Inventory.currentGun(-101) == nil, 'aucune arme sans joueur')
end

function tests.residus()
    assert(not Residue.isPositive('test:p1'), 'jamais tiré')
    Residue.mark('test:p1')
    assert(Residue.isPositive('test:p1') and not Residue.isPositive('test:p2'), 'seul le tireur est positif')
    Residue.mark('test:p1', os.time() - 29 * 60)
    assert(Residue.isPositive('test:p1'), 'encore positif à 29 min')
    Residue.mark('test:p1', os.time() - 30 * 60)
    assert(not Residue.isPositive('test:p1'), 'négatif à 30 min')
    Residue.mark('test:p1')
    Residue.wash('test:p1')
    assert(not Residue.isPositive('test:p1'), 'mains lavées')
end

-- Critère du lot 5 : une scène nettoyée à moitié laisse des traces exploitables.
function tests.scene_a_moitie_nettoyee()
    cleanScene()
    local function blood(offset, id)
        return Store.add({ kind = 'blood', citizenId = id, support = 'ground', coords = SCENE + offset, bucket = BUCKET, quality = 80, clock = 'blood_sheltered', payload = { test = true } })
    end
    local function floor(coords) return { support = 'ground', coords = coords, bucket = BUCKET, clock = 'print_object' } end

    local first, second, missed = blood(vec3(0.0, 0.0, 0.0), 'test:p1'), blood(vec3(0.6, 0.0, 0.0), 'test:p2'), blood(vec3(6.0, 0.0, 0.0), 'test:p1')

    -- Javel sur la première tache : elle seule disparaît, un résidu reste.
    Cleaning.apply('bleach', floor(SCENE), first)
    assert(not Store.get(first.id) and Store.get(second.id) and Store.get(missed.id), 'une seule tache effacée')
    local chemical = Store.near(SCENE, 1.0, BUCKET, 'chemical')
    assert(#chemical == 1 and not chemical[1].citizen_id, 'résidu sans porteur')
    Cleaning.apply('bleach', floor(SCENE), second)
    assert(#Store.near(SCENE, 1.0, BUCKET, 'chemical') == 1, 'un seul résidu au même endroit')

    -- Aux UV : la tache oubliée et le résidu, sans aucun nom.
    local seen = Uv.visible(SCENE, BUCKET, {})
    assert(#seen == 2, 'deux marques aux UV, trouvé ' .. #seen)
    for _, entry in ipairs(seen) do
        for key in pairs(entry) do assert(key == 'id' or key == 'glow' or key == 'coords' or key == 'chemical', 'donnée en trop : ' .. key) end
    end

    -- La police prélève la tache oubliée : le labo en tire un rapport lisible.
    local report = analyse(assert(Samples.collect(missed, OFFICER, { score = 1, origin = 'test' })), 0, 'blood')
    assert(report.result.read >= 7 and report.code, 'trace oubliée exploitable')

    chemical = Store.near(SCENE, 1.0, BUCKET, 'chemical')[1]
    while not Saver.save() do Wait(50) end
    assert(MySQL.scalar.await('SELECT kind FROM forensic_traces WHERE id = ?', { chemical.id }) == 'chemical', 'résidu enregistré')
    chemical.clock_at_deposit = Clock.now('chemical') - 1
    Store.sweep()
    assert(not Store.get(chemical.id), 'résidu parti après 60 min')
    cleanScene()
end

function tests.produits()
    cleanScene()
    local wall = { support = 'ground', coords = SCENE, bucket = BUCKET, clock = 'print_object' }
    local function print(id, quality)
        return Store.add({ kind = 'print', citizenId = id, support = 'ground', coords = SCENE, bucket = BUCKET, quality = quality, clock = 'print_object', payload = { test = true } })
    end
    local a, b = print('test:p1', 80), print('test:p2', 20)

    Cleaning.apply('cloth', wall)
    assert(math.abs(Store.quality(a) - 40) < 0.1 and math.abs(Store.quality(b) - 10) < 0.1, 'chiffon : moitié')
    Cleaning.apply('cloth', wall)
    assert(math.abs(Store.quality(a) - 40) < 0.1, 'chiffon : une seule fois par trace')

    Cleaning.apply('enzyme', wall, nil, 0.5)
    assert(Store.quality(a) <= 30 and Store.quality(a) >= 9.9, 'geste raté : 10 à 30')
    assert(Store.quality(b) <= 10.1, 'un geste raté n\'améliore jamais une trace')
    assert(#Store.near(SCENE, 2.0, BUCKET, 'chemical') == 0, 'aucun résidu')
    Cleaning.apply('enzyme', wall, nil, 0.9)
    assert(#Prints.on(wall, 1.5) == 0, 'geste réussi : plus rien')
    assert(Cleaning.apply('enzyme', wall, nil, 0.9) == 0, 'surface vide')

    -- Une tache en cours de prélèvement par la police n'est pas atteinte par le passage voisin.
    local stain = Store.add({ kind = 'blood', citizenId = 'test:p1', support = 'ground', coords = SCENE, bucket = BUCKET, quality = 80, clock = 'blood_sheltered', payload = { test = true } })
    Sessions.start(-101, 'collect_blood', 'trace:' .. stain.id, { minMs = 0 })
    Cleaning.apply('bleach', wall)
    assert(Store.get(stain.id), 'tache verrouillée')
    Sessions.cancel(-101)
    Cleaning.apply('bleach', wall)
    assert(not Store.get(stain.id), 'tache libre')

    -- Véhicule : seulement la zone nettoyée
    local function cabin(zone) return Store.add({ kind = 'print', citizenId = 'test:p1', support = 'vehicle', ref = 'TEST LOT5', zone = zone, quality = 80, clock = 'print_object', payload = { test = true } }) end
    local wheel, boot = cabin('wheel'), cabin('boot')
    Cleaning.apply('bleach', { support = 'vehicle', ref = 'TEST LOT5', zone = 'wheel', clock = 'print_object' })
    assert(not Store.get(wheel.id) and Store.get(boot.id), 'coffre intact')
    for _, trace in ipairs(Store.on('vehicle', 'TEST LOT5')) do Store.remove(trace.id) end

    assert(Surface.keepsPrints('WEAPON_PISTOL') and Surface.keepsPrints('bleach') and not Surface.keepsPrints('water'), 'objets relevables')
    cleanScene()
end

function tests.contrats()
    local real = { sourceOf = Framework.sourceOf, charge = Framework.charge, pay = Framework.pay, notify = Framework.notify }
    local online, wallet = { ['test:c'] = 1, ['test:n1'] = 2, ['test:n2'] = 3, ['test:n3'] = 4 }, { ['test:c'] = 5000 }
    Framework.sourceOf = function(id) return online[id] end
    Framework.notify = function() end
    Framework.charge = function(id, _, amount)
        if not online[id] then return false, 'away' end
        if (wallet[id] or 0) < amount then return false, 'broke' end
        wallet[id] = wallet[id] - amount
        return true
    end
    Framework.pay = function(id, _, amount)
        if not online[id] then return false end
        wallet[id] = (wallet[id] or 0) + amount
        return true
    end

    local ok, message = pcall(function()
        local client = { citizenId = 'test:c', name = 'Client' }
        local one, two = { citizenId = 'test:n1', name = 'Un' }, { citizenId = 'test:n2', name = 'Deux' }
        local function order(price) return Contracts.create(client, { coords = SCENE, street = 'Grove <b>Street', details = 'Sang', price = price }) end

        for _, bad in ipairs({ 0, -5, 1.5, 0 / 0, 1e12, 'x' }) do assert(select(2, order(bad)) == 'bad_price', 'prix refusé') end
        local contract = assert(order(2000))
        local id = contract.id
        assert(select(2, order(2000)) == 'contract_exists', 'une demande à la fois')
        assert(contract.street == 'Grove bStreet', 'texte nettoyé')

        -- Les nettoyeurs ne voient ni le nom du client, ni le point exact.
        local view = Contracts.view(one, 'cleaner')[1]
        assert(view.id == id and not view.coords and not json.encode(view):find('test:'), 'client anonyme')
        assert(#Contracts.view(client, 'cleaner') == 0, 'pas son propre nettoyeur')

        assert(select(2, Contracts.accept(client, 'client', id, 2000)) == 'price_changed', 'on n\'accepte pas son propre prix')
        assert(Contracts.propose(one, 'cleaner', id, 9000))
        assert(select(2, Contracts.accept(client, 'client', id, 2000)) == 'price_changed', 'ancien prix')
        assert(select(2, Contracts.accept(client, 'client', id, 9000)) == 'no_money', 'pas assez d\'argent')
        assert(Contracts.propose(client, 'client', id, 3001))
        online['test:c'] = nil
        assert(select(2, Contracts.accept(one, 'cleaner', id, 3001)) == 'client_away', 'client absent')
        online['test:c'] = 1
        assert(Contracts.accept(one, 'cleaner', id, 3001))
        assert(wallet['test:c'] == 1999, 'argent bloqué')
        assert(not Contracts.accept(two, 'cleaner', id, 3001), 'accepté une seule fois')
        assert(not Contracts.cancel(client, id), 'plus d\'annulation après accord')

        -- Seul, on ne peut ni nettoyer ni terminer.
        if require 'config.server'.contracts.minTeam > 1 then
            assert(not Contracts.covers('test:n1', SCENE), 'équipe incomplète')
            assert(select(2, Contracts.finish(one, id, SCENE)) == 'team_small', 'deux personnes au moins')
        else
            assert(Contracts.covers('test:n1', SCENE), 'une personne suffit')
        end
        assert(Contracts.join(two, id, 'vehicle'))
        assert(Contracts.covers('test:n1', SCENE) and not Contracts.covers('test:n1', SCENE + vec3(150.0, 0.0, 0.0)), 'chantier de 100 m')
        assert(not Contracts.covers('test:n3', SCENE), 'hors de l\'équipe')
        assert(not Contracts.join(client, id, 'floor'), 'le client ne rejoint pas')
        assert(select(2, Contracts.finish(one, id, SCENE + vec3(150.0, 0.0, 0.0))) == 'too_far', 'fin sur place')

        -- Redémarrage au milieu du chantier
        Contracts.load()
        assert(Contracts.covers('test:n2', SCENE), 'contrat relu après un redémarrage')

        -- Un membre absent est payé à son retour, une seule fois.
        online['test:n2'] = nil
        assert(Contracts.finish(one, id, SCENE))
        assert(wallet['test:n1'] == 1501 and not wallet['test:n2'], 'part et reste de la division')
        assert(not Contracts.finish(one, id, SCENE), 'payé une seule fois')
        Contracts.load()
        online['test:n2'] = 3
        Contracts.payBack('test:n2')
        Contracts.payBack('test:n2')
        Wait(300)
        assert(wallet['test:n2'] == 1500, 'payé au retour')

        -- Abandon et expiration : remboursement complet
        contract = assert(order(1000))
        assert(Contracts.accept(one, 'cleaner', contract.id, 1000))
        assert(wallet['test:c'] == 999 and Contracts.leave(one, contract.id) and wallet['test:c'] == 1999, 'remboursé si l\'équipe part')
        contract = assert(order(1000))
        assert(Contracts.accept(one, 'cleaner', contract.id, 1000))
        contract.acceptedAt = os.time() - 86400
        Contracts.sweep()
        assert(wallet['test:c'] == 1999, 'remboursé à l\'expiration')
        assert(#Contracts.view(client, 'client') == 0, 'plus rien en cours')
    end)

    for name, handler in pairs(real) do Framework[name] = handler end
    MySQL.update.await("DELETE FROM forensic_contracts WHERE client = 'test:c'")
    assert(ok, message)
end

function tests.fournisseur()
    local monday = 1798416000   -- lundi 28/12/2026, 00:00 UTC
    assert(Supplier.week(monday) == Supplier.week(monday - 1) + 1, 'nouvelle semaine le lundi')
    assert(Supplier.week(monday + 604799) == Supplier.week(monday), 'même semaine le dimanche')

    -- Semaine lointaine : le stock réel n'est pas touché.
    local at, first = monday + 604800 * 500
    local limit = Supplier.left('enzyme', Supplier.week(at))
    for i = 1, limit do
        local lot = assert(Supplier.reserve('enzyme', 'test:n1', at))
        first = first or lot
        assert(lot:match('^L%-[A-Z2-9]+$') and #lot == 8, 'forme du lot')
        if i == limit then assert(select(2, Supplier.reserve('enzyme', 'test:n1', at)) == 'out_of_stock', 'stock épuisé') end
    end
    local found = assert(Supplier.trace(first:lower():gsub('-', ' ')))
    assert(found.product == 'enzyme' and found.lot == first and not json.encode(found):find('test:'), 'acheteur jamais donné')
    assert(not Supplier.trace("L-' OR") and not Supplier.trace(12) and not Supplier.trace('L-000000'), 'lot inconnu')
    Supplier.release(first, 'enzyme', Supplier.week(at))
    assert(Supplier.left('enzyme', Supplier.week(at)) == 1 and not Supplier.trace(first), 'réservation annulée')
    assert(Supplier.left('uv_light') == nil, 'sans limite')
    MySQL.update.await("DELETE FROM forensic_supplies WHERE buyer = 'test:n1'")
    assert(MySQL.scalar.await("SELECT COUNT(*) FROM job_grades WHERE job_name = 'cleaner'") >= 1, 'métier créé')
end

-- Lot 6 : une vraie enquête, du dépôt au compte rendu, remplit les mesures de sa scène.
function tests.scenes_mesurees()
    cleanScene()
    Scenes.forget(BUCKET)
    record('test:p1', 'Blesse Mesure', 'dna')

    local first = assert(Blood.dropOnGround('test:p1', SCENE, BUCKET))
    local second = assert(Blood.dropOnGround('test:p2', SCENE + vec3(30.0, 0.0, 0.0), BUCKET))
    local away = assert(Blood.dropOnGround('test:p2', SCENE + vec3(150.0, 0.0, 0.0), BUCKET))
    assert(first.scene and first.scene == second.scene and away.scene ~= first.scene, 'une scène par lieu')
    assert(Scenes.near(SCENE + vec3(5.0, 0.0, 0.0), BUCKET) == first.scene and not Scenes.near(SCENE, BUCKET + 1), 'scène retrouvée')

    local scene = Scenes.get(first.scene)
    assert(not scene.visited_at and not scene.cleaned_at, 'scène neuve')

    -- Le chiffon ne compte pas : seuls les produits sont réglables par le stock.
    local function floor(coords) return { support = 'ground', coords = coords, bucket = BUCKET, clock = 'print_object' } end
    Cleaning.apply('cloth', floor(SCENE))
    assert(not scene.cleaned_at, 'chiffon ignoré')
    Cleaning.apply('bleach', floor(SCENE + vec3(30.0, 0.0, 0.0)))
    assert(scene.cleaned_at, 'passage de javel vu')

    Store.setQuality(first.id, 90)
    local seal, id = Samples.collect(first, OFFICER, { score = 1, origin = 'test' })
    assert(id == scene.id and scene.visited_at, 'visite de la police')
    Scenes.work(id, 12.7)
    local report = analyse(seal, 0, 'blood')
    assert(scene.analyses == 1 and not scene.suspects, 'le sang seul ne donne pas de nom')
    local found = assert(Samd.search({ citizenId = 'test:medic', name = 'Dr Test' }, report.code))
    assert(scene.suspects == #found.people and scene.suspects >= 1, 'liste du SAMD comptée')
    Scenes.named(id, 1)
    Scenes.named(id, 7)
    Scenes.named(id, 0)
    assert(scene.suspects == 1 and scene.work == 12, 'liste la plus courte gardée')

    -- Tout survit à un redémarrage.
    while Scenes.hasChanges() do
        Saver.save()
        Wait(50)
    end
    local visited = scene.visited_at
    Scenes.load()
    scene = Scenes.get(id)
    assert(scene.visited_at == visited and scene.suspects == 1 and scene.work == 12 and scene.analyses == 1 and scene.cleaned_at, 'relue en base')
    assert(MySQL.scalar.await('SELECT scene FROM forensic_traces WHERE id = ?', { away.id }) == away.scene, 'trace reliée en base')
    assert(MySQL.scalar.await('SELECT scene FROM forensic_samples WHERE seal_number = ?', { seal }) == id, 'scellé relié en base')

    -- Le staff voit la liste d'origine et le nom retiré, le compte rendu en jeu ne le dit pas.
    local number = assert(Samd.print({ citizenId = 'test:medic', name = 'Dr Test' }, found.request, { 1 }))
    assert(#Samd.report(number).people == #found.people - 1, 'retiré du papier')
    local row
    for _, entry in ipairs(Dashboard.reports().rows) do if entry.number == number then row = entry end end
    assert(row and row.listed == #found.people and row.removed == 1, 'ligne du staff')
    local full = Dashboard.report(row.id)
    assert(#full.people == #found.people and full.people[1].removed and full.people[1].name == 'Blesse Mesure', 'nom retiré visible')
    assert(not json.encode(full):find('test:') and not json.encode(Dashboard.state(14)):find('test:'), 'aucun identifiant')
    Scenes.forget(BUCKET)
    cleanScene()
end

function tests.indicateurs()
    local now, hour = 1800000000, 3600
    local from = now - 14 * 24 * hour
    local function scene(visited, cleaned, suspects, analyses, work)
        return { visited_at = visited and now - visited * hour, cleaned_at = cleaned and now - cleaned * hour, suspects = suspects, analyses = analyses or 0, work = work or 0 }
    end
    local list = {
        scene(48, nil, 2, 1, 600), scene(48, 50, 3, 2, 1200), scene(72, nil, 4, 1, 300), scene(72, 71, nil, 0, 50),
        scene(2, nil, 1, 1, 60),                -- trop récente
        scene(nil, 30), scene(nil, nil),        -- nettoyée sans visite, puis jamais vue
        scene(15 * 24, nil, 1, 1, 60)           -- avant la période
    }
    local out = Indicators.fromScenes(list, from, now + 1, now)
    assert(out.names.count == 2 and out.names.total == 4 and out.names.value == 50 and out.names.waiting == 1, 'pistes')
    assert(out.cleaned.count == 2 and out.cleaned.total == 6, 'nettoyées avant la police')
    assert(out.work.value == 10 and out.work.total == 3, 'temps du milieu')
    local empty = Indicators.fromScenes({}, from, now, now)
    assert(not empty.names.value and not empty.work.value, 'aucune donnée')

    local status = Indicators.status
    assert(status('names', 30, 10) == 'ok' and status('names', 50, 10) == 'ok' and status('names', 29.9, 10) == 'low' and status('names', 50.1, 10) == 'high', 'bornes')
    assert(status('names', 40, 9) == 'few' and status('names', nil, 50) == 'few', 'peu de données')
    assert(status('work', 14.9, 10) == 'ok' and status('work', 15, 10) == 'high' and status('work', 0, 10) == 'ok', 'moins de 15 min')

    local data = Indicators.read(14)
    assert(#data.list == 5 and data.measured >= 0 and data.measured <= 14, 'cinq indicateurs')
    assert(Dashboard.state('x').days == 14 and Dashboard.state(30).days == 30 and Dashboard.state(9999).days == 14, 'périodes prévues seulement')
end

-- Part des analyses sans piste, mesurée par différence pour ne pas dépendre des vraies.
function tests.traces_inexploitables()
    cleanScene()
    local function read()
        for _, item in ipairs(Indicators.read(14).list) do if item.key == 'unusable' then return item.count, item.total end end
    end
    local bad, total = read()
    for i, quality in ipairs({ 10, 80 }) do
        local trace = Store.add({ kind = 'print', citizenId = 'test:p' .. i, support = 'item', ref = 'selftest-gun', quality = quality, clock = 'print_object', payload = { test = true } })
        analyse(assert(Samples.collect(trace, OFFICER, { score = 1, origin = 'test' })), 0)
    end
    local badNow, totalNow = read()
    assert(totalNow == total + 2 and badNow == bad + 1, ('une sur deux : %d/%d puis %d/%d'):format(bad, total, badNow, totalNow))
    cleanScene()
end

function tests.journal_staff()
    local Audit = require 'server.core.audit'
    local mark = ('L-T%05d'):format(math.random(0, 99999))
    MySQL.update.await("INSERT INTO users (identifier, ssn, firstname, lastname) VALUES ('test:journal', 'TEST-J', 'Zebulon', 'Controle')")
    local ok, message = pcall(function()
        Audit.log('lot_traced', 'test:journal', mark)
        Audit.log('registry_add', 'test:agent', 'test:journal', { name = 'Zebulon Controle', photo = false })
        while Audit.hasChanges() do
            Saver.save()
            Wait(50)
        end

        local rows = Dashboard.journal('cleaner', mark).rows
        assert(#rows == 1 and rows[1].actor == 'Zebulon Controle' and rows[1].target == mark, 'recherche par lot')
        assert(#Dashboard.journal('samd', mark).rows == 0, 'filtre')
        rows = Dashboard.journal('all', 'zebulon cont').rows
        assert(#rows == 2 and rows[1].target == 'Zebulon Controle' and rows[1].actor == locale('unknown_person'), 'recherche par nom')
        assert(not json.encode(rows):find('test:'), 'aucun identifiant')
        assert(#Dashboard.journal('all', 'test:journal').rows == 0, 'pas de recherche par identifiant')
        assert(#Dashboard.journal('all', "x' OR '1'='1").rows == 0 and #Dashboard.journal('all', '%').rows > 0, 'texte sans effet sur la requête')
        assert(#Dashboard.journal(nil, 5, nil).rows > 0, 'valeurs inattendues')
    end)
    MySQL.update.await("DELETE FROM users WHERE identifier = 'test:journal'")
    MySQL.update.await("DELETE FROM forensic_audit WHERE actor LIKE 'test:%'")
    assert(ok, message)
end

-- Recette : 3 000 traces au sol. Sans attente, pour que rien ne parte en base.
function tests.charge_3000_traces()
    local _, ground = Store.count()
    local ids, place = {}, vec3(-9000.0, 9000.0, 10.0)
    -- Jamais au-delà de la limite : les vraies traces ne doivent pas partir.
    for i = 1, require 'config.server'.traces.maxGround - ground do
        ids[i] = Store.add({
            kind = 'blood', citizenId = 'test:p1', support = 'ground', bucket = 987656, quality = 80, clock = 'blood_sheltered',
            coords = place + vec3((i % 60) * 8.0, (i // 60) * 8.0, 0.0), payload = { test = true }
        }).id
    end

    local function time(count, handler)
        local start = os.clock()
        for i = 1, count do handler(i) end
        return (os.clock() - start) * 1000 / count
    end
    local lamp = time(500, function(i) Uv.visible(place + vec3(i % 400, i % 300, 0.0), 987656, {}) end)
    local sweep = time(5, Store.sweep)
    for _, id in ipairs(ids) do Store.remove(id) end

    print(('       %d traces : lampe UV %.3f ms, passage du balai %.1f ms'):format(#ids + ground, lamp, sweep))
    assert(lamp < 1.0, ('lampe trop lente : %.3f ms'):format(lamp))
    assert(sweep < 50.0, ('balai trop lent : %.1f ms'):format(sweep))
end

function tests.lieux_braques()
    if GetResourceState('lation_247robbery') == 'missing' then return end
    local places = Robbery.places()
    assert(places.registers and #places.registers > 0, 'caisses trouvées')
    assert(places.safes and #places.safes > 0, 'coffres trouvés')
end

-- Le serveur ne charge jamais ces fichiers : une faute n'apparaîtrait que chez les joueurs.
function tests.fichiers_client()
    for _, name in ipairs({ 'main', 'job', 'nui', 'scene', 'collect', 'stations', 'photo', 'gloves', 'people', 'uv', 'swab', 'draw', 'decal', 'prompt', 'shots', 'wash', 'casings', 'gsr', 'surface', 'clean', 'contracts', 'staff' }) do
        local path = ('client/%s.lua'):format(name)
        assert(load(assert(LoadResourceFile(cache.resource, path), path), '@' .. path))
    end

    local keys = {}
    for _, name in ipairs({ 'fr', 'en' }) do
        for key in pairs(json.decode(LoadResourceFile(cache.resource, ('locales/%s.json'):format(name)))) do
            keys[key] = (keys[key] or 0) + 1
        end
    end
    for key, count in pairs(keys) do assert(count == 2, 'texte absent d\'une langue : ' .. key) end
end

function tests.liste_des_postes()
    local far = vec3(9000.0, 9000.0, 0.0)
    local first = Stations.add('lab', far, 0.0)
    local second = Stations.add('samd', far + vec3(2.0, 0.0, 0.0), 0.0)
    local list = Stations.list(far + vec3(2.5, 0.0, 0.0))
    local closest = list[1] and list[1].id
    Stations.removeNearest(far + vec3(2.5, 0.0, 0.0))
    Stations.removeNearest(far)
    assert(closest == second and list[2].id == first, 'du plus proche au plus lointain')
    assert(not Stations.get(first, 'lab') and not Stations.get(second, 'samd'), 'postes retirés')
end

function tests.zones_vehicule()
    assert(Vehicles.isCabin('wheel') and Vehicles.isCabin('seat_dside_r'), 'habitacle abrité')
    assert(Vehicles.isZone('boot') and not Vehicles.isCabin('boot'), 'coffre dehors')
    assert(not Vehicles.isZone('moteur'), 'zone inventée refusée')
end

function tests.objets_inventaire()
    for _, name in ipairs({ 'latex_gloves', 'evidence_seal', 'forensic_report', 'phone', 'WEAPON_PISTOL', 'uv_light', 'blood_tube', 'medical_report', 'bleach', 'enzyme' }) do
        assert(Inventory.isUnique(name), name .. ' doit être non empilable')
    end
    for _, name in ipairs({ 'print_kit', 'print_film', 'print_scanner', 'blood_swab', 'blood_kit', 'gsr_kit', 'cleaning_cloth' }) do
        assert(exports.ox_inventory:Items(name), name .. ' absent d\'ox_inventory')
    end

    local stash = exports.ox_inventory:CreateTemporaryStash({ label = 'test', slots = 2, maxWeight = 5000, items = { { 'WEAPON_PISTOL', 1 } } })
    local id = Inventory.objectId(stash, 1)
    assert(id and #id == 16, 'identifiant d\'arme créé')
    assert(Inventory.objectId(stash, 1) == id, 'identifiant stable')
    exports.ox_inventory:RemoveInventory(stash)
end

RegisterCommand('forensics_selftest', function(source)
    if source ~= 0 then return end

    CreateThread(function()
        local passed, failed = 0, 0
        for name, test in pairs(tests) do
            local ok, message = pcall(test)
            if ok then
                passed = passed + 1
                print(('OK     %s'):format(name))
            else
                failed = failed + 1
                print(('ECHEC  %s : %s'):format(name, message))
            end
        end
        for bucket = 987654, 987656 do Scenes.forget(bucket) end
        -- Le journal du staff ne garde aucune ligne des contrôles.
        while Saver.hasChanges() do
            Saver.save()
            Wait(50)
        end
        MySQL.update.await("DELETE FROM forensic_audit WHERE actor LIKE 'test:%'")
        print(('Controles termines : %d reussis, %d echecs'):format(passed, failed))
    end)
end, true)
