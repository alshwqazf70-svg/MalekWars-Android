extends RefCounted
## Cannon / mob / champion / ultimate catalogue. Upgrades are passed to the
## simulation as plain multipliers so the sim never reads the save file.

## interval = seconds between volleys, streams = lateral offsets per volley.
const CANNONS := {
	"basic": {"interval": 0.13, "streams": [0.0], "mob": "", "cost": 0},
	"twin": {"interval": 0.22, "streams": [-0.35, 0.35], "mob": "", "cost": 600},
	"scatter": {"interval": 0.34, "streams": [-0.8, 0.0, 0.8], "mob": "", "cost": 1500},
	"rapid": {"interval": 0.085, "streams": [0.0], "mob": "", "cost": 3200},
}

const MOBS := {
	"sprite": {"cost": 0, "interval_mult": 1.0},
	"dasher": {"cost": 900, "interval_mult": 0.85},
	"guardian": {"cost": 1800, "interval_mult": 2.3},
}

const CHAMPIONS := {
	"champ_titan": {"cost": 0, "charge": 45},
	"champ_archer": {"cost": 2000, "charge": 55},
}

const ULTIMATES := {
	"meteor": {"cost": 0, "charge": 60},
	"sandstorm": {"cost": 1200, "charge": 50},
	"portal": {"cost": 2500, "charge": 70},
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
