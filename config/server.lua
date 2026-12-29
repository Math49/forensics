-- Réglages du serveur. Ce fichier n'est jamais envoyé aux joueurs.
return {
    -- Profils : 10 marqueurs de valeur A à D, prévus pour 500 personnes au fichier.
    -- Ne plus changer après l'ouverture : tous les profils et rapports deviendraient faux.
    markers = {
        length = 10,
        values = 'ABCD',
        maxRead = 8,      -- marqueurs lisibles au mieux
        minQuality = 20,  -- en dessous, la trace est inexploitable
        maxNames = 8      -- au-delà, le labo refuse la liste
    },

    -- Demi-vies en minutes. Sans valeur « rain », la pluie ne change rien.
    clocks = {
        blood_sheltered = { dry = 120 },
        blood_outdoor = { dry = 60, rain = 15 },
        print_bodywork = { dry = 90, rain = 20 },
        print_object = { dry = 1440 },  -- objets et habitacle
        casing = { dry = 720 },         -- sert de durée de vie, pas d'usure
        chemical = { dry = 60 }         -- résidu de javel, durée de vie
    },

    traces = {
        maxGround = 3000,     -- au-delà, les plus abîmées partent d'abord
        evictBatch = 50,
        removeBelow = 5,      -- qualité sous laquelle une trace est supprimée
        cellSize = 32.0,
        saveInterval = 2,     -- secondes, seulement s'il y a du nouveau. Perte maximale à l'arrêt.
        clockInterval = 10,   -- secondes, même sans nouveauté
        sweepInterval = 60    -- secondes
    },

    sessions = {
        minScore = 0.70,      -- un geste raté garde 70 % de la qualité
        ttl = 120             -- secondes avant expiration, par défaut
    },

    -- Contrôles par action.
    -- jobs : métier = grade minimum. cooldown : millisecondes.
    access = {
        collect_print = { jobs = { police = 0 }, duty = true, item = 'print_kit', distance = 6.0, cooldown = 1000 },
        scanner = { jobs = { police = 0 }, duty = true, item = 'print_scanner', distance = 3.0, cooldown = 2000 },
        registry = { jobs = { police = 0 }, duty = true, distance = 3.0 },
        registry_remove = { jobs = { police = 3 }, duty = true, distance = 3.0, cooldown = 1000 },
        lab = { jobs = { police = 0 }, duty = true, distance = 3.0 },
        collect_blood = { jobs = { police = 0 }, duty = true, item = 'blood_swab', distance = 5.0, cooldown = 1000 },
        blood_draw = { jobs = { ambulance = 0 }, duty = true, item = 'blood_kit', distance = 3.0, cooldown = 2000 },
        collect_casing = { jobs = { police = 0 }, duty = true, distance = 4.0 },
        pick_casing = { distance = 4.0 },
        residue = { jobs = { police = 0 }, duty = true, item = 'gsr_kit', distance = 2.5, cooldown = 2000 },
        clean_cloth = { item = 'cleaning_cloth', distance = 5.0 },
        clean_product = { jobs = { cleaner = 0 }, distance = 5.0 },
        contracts = { jobs = { cleaner = 0 } },
        contract_client = { item = 'phone' },
        supplier = { jobs = { cleaner = 0 }, distance = 3.0 },
        supplier_lot = { jobs = { police = 0 }, duty = true, distance = 3.0, cooldown = 1000 },
        samd = { jobs = { ambulance = 0 }, duty = true, distance = 3.0 },
        samd_search = { jobs = { ambulance = 0 }, duty = true, distance = 3.0, cooldown = 1500 }
    },

    -- Qualité au dépôt : minimum et maximum
    prints = {
        weapon = { 40, 90 },
        cabin = { 40, 90 },
        bodywork = { 30, 70 },
        robbery = { 40, 90 },
        object = { 30, 80 },
        maxPerSurface = 5,      -- derniers porteurs distincts gardés
        newTouchFactor = 0.75,  -- usure des précédentes à chaque nouveau porteur
        surfaceRadius = 1.5,    -- mètres, pour un relevé sur un mur ou un meuble
        minGesture = 5000,      -- durée minimale d'un relevé, en millisecondes
        -- Objets non empilables qui gardent les empreintes, en plus des armes
        objects = { phone = true, bleach = true, enzyme = true }
    },

    vehicles = {
        seatInterval = 2000     -- millisecondes entre deux lectures des sièges
    },

    blood = {
        quality = { 60, 100 },
        interval = 10,          -- secondes entre deux taches d'un même blessé
        maxNearby = 6,          -- taches au plus dans ce rayon, tous blessés confondus
        nearbyRadius = 15.0,
        woundedMinutes = 10,    -- durée pendant laquelle un blessé tache le siège où il s'assoit
        minGesture = 4000,
        -- Les armes à feu sont reconnues par leurs munitions. Voici les armes blanches qui font saigner.
        blades = {
            'WEAPON_KNIFE', 'WEAPON_DAGGER', 'WEAPON_BOTTLE', 'WEAPON_HATCHET', 'WEAPON_MACHETE',
            'WEAPON_SWITCHBLADE', 'WEAPON_BATTLEAXE', 'WEAPON_STONE_HATCHET'
        },
        -- Armes à munitions qui ne font pas saigner
        bloodless = { 'WEAPON_STUNGUN', 'WEAPON_FIREEXTINGUISHER', 'WEAPON_PETROLCAN', 'WEAPON_FLAREGUN', 'WEAPON_FIREWORK' },
        -- Hôpitaux et stands de tir : aucune trace
        excluded = {
            { coords = vec3(299.0, -1440.0, 29.8), radius = 60.0 },
            { coords = vec3(258.0, -1364.0, 28.0), radius = 60.0 },
            { coords = vec3(311.0, -588.0, 43.3), radius = 55.0 },
            { coords = vec3(13.4, -1097.9, 29.8), radius = 18.0 },
            { coords = vec3(821.5, -2163.8, 29.6), radius = 18.0 }
        }
    },

    casings = {
        lotRadius = 3.0,        -- mètres : les tirs d'une même arme y forment un seul lot
        maxPerLot = 500,
        pickSeconds = 2,        -- par douille, pour qui veut les faire disparaître
        minGesture = 2500,      -- durée minimale d'un ramassage par la police
        range = 15.0,
        interval = 1500,        -- millisecondes entre deux mises à jour des douilles visibles
        -- Contrôle des tirs déclarés
        maxBatch = 40,
        maxPending = 500,
        fastestShot = 40,       -- millisecondes entre deux tirs, arme la plus rapide
        -- Seules ces munitions ont une douille. Le calibre est gravé dessus.
        calibers = {
            ['ammo-9'] = '9 MM', ['ammo-22'] = '.22 LR', ['ammo-38'] = '.38 LC', ['ammo-44'] = '.44 MAG', ['ammo-45'] = '.45 ACP',
            ['ammo-50'] = '.50 AE', ['ammo-rifle'] = '5.56', ['ammo-rifle2'] = '7.62', ['ammo-sniper'] = '7.62',
            ['ammo-heavysniper'] = '.50 BMG', ['ammo-shotgun'] = '12 GA'
        },
        -- Revolvers : les douilles restent dans le barillet
        keepsCasing = { 'WEAPON_REVOLVER', 'WEAPON_REVOLVER_MK2', 'WEAPON_NAVYREVOLVER', 'WEAPON_DOUBLEACTION' },
        -- Stands de tir : aucune douille
        excluded = {
            { coords = vec3(13.4, -1097.9, 29.8), radius = 18.0 },
            { coords = vec3(821.5, -2163.8, 29.6), radius = 18.0 }
        }
    },

    residue = {
        minutes = 30,           -- durée des résidus sur les mains
        distance = 2.0,
        minGesture = 4000,
        washSeconds = 8,
        ammo = {
            ['ammo-9'] = true, ['ammo-22'] = true, ['ammo-38'] = true, ['ammo-44'] = true, ['ammo-45'] = true, ['ammo-50'] = true,
            ['ammo-rifle'] = true, ['ammo-rifle2'] = true, ['ammo-sniper'] = true, ['ammo-heavysniper'] = true,
            ['ammo-shotgun'] = true, ['ammo-musket'] = true
        }
    },

    uv = {
        item = 'uv_light',
        range = 15.0,           -- mètres : seules ces traces partent chez le joueur
        interval = 1000         -- millisecondes
    },

    gloves = {
        item = 'latex_gloves',
        minutes = 15,           -- durée de port avant déchirure
        interval = 15           -- secondes entre deux mesures d'usure
    },

    cleaning = {
        -- Métier créé au démarrage s'il manque. Mettre false pour utiliser un métier existant,
        -- puis remplacer « cleaner » dans la section access et dans config/client.lua.
        job = {
            name = 'cleaner', label = 'Nettoyeurs',
            grades = {
                { grade = 0, name = 'member', label = 'Membre', salary = 0 },
                { grade = 1, name = 'boss', label = 'Chef', salary = 0 }
            }
        },
        radius = 1.5,               -- mètres couverts par un passage
        clothFactor = 0.5,          -- le chiffon divise la qualité par deux, une fois par trace
        successScore = 0.8,         -- geste réussi à la solution enzymatique
        failedQuality = { 10, 30 }, -- qualité laissée par un geste raté
        contractOnly = true,        -- les produits ne servent que sur le lieu d'un contrat en cours
        products = {
            cloth = { item = 'cleaning_cloth', seconds = 10 },
            bleach = { item = 'bleach', seconds = 20, uses = 5 },
            enzyme = { item = 'enzyme', seconds = 20, uses = 2 }
        }
    },

    contracts = {
        account = 'bank',
        minPrice = 500,
        maxPrice = 250000,
        minTeam = 2,            -- mettre 1 pour essayer seul
        maxTeam = 4,
        radius = 100.0,         -- mètres autour du lieu indiqué
        openMinutes = 60,       -- demande sans réponse
        workMinutes = 120,      -- au-delà, le client est remboursé
        keepDays = 90
    },

    supplier = {
        label = 'Chimie LS',
        account = 'money',
        -- weekly : bidons vendus par semaine à tout le groupe, du lundi au dimanche
        products = {
            { item = 'bleach', price = 600, weekly = 10, uses = 5 },
            { item = 'enzyme', price = 2500, weekly = 4, uses = 2 },
            { item = 'uv_light', price = 200 },
            { item = 'cleaning_cloth', price = 15 }
        }
    },

    lab = {
        seconds = { print = 0, blood = 0, casing = 0 },      -- attente après le mini-jeu, 0 = rapport immédiat
        maxLost = 2,            -- marqueurs perdus au mini-jeu
        minGesture = 6000,
        gestureTtl = 900,
        recentReports = 40
    },

    registry = {
        consentSeconds = 25,
        maxPhoto = 60000        -- caractères, environ 45 Ko
    },

    samd = {
        minGesture = 6000,      -- durée minimale d'une prise de sang
        recentSearches = 5,
        capacity = 500          -- taille prévue de la base médicale
    },

    audit = {
        keepDays = 90
    },

    -- Mesure de l'équilibrage, pour le staff. Rien ici ne change le jeu.
    measure = {
        days = 14,              -- période affichée à l'ouverture
        minSample = 10,         -- en dessous, l'indicateur est jugé trop incertain
        settleHours = 24,       -- délai laissé à la police pour analyser une scène
        sceneRadius = 60.0,     -- mètres : les traces proches forment une seule scène
        sceneMinutes = 20,      -- sans nouveau dépôt pendant ce temps, une nouvelle scène commence
        linkHours = 12,         -- au-delà, un relevé sans scène connue n'est plus rattaché à un lieu
        maxSuspects = 3,        -- une piste utile compte de 1 à 3 noms
        keepDays = 90,
        -- Cibles : minimum et maximum, en pourcentage, sauf « work » en minutes
        targets = {
            names = { 30, 50 },
            unusable = { 20, 35 },
            cleaned = { 10, 25 },
            registry = { 40, 70 },
            work = { 0, 15 }
        }
    }
}
