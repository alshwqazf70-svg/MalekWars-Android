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

## Specialisation trees. One node is active per champion/ultimate; the mods
## are plain multipliers the sim reads (defaults of 1.0 in default_loadout),
## so a node changes *how* the champion fights, not only its numbers.
## Every node carries a trade-off — a strength bought with a weakness —
## so the choice is which fight the player wants, never a free upgrade
## and never one node above the rest (see test_spec_nodes_carry_a_tradeoff).
const CHAMPION_SPECS := {
	"champ_titan": [
		{"id": "titan_shock", "radius": 1.35, "power": 0.85},
		{"id": "titan_siege", "tower": 1.6, "power": 0.8},
		{"id": "titan_bulwark", "hp": 1.3, "cd": 1.15},
	],
	"champ_archer": [
		{"id": "archer_rain", "power": 1.4, "cd": 1.25},
		{"id": "archer_mark", "radius": 1.3, "tower": 1.3, "power": 0.9},
		{"id": "archer_hunter", "cd": 0.75, "power": 0.85},
	],
	"champ_mecha": [
		{"id": "mecha_fists", "cd": 0.7, "tower": 0.85},
		{"id": "mecha_laser", "power": 1.35, "tower": 0.75},
		{"id": "mecha_plate", "hp": 1.25, "radius": 0.9},
	],
	"champ_dino": [
		{"id": "dino_wide", "radius": 1.4, "power": 0.85},
		{"id": "dino_white", "power": 1.45, "radius": 0.85},
		{"id": "dino_ember", "tower": 1.3, "hp": 1.2, "cd": 1.15},
	],
	"champ_djinn": [
		{"id": "djinn_gale", "cd": 0.8, "power": 0.9},
		{"id": "djinn_veil", "radius": 1.3, "hp": 1.15, "tower": 0.85},
		{"id": "djinn_storm", "power": 1.4, "cd": 1.2},
	],
	"champ_colossus": [
		{"id": "colossus_quake", "radius": 1.45, "cd": 1.2},
		{"id": "colossus_demo", "tower": 1.8, "radius": 0.85},
		{"id": "colossus_mount", "hp": 1.35, "power": 0.9},
	],
}
const ULTIMATE_SPECS := {
	"meteor": [{"id": "meteor_big", "ult_amp": 1.35, "ult_tower": 0.8}, {"id": "meteor_cluster", "ult_tower": 1.5, "ult_amp": 0.85}],
	"sandstorm": [{"id": "sand_long", "ult_amp": 1.5, "ult_power": 0.85}, {"id": "sand_deep", "ult_power": 1.3, "ult_amp": 0.85}],
	"portal": [{"id": "portal_wide", "ult_amp": 1.5, "ult_time": 0.8}, {"id": "portal_long", "ult_time": 1.6, "ult_amp": 0.85}],
	"rockets": [{"id": "rockets_big", "ult_power": 1.35, "ult_tower": 0.8}, {"id": "rockets_seismic", "ult_tower": 1.6, "ult_power": 0.85}],
	"dragon": [{"id": "dragon_long", "ult_time": 1.5, "ult_power": 0.85}, {"id": "dragon_twin", "ult_power": 1.3, "ult_time": 0.85}],
	"legion": [{"id": "legion_double", "ult_amp": 1.5, "ult_power": 0.85}, {"id": "legion_might", "ult_power": 1.3, "ult_amp": 0.85}],
	"quake": [{"id": "quake_deep", "ult_power": 1.35, "ult_amp": 0.85}, {"id": "quake_split", "ult_tower": 1.5, "ult_amp": 0.85}],
	"falcon": [{"id": "falcon_wide", "ult_amp": 1.6, "ult_power": 0.85}, {"id": "falcon_pierce", "ult_tower": 1.6, "ult_amp": 0.85}],
}

## Always-on champion traits (the passive layer). Profile folds the equipped
## champion's row into the loadout; the sim multiplies by it only while that
## champion is the equipped one.
const CHAMPION_PASSIVES := {
	"champ_titan": {"taken": 0.82},
	"champ_archer": {"ult": 1.25},
	"champ_mecha": {"cd": 0.85},
	"champ_dino": {"power": 1.15},
	"champ_djinn": {"fever": 1.3},
	"champ_colossus": {"taken": 0.88, "tower": 1.25},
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
		"spec_radius": 1.0, "spec_power": 1.0, "spec_tower": 1.0, "spec_hp": 1.0,
		"spec_cd": 1.0, "spec_ult_amp": 1.0, "spec_ult_power": 1.0,
		"spec_ult_tower": 1.0, "spec_ult_time": 1.0,
		"passive_taken": 1.0, "passive_power": 1.0, "passive_tower": 1.0,
		"passive_cd": 1.0, "passive_fever": 1.0, "passive_ult": 1.0,
	}
