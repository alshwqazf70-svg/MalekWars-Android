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
}

const MOBS := {
	"sprite": {"cost": 0, "interval_mult": 1.0},
	"dasher": {"cost": 900, "interval_mult": 0.85},
	"guardian": {"cost": 1800, "interval_mult": 2.3},
}

const CHAMPIONS := {
	"champ_titan": {"cost": 0, "charge": 45},
	"champ_archer": {"cost": 2000, "charge": 55},
	"champ_mecha": {"cost": 3000, "charge": 50},
	"champ_dino": {"cost": 4500, "charge": 70},
}

const ULTIMATES := {
	"meteor": {"cost": 0, "charge": 60},
	"sandstorm": {"cost": 1200, "charge": 50},
	"portal": {"cost": 2500, "charge": 70},
	"rockets": {"cost": 3500, "charge": 80},
	"dragon": {"cost": 0, "charge": 65},
	"legion": {"cost": 6000, "charge": 75},
}

## Card rarity per item: 0 common, 1 rare, 2 epic.
const RARITY := {
	"basic": 0, "twin": 0, "scatter": 1, "rapid": 1, "triple": 2, "bertha": 2,
	"sprite": 0, "dasher": 0, "guardian": 1,
	"champ_titan": 0, "champ_archer": 1, "champ_mecha": 1, "champ_dino": 2,
	"meteor": 0, "sandstorm": 0, "portal": 1, "rockets": 2, "dragon": 2, "legion": 2,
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
