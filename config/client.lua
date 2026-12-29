-- Réglages envoyés aux joueurs. Rien de confidentiel ici.
return {
    policeJobs = { 'police' },
    medicJobs = { 'ambulance' },
    cleanerJobs = { 'cleaner' },
    contractCommand = 'nettoyeurs',   -- ouvre les contrats, pour les clients comme pour l'équipe
    stationRadius = 0.9,

    -- Postes : cercle au sol, vu seulement par le métier concerné
    stations = {
        range = 12.0,               -- mètres
        reach = 1.3,                -- distance de la touche [E]
        size = 0.9,
        colors = { lab = { 56, 189, 248 }, registry = { 129, 140, 248 }, samd = { 248, 113, 113 }, supplier = { 163, 230, 53 } }
    },

    -- Animations : la première qui existe est jouée
    anims = {
        dust = { dict = 'amb@world_human_maid_clean@', clip = 'base' },
        kneel = { dict = 'amb@medic@standing@tendtodead@idle_a', clip = 'idle_a' },
        wipe_floor = { dict = 'amb@world_human_bum_wash@male@low@idle_a', clip = 'idle_a' },
        type = { dict = 'anim@heists@prison_heiststation@cop_reactions', clip = 'cop_b_idle' },
        scan = { dict = 'cellphone@', clip = 'cellphone_text_read_base' },
        draw = { dict = 'mini@repair', clip = 'fixing_a_ped' },
        patient = { dict = 'mp_common', clip = 'givetake1_a', holdAt = 700 }   -- bras tendu, figé après 0,7 s
    },

    cloth = `prop_rag_01`,          -- chiffon tenu pendant le nettoyage

    -- Modèle posé devant soi pour les objets qui ne sont pas des armes
    objectProps = { phone = `prop_npc_phone_02`, bleach = `prop_ld_jerrycan_01`, enzyme = `prop_cs_spray_can` },

    brush = `prop_paint_brush01`,   -- modèle du jeu tenu par la caméra rapprochée
    camera = { fov = 38.0, distance = 0.55, blend = 700 },

    -- Lampe UV
    uv = {
        torches = { `prop_cs_police_torch`, `w_me_flashlight` },   -- le premier modèle présent est utilisé
        anim = { dict = 'amb@world_human_security_shine_torch@male@base', clip = 'base' },
        range = 8.0,                -- mètres
        cone = 0.94,                -- ouverture du faisceau, 1 = nulle
        light = { 90, 40, 255 },
        stain = { 150, 215, 255 },
        chemical = { 210, 255, 120 },
        seats = { wheel = 'seat_dside_f' }   -- os du véhicule, quand il ne porte pas le nom de la zone
    },

    -- Douilles au sol
    casings = {
        range = 12.0,               -- mètres
        size = 0.07,
        color = { 235, 205, 130 },
        anim = { dict = 'pickup_object', clip = 'pickup_low' }
    },

    -- Se laver les mains efface les résidus de tir
    wash = {
        seconds = 8,                -- même durée que washSeconds dans config/server.lua
        watchMinutes = 30,
        anim = { dict = 'missheist_agency3aig_23', clip = 'urinal_sink_loop' },
        sinks = { `prop_sink_02`, `prop_sink_04`, `prop_sink_05`, `prop_sink_06`, `prop_ff_sink_01`, `prop_ff_sink_02`, `prop_bar_sink_01`, `v_res_mbsink` }
    },

    -- Gants visibles : bras nus = bras avec gants en latex, tenues d'origine du jeu
    gloves = {
        texture = 1,
        male = { [0] = 85, [1] = 86, [2] = 87, [4] = 88, [5] = 89, [6] = 90, [8] = 91, [11] = 92, [12] = 93, [14] = 94, [15] = 95 },
        female = { [0] = 98, [1] = 99, [2] = 100, [3] = 101, [4] = 102, [5] = 103, [6] = 104, [7] = 105, [9] = 106, [11] = 107, [12] = 108, [14] = 109, [15] = 110 }
    }
}
