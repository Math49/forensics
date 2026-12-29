# forensics

Police scientifique pour ESX Legacy, ox_inventory, ox_target, ox_lib et oxmysql.

> **Ceci est une base, pas une version finale.** Le script est jouable du premier tir jusqu'au rapport, mais il a été testé en petit comité, pas avec un serveur plein. Il est fait pour être réglé, complété et adapté à votre serveur.

Contenu : sang et lampe UV, empreintes et fichier de police, douilles, test de résidus de tir, labo de police, labo de l'hôpital, nettoyeurs avec contrats et fournisseur, tableau de bord staff. Textes en français et en anglais.

## Prérequis

OneSync, `es_extended` (ESX Legacy), `ox_lib`, `oxmysql`, `ox_inventory` et `ox_target`. Pour un autre framework, l'adaptation se fait dans `bridge/`.

## Mise en place

1. Mettre ce dossier dans `resources`, sous le nom exact `forensics` : les images et les objets en dépendent. Puis `ensure forensics` après les ressources ci-dessus. Les tables se créent seules.
2. Copier les 15 objets de `install/items.lua` dans `ox_inventory/data/items.lua`.
3. En jeu, face au meuble voulu : `/forensics placer labo`, `/forensics placer fichier` et `/forensics placer samd` (à l'hôpital). `/forensics placer fournisseur` installe le vendeur de produits des nettoyeurs. `/forensics retirer` enlève le poste le plus proche.
4. Le métier `cleaner` (Nettoyeurs) est créé au premier démarrage : `/setjob <id> cleaner 0`.
5. `/nettoyeurs` ouvre les contrats. Un client a besoin d'un téléphone (`phone`) sur lui.

## Équilibrage (staff)

`/forensics tableau` ouvre le tableau de bord (groupe admin). Dans la console du serveur, la même commande affiche un résumé.

- **Équilibrage** : cinq indicateurs comparés à leur cible, avec le réglage à changer s'ils en sortent.
- **Comptes rendus SAMD** : liste d'origine et noms retirés par le soignant.
- **Journal** : toutes les actions, par type, par nom ou par numéro. Conservé 90 jours.

Un indicateur n'est jugé qu'à partir de 10 cas (`measure.minSample`). Une scène compte 24 h après la première visite de la police. Après chaque changement dans `config/server.lua`, redémarrer la ressource puis cliquer sur « Recommencer la mesure ».

Une scène regroupe le sang, les douilles et les empreintes de braquage déposés à moins de 60 m, sans pause de plus de 20 minutes.

## Réglages

- `config/server.lua` : métiers et grades, qualités, durées, objets qui gardent les empreintes, sang (délais, limites, zones exclues), UV, base du SAMD, douilles (`casings` : calibres, armes sans douille, stands de tir exclus), résidus de tir (`residue`), nettoyage (`cleaning`), contrats (`contracts`, dont `minTeam` : mettre 1 pour essayer seul), fournisseur (`supplier` : prix et stock par semaine), mesure (`measure` : cibles, période, taille d'une scène).
- `config/client.lua` : animations, caméra, bras gantés, faisceau de la lampe UV, douilles au sol, lavabos (`wash.sinks`), métiers des nettoyeurs (`cleanerJobs`), commande des contrats (`contractCommand`).

## Pour les autres scripts (serveur)

    exports.forensics:DepositPrint(source, { ref = 'fleeca_vault_1', label = 'Coffre Fleeca', coords = vec3(0, 0, 0) })
    exports.forensics:DepositBlood(source, coords)   -- coords facultatif : aux pieds du joueur par défaut
    exports.forensics:IsWearingGloves(source)
    exports.forensics:GetReport('RA-2026-000001')
    AddEventHandler('forensics:reportReady', function(reportNumber, caseRef) end)

Côté client, pour ouvrir les contrats depuis une application de téléphone : `exports.forensics:openContracts()`.

## Contrôles

Console du serveur : `forensics_selftest`.

Toutes les images et icônes ont été dessinées pour cette ressource. Aucun fichier externe.

## Licence

MIT, voir `LICENSE`. Vous pouvez utiliser, modifier et redistribuer ce script en gardant la mention de l'auteur.
