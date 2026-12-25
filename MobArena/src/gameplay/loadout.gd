extends RefCounted
## Cannon / mob / champion / ultimate catalogue. Upgrades are passed to the
## simulation as plain multipliers so the sim never reads the save file.

## interval = seconds between volleys, streams = lateral offsets per volley.
const CANNONS := {
	"basic": {"interval": 0.13, "streams": [0.0], "mob": "", "cost": 0},
	"twin": {"interval": 0.22, "streams": [-0.35, 0.35], "mob": "", "cost": 600},
	"scatter": {"interval": 0.34, "streams": [-0.8, 0.0, 0.8], "mob": "", "cost": 1500},
	"rapid": {"interval": 0.085, "streams": [0.0], "mob": "", "cost": 3200},
	"triple": {"interval": 0.3, "streams": [-0.45, 0.0, 0.45], "mob": "", "cost": 4200},
	"bertha": {"interval": 0.15, "streams": [0.0], "mob": "", "cost": 5000, "giant_every": 24},
	"lance": {"interval": 0.19, "streams": [-1.1, 1.1], "mob": "lancer", "cost": 6600},
	"storm": {"interval": 0.26, "streams": [-1.4, -0.7, 0.0, 0.7, 1.4], "mob": "shade", "cost": 8200},
}

const MOBS := {
	"sprite": {"cost": 0, "interval_mult": 1.0},
	"dasher": {"cost": 900, "interval_mult": 0.85},
	"guardian": {"cost": 1800, "interval_mult": 2.3},
	"lancer": {"cost": 2600, "interval_mult": 1.15},
	"shade": {"cost": 3600, "interval_mult": 0.62},
}

const CHAMPIONS := {
	"champ_titan": {"cost": 0, "charge": 45},
	"champ_archer": {"cost": 2000, "charge": 55},
	"champ_mecha": {"cost": 3000, "charge": 50},
	"champ_dino": {"cost": 4500, "charge": 70},
	"champ_djinn": {"cost": 5600, "charge": 62},
	"champ_colossus": {"cost": 7600, "charge": 85},
}

const ULTIMATES := {
	"meteor": {"cost": 0, "charge": 60},
	"sandstorm": {"cost": 1200, "charge": 50},
	"portal": {"cost": 2500, "charge": 70},
	"rockets": {"cost": 3500, "charge": 80},
	"dragon": {"cost": 0, "charge": 65},
	"legion": {"cost": 6000, "charge": 75},
	"quake": {"cost": 7200, "charge": 82},
	"falcon": {"cost": 9000, "charge": 70},
}

## Card rarity per item: 0 common, 1 rare, 2 epic.
const RARITY := {
	"basic": 0, "twin": 0, "scatter": 1, "rapid": 1, "triple": 2, "bertha": 2,
	"sprite": 0, "dasher": 0, "guardian": 1,
	"champ_titan": 0, "champ_archer": 1, "champ_mecha": 1, "champ_dino": 2,
	"meteor": 0, "sandstorm": 0, "portal": 1, "rockets": 2, "dragon": 2, "legion": 2,
	"lance": 2, "storm": 2, "lancer": 1, "shade": 1, "champ_djinn": 2, "champ_colossus": 2,
	"quake": 2, "falcon": 2,
}

static func default_loadout() -> Dictionary:
	return {
		"cannon": "basic",
		"mob": "sprite",
		"champion": "champ_titan",
		"ultimate": "meteor",
		"fire_rate": 1.0,
		"mob_power": 1.0,
		"mob_hp": 1.0,
		"champ_power": 1.0,
		"ult_power": 1.0,
		"base_hp": 1.0,
	}
