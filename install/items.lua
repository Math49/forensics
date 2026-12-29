-- À copier dans ox_inventory/data/items.lua, à l'intérieur de la table « return { … } ».
	['latex_gloves'] = {
		label = 'Gants en latex',
		weight = 20,
		stack = false,
		close = true,
		consume = 0,
		description = 'Protègent des empreintes. Se déchirent après 15 minutes de port.',
		client = { image = 'nui://forensics/web/images/latex_gloves.png' },
		server = { export = 'forensics.useGloves' }
	},

	['print_kit'] = {
		label = 'Poudre et pinceau',
		weight = 300,
		stack = false,
		close = true,
		consume = 0,
		description = 'Pour relever les empreintes sur une arme, un véhicule ou une surface.',
		client = { image = 'nui://forensics/web/images/print_kit.png', export = 'forensics.usePrintKit' }
	},

	['print_film'] = {
		label = 'Film adhésif',
		weight = 5,
		description = 'Un film par relevé.',
		client = { image = 'nui://forensics/web/images/print_film.png' }
	},

	['print_scanner'] = {
		label = 'Lecteur d\'empreintes',
		weight = 400,
		stack = false,
		close = true,
		consume = 0,
		description = 'Compare les doigts d\'une personne au fichier de police.',
		client = { image = 'nui://forensics/web/images/print_scanner.png', export = 'forensics.useScanner' }
	},

	['evidence_seal'] = {
		label = 'Scellé',
		weight = 50,
		stack = false,
		client = { image = 'nui://forensics/web/images/evidence_seal.png' }
	},

	['forensic_report'] = {
		label = 'Rapport d\'analyse',
		weight = 10,
		stack = false,
		close = true,
		consume = 0,
		client = { image = 'nui://forensics/web/images/forensic_report.png', export = 'forensics.openReport' }
	},

	['uv_light'] = {
		label = 'Lampe UV',
		weight = 300,
		stack = false,
		close = true,
		consume = 0,
		description = 'Fait briller le sang. Utiliser pour allumer ou éteindre.',
		client = { image = 'nui://forensics/web/images/uv_light.png', export = 'forensics.useUvLight' }
	},

	['blood_swab'] = {
		label = 'Coton-tige stérile',
		weight = 5,
		description = 'Un par tache de sang, avec la lampe UV allumée.',
		client = { image = 'nui://forensics/web/images/blood_swab.png' }
	},

	['blood_kit'] = {
		label = 'Kit de prise de sang',
		weight = 50,
		close = true,
		consume = 0,
		description = 'Garrot, compresse, aiguille et tube. Un kit par patient.',
		client = { image = 'nui://forensics/web/images/blood_kit.png', export = 'forensics.useBloodKit' }
	},

	['blood_tube'] = {
		label = 'Tube de sang',
		weight = 20,
		stack = false,
		client = { image = 'nui://forensics/web/images/blood_tube.png' }
	},

	['medical_report'] = {
		label = 'Compte rendu médical',
		weight = 10,
		stack = false,
		close = true,
		consume = 0,
		client = { image = 'nui://forensics/web/images/medical_report.png', export = 'forensics.openMedicalReport' }
	},

	['gsr_kit'] = {
		label = 'Kit de résidus de tir',
		weight = 60,
		close = true,
		consume = 0,
		description = 'Tampon et réactif. Un kit par personne.',
		client = { image = 'nui://forensics/web/images/gsr_kit.png', export = 'forensics.useResidueKit' }
	},

	['cleaning_cloth'] = {
		label = 'Chiffon humide',
		weight = 80,
		close = true,
		consume = 0,
		description = 'Abîme le sang et les empreintes sans les effacer.',
		client = { image = 'nui://forensics/web/images/cleaning_cloth.png', export = 'forensics.useCleaner' }
	},

	['bleach'] = {
		label = 'Javel concentrée',
		weight = 1500,
		stack = false,
		close = true,
		consume = 0,
		client = { image = 'nui://forensics/web/images/bleach.png', export = 'forensics.useCleaner' }
	},

	['enzyme'] = {
		label = 'Solution enzymatique',
		weight = 700,
		stack = false,
		close = true,
		consume = 0,
		client = { image = 'nui://forensics/web/images/enzyme.png', export = 'forensics.useCleaner' }
	},
