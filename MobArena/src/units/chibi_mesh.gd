extends RefCounted
## Original soldier design, built in code and animated as a vertex-animation
## texture like every other unit: big head, shiny eyes, swinging feet and fists.
## Blue legionaries wear a helmet with a white plume, enemies grow horns.
## Colour alpha is the team-tint weight.

const RUN_FRAMES := 12
const ATTACK_FRAMES := 8
## The crowd cheers when the base falls: arms up, small hops.
const VICTORY_FRAMES := 10
const TEX_W := 1024

## Vertex grey is brightened by the tint shader: mid grey stays saturated.
const TEAM := Color(0.38, 0.38, 0.38, 1)
const TEAM_DARK := Color(0.08, 0.08, 0.1, 1)
const SKIN := Color(1.0, 0.82, 0.62, 0)
const WHITE := Color(1, 1, 1, 0)
const INK := Color(0.05, 0.05, 0.1, 0)
const GOLD := Color(1.0, 0.8, 0.2, 0)
const STEEL := Color(0.85, 0.9, 1.0, 0)
const BONE := Color(1.0, 0.93, 0.75, 0)
const WOOD := Color(0.55, 0.36, 0.18, 0)

const KINDS := ["sprite", "guardian", "dasher", "imp", "brute", "sprinter",
	"shielder", "splitter", "totem", "lancer", "shade", "champ_djinn", "champ_colossus",
	"champ_titan", "champ_archer", "champ_mecha", "champ_dino", "giant", "golem", "warlord"]
const BIG := ["champ_titan", "champ_archer", "champ_mecha", "champ_dino", "giant", "golem", "warlord"]
const CAPE := Color(0.12, 0.36, 0.95, 0)
const RUBY := Color(1.0, 0.16, 0.2, 0)

## Three visual forms per kind, unlocked by the player's troop upgrades (and by
## the campaign for the enemy). Same silhouette, heavier kit.
const TIERS := 3

## Arms in the hands: a small soldier without a weapon reads as a toy.
static func _weapon(p: Array, kind: String) -> void:
	match kind:
		"sprite":
			p.append([Vector3(0.176, 0.30, -0.03), Vector3(0.015, 0.115, 0.026), STEEL, "hand_r", 6, 5])
			p.append([Vector3(0.176, 0.182, -0.03), Vector3(0.048, 0.015, 0.028), GOLD, "hand_r", 6, 4])
			p.append([Vector3(0.176, 0.42, -0.03), Vector3(0.009, 0.028, 0.011), STEEL, "hand_r", 5, 4])
		"guardian":
			# A spear over the shield.
			p.append([Vector3(-0.205, 0.35, -0.06), Vector3(0.011, 0.30, 0.011), Color(0.45, 0.3, 0.15, 0), "hand_l", 6, 4])
			p.append([Vector3(-0.205, 0.68, -0.06), Vector3(0.026, 0.072, 0.026), STEEL, "hand_l", 6, 5])
		"dasher":
			p.append([Vector3(0.16, 0.255, -0.03), Vector3(0.012, 0.072, 0.019), STEEL, "hand_r", 6, 5])
		"imp":
			p.append([Vector3(0.17, 0.30, -0.03), Vector3(0.021, 0.098, 0.021), Color(0.4, 0.28, 0.2, 0), "hand_r", 6, 5])
		"brute":
			p.append([Vector3(0.225, 0.30, -0.05), Vector3(0.016, 0.20, 0.016), Color(0.42, 0.3, 0.2, 0), "hand_r", 6, 4])
			p.append([Vector3(0.225, 0.47, -0.05), Vector3(0.028, 0.10, 0.075), STEEL, "hand_r", 7, 5])
		"sprinter":
			p.append([Vector3(0.155, 0.25, -0.03), Vector3(0.011, 0.068, 0.017), STEEL, "hand_r", 6, 5])
		"shielder":
			p.append([Vector3(0.18, 0.27, -0.03), Vector3(0.012, 0.09, 0.018), STEEL, "hand_r", 6, 5])
		"splitter":
			p.append([Vector3(0.15, 0.24, -0.03), Vector3(0.012, 0.06, 0.016), BONE, "hand_r", 6, 5])
		"lancer":
			# A long spear reaching well past the shoulder.
			p.append([Vector3(0.17, 0.26, -0.03), Vector3(0.012, 0.27, 0.012), STEEL, "hand_r", 6, 5])
			p.append([Vector3(0.17, 0.53, -0.03), Vector3(0.03, 0.05, 0.03), GOLD, "hand_r", 5, 4])
		"shade":
			for side: float in [-1.0, 1.0]:
				p.append([Vector3(side * 0.12, 0.24, -0.02), Vector3(0.014, 0.075, 0.014), BONE, "hand_r" if side > 0.0 else "hand_l", 5, 4])
		"champ_djinn":
			# A floating lamp-bearer: bronze rings and a burning core.
			p.append([Vector3(0, 0.4, -0.22), Vector3(0.07, 0.1, 0.07), GOLD, "body", 8, 5])
			for side: float in [-1.0, 1.0]:
				p.append([Vector3(side * 0.26, 0.52, 0), Vector3(0.035, 0.035, 0.035), Color(0.5, 1.0, 0.9, 0), "head", 6, 4])
		"champ_colossus":
			# A hammer the size of a door.
			p.append([Vector3(0.3, 0.2, -0.04), Vector3(0.035, 0.19, 0.035), WOOD, "hand_r", 6, 5])
			p.append([Vector3(0.3, 0.02, -0.04), Vector3(0.16, 0.09, 0.11), STEEL, "hand_r", 9, 6])
		"hexer":
			p.append([Vector3(0.17, 0.32, -0.02), Vector3(0.011, 0.26, 0.011), Color(0.32, 0.18, 0.42, 0), "hand_r", 6, 4])
			p.append([Vector3(0.17, 0.60, -0.02), Vector3(0.034, 0.034, 0.034), Color(0.72, 0.42, 1.0, 0), "hand_r", 7, 5])
		"bomber":
			p.append([Vector3(0.19, 0.20, -0.02), Vector3(0.044, 0.05, 0.044), Color(0.15, 0.15, 0.18, 0), "hand_r", 7, 5])
		"summoner":
			p.append([Vector3(0.26, 0.40, 0), Vector3(0.013, 0.34, 0.013), Color(0.35, 0.2, 0.1, 0), "hand_r", 6, 4])
			p.append([Vector3(0.26, 0.76, 0), Vector3(0.048, 0.048, 0.048), Color(0.4, 1.0, 0.6, 0), "hand_r", 7, 5])
		"warlord":
			p.append([Vector3(0.42, 0.35, -0.06), Vector3(0.019, 0.32, 0.019), GOLD, "hand_r", 6, 4])
			p.append([Vector3(0.42, 0.66, -0.06), Vector3(0.15, 0.095, 0.028), STEEL, "hand_r", 8, 5])

## Tier trim: the same soldier, promoted. Tier 1 adds shoulder plates, tier 2 a
## crest and a cape (blue) or heavier plate and horns (enemy).
static func _trim(p: Array, kind: String, tier: int, foe: bool) -> void:
	if tier <= 0:
		return
	if BIG.has(kind):
		return
	if foe:
		for side: float in [-1.0, 1.0]:
			p.append([Vector3(side * 0.13, 0.30, 0.005), Vector3(0.06, 0.042, 0.058), TEAM_DARK if tier < 2 else INK, "body", 7, 4])
			if tier >= 2:
				p.append([Vector3(side * 0.075, 0.585, -0.02), Vector3(0.02, 0.075, 0.02), BONE, "head", 6, 4])
		return
	for side: float in [-1.0, 1.0]:
		p.append([Vector3(side * 0.128, 0.335, 0.0), Vector3(0.056, 0.036, 0.052), STEEL if tier < 2 else GOLD, "body", 7, 4])
	if tier >= 2:
		p.append([Vector3(0, 0.60, 0.012), Vector3(0.032, 0.072, 0.10), GOLD, "head", 8, 5])
		p.append([Vector3(0, 0.215, 0.105), Vector3(0.095, 0.155, 0.028), CAPE, "body", 9, 5])

## Model faces -Z. Each part: centre, radii, colour, motion, segments, rings.
static func _parts(kind: String, tier := 0) -> Array:
	if BIG.has(kind):
		return _big_parts(kind)
	var foe := kind in ["imp", "brute", "sprinter", "shielder", "splitter", "totem"]
	# A rounded toy soldier: big smooth head, real legs that swing from the
	# hips and arms that swing from the shoulders.
	var p := [
		[Vector3(0, 0.215, 0), Vector3(0.108, 0.118, 0.09), TEAM, "body", 12, 8],
		[Vector3(0, 0.135, 0), Vector3(0.092, 0.052, 0.078), TEAM_DARK if foe else TEAM, "body", 10, 5],
		[Vector3(0, 0.435, 0), Vector3(0.152, 0.146, 0.145), TEAM, "head", 16, 11],
	]
	for side: float in [-1.0, 1.0]:
		var leg := "leg_l" if side < 0.0 else "leg_r"
		var arm := "arm_l" if side < 0.0 else "arm_r"
		p.append([Vector3(side * 0.055, 0.095, 0), Vector3(0.043, 0.082, 0.046), TEAM, leg, 8, 6])
		p.append([Vector3(side * 0.058, 0.032, -0.022), Vector3(0.05, 0.034, 0.072), TEAM_DARK, leg, 8, 5])
		p.append([Vector3(side * 0.128, 0.228, 0), Vector3(0.036, 0.085, 0.04), TEAM, arm, 8, 6])
		p.append([Vector3(side * 0.136, 0.145, -0.008), Vector3(0.037, 0.037, 0.037), SKIN, arm, 7, 5])
		p.append([Vector3(side * 0.054, 0.445, -0.129), Vector3(0.039, 0.046, 0.022), WHITE, "head", 8, 5])
		p.append([Vector3(side * 0.048, 0.44, -0.149), Vector3(0.019, 0.026, 0.011), INK, "head", 6, 4])
	if foe:
		for side: float in [-1.0, 1.0]:
			p.append([Vector3(side * 0.1, 0.565, 0), Vector3(0.034, 0.072, 0.034), BONE, "head", 7, 5])
			p.append([Vector3(side * 0.06, 0.505, -0.126), Vector3(0.048, 0.015, 0.018), INK, "head", 6, 3])
		p.append([Vector3(0, 0.375, -0.132), Vector3(0.055, 0.018, 0.02), INK, "head", 8, 3])
	else:
		# Plumed helms, bright breastplates, and clean faction-coloured armour.
		if kind == "shade":
			# A deep hood instead of a plume: the shade fights unseen,
			# its eyes glowing just under the rim.
			p.append([Vector3(0, 0.515, 0.03), Vector3(0.165, 0.175, 0.16), TEAM, "head", 12, 8])
		else:
			p.append([Vector3(0, 0.585, 0.012), Vector3(0.028, 0.058, 0.105), WHITE, "head", 8, 5])
		p.append([Vector3(0, 0.17, 0), Vector3(0.112, 0.022, 0.094), GOLD, "body", 12, 4])
		p.append([Vector3(0, 0.525, -0.07), Vector3(0.125, 0.035, 0.082), STEEL, "head", 8, 4])
		p.append([Vector3(0, 0.34, -0.128), Vector3(0.052, 0.062, 0.025), GOLD, "body", 7, 4])
		for side: float in [-1.0, 1.0]:
			p.append([Vector3(side * 0.12, 0.29, 0.012), Vector3(0.058, 0.046, 0.055), STEEL, "body", 7, 4])
	if foe:
		# Dark scale pauldrons make even the smallest raiders read as a threat.
		for side: float in [-1.0, 1.0]:
			p.append([Vector3(side * 0.12, 0.29, 0.012), Vector3(0.06, 0.05, 0.06), TEAM_DARK, "body", 7, 4])
	match kind:
		"guardian":
			p.append([Vector3(-0.17, 0.2, -0.08), Vector3(0.095, 0.125, 0.028), GOLD, "hand_l", 8, 5])
		"brute":
			p.append([Vector3(0.2, 0.27, -0.04), Vector3(0.07, 0.11, 0.07), STEEL, "hand_r", 7, 5])
		"dasher", "sprinter":
			p.append([Vector3(0, 0.26, 0.13), Vector3(0.09, 0.028, 0.09), GOLD, "body", 6, 3])
	match kind:
		"lancer":
			# A transverse crest across the helm, readable at a glance:
			# the long reach is the one shooting over the first rank.
			p.append([Vector3(0, 0.605, 0.0), Vector3(0.165, 0.034, 0.045), GOLD, "head", 10, 4])
			p.append([Vector3(0, 0.572, 0.0), Vector3(0.10, 0.03, 0.05), TEAM, "head", 9, 4])
		"dasher":
			# A plume swept far back, so the runner leans into its sprint.
			p.append([Vector3(0, 0.565, 0.13), Vector3(0.026, 0.042, 0.17), WHITE, "head", 8, 5])
		"sprinter":
			# A fin mohawk: the fastest raider wears a sail.
			p.append([Vector3(0, 0.60, 0.03), Vector3(0.028, 0.07, 0.20), TEAM_DARK, "head", 8, 5])
		"imp":
			# Stubby wings: even the weakest raider means to loom.
			for side: float in [-1.0, 1.0]:
				p.append([Vector3(side * 0.15, 0.35, 0.13), Vector3(0.075, 0.105, 0.022), TEAM_DARK, "body", 8, 5])
	match kind:
		"shielder":
			# A tower shield: a wall of boards and iron across the whole front.
			p.append([Vector3(0, 0.28, -0.15), Vector3(0.19, 0.24, 0.035), TEAM_DARK, "body", 10, 6])
			p.append([Vector3(0, 0.28, -0.175), Vector3(0.15, 0.19, 0.02), STEEL, "body", 9, 5])
			p.append([Vector3(0, 0.44, -0.18), Vector3(0.05, 0.05, 0.02), GOLD, "body", 7, 4])
		"splitter":
			# An unstable blob: a second lobe growing out of its shoulder.
			p.append([Vector3(0.12, 0.34, 0.04), Vector3(0.085, 0.085, 0.085), TEAM, "body", 9, 6])
			p.append([Vector3(-0.11, 0.2, 0.03), Vector3(0.07, 0.07, 0.07), TEAM_DARK, "body", 8, 5])
			for side: float in [-1.0, 1.0]:
				p.append([Vector3(side * 0.05, 0.5, -0.1), Vector3(0.014, 0.05, 0.014), BONE, "head", 5, 4])
		"totem":
			# A carved idol on a plinth with a healing crystal in its chest.
			p.append([Vector3(0, 0.09, 0), Vector3(0.2, 0.09, 0.2), TEAM_DARK, "body", 10, 5])
			p.append([Vector3(0, 0.38, 0), Vector3(0.15, 0.26, 0.14), Color(0.62, 0.6, 0.52, 0), "body", 10, 7])
			p.append([Vector3(0, 0.38, -0.145), Vector3(0.07, 0.09, 0.03), Color(0.3, 1.0, 0.55, 0), "body", 8, 5])
			p.append([Vector3(0, 0.68, 0), Vector3(0.13, 0.09, 0.13), Color(0.75, 0.72, 0.6, 0), "head", 10, 6])
			for side: float in [-1.0, 1.0]:
				p.append([Vector3(side * 0.09, 0.74, -0.06), Vector3(0.03, 0.03, 0.02), Color(0.4, 1.0, 0.6, 0), "head", 6, 4])
	_weapon(p, kind)
	_trim(p, kind, tier, foe)
	return p

static func _eyes(p: Array, y: float, z: float, gap: float, size: float, iris: Color) -> void:
	for side: float in [-1.0, 1.0]:
		p.append([Vector3(side * gap, y, z), Vector3(size, size * 1.05, size * 0.55), WHITE, "head", 9, 6])
		p.append([Vector3(side * gap * 0.9, y - size * 0.1, z - size * 0.45), Vector3(size * 0.52, size * 0.65, size * 0.3), iris, "head", 8, 5])

## Giants: the heroes (golden armour) and the enemy titans.
static func _big_parts(kind: String) -> Array:
	var p := [
		[Vector3(-0.11, 0.09, 0), Vector3(0.085, 0.12, 0.11), TEAM_DARK, "foot_l", 10, 7],
		[Vector3(0.11, 0.09, 0), Vector3(0.085, 0.12, 0.11), TEAM_DARK, "foot_r", 10, 7],
		[Vector3(0, 0.34, 0), Vector3(0.22, 0.2, 0.16), TEAM, "body", 16, 10],
		[Vector3(0, 0.2, 0), Vector3(0.17, 0.07, 0.13), TEAM_DARK, "body", 14, 6],
		[Vector3(0, 0.6, -0.02), Vector3(0.14, 0.13, 0.13), TEAM, "head", 16, 10],
	]
	for side: float in [-1.0, 1.0]:
		var hand := "hand_l" if side < 0.0 else "hand_r"
		p.append([Vector3(side * 0.25, 0.45, 0), Vector3(0.11, 0.1, 0.11), TEAM, "body", 12, 8])
		p.append([Vector3(side * 0.31, 0.32, -0.01), Vector3(0.07, 0.11, 0.07), TEAM_DARK, hand, 9, 6])
		p.append([Vector3(side * 0.33, 0.2, -0.05), Vector3(0.1, 0.095, 0.11), TEAM, hand, 12, 8])
	match kind:
		"champ_titan", "giant":
			p.append([Vector3(0, 0.29, 0.175), Vector3(0.12, 0.19, 0.025), Color(0.85, 0.08, 0.14, 0), "body", 12, 8])
			p.append([Vector3(0, 0.46, 0.17), Vector3(0.16, 0.03, 0.04), STEEL, "body", 10, 5])
			p.append([Vector3(0, 0.72, 0), Vector3(0.035, 0.09, 0.14), RUBY, "head", 9, 6])
			p.append([Vector3(0, 0.37, -0.155), Vector3(0.065, 0.065, 0.025), Color(0.3, 0.95, 1.0, 0), "body", 10, 6])
			p.append([Vector3(0, 0.615, -0.125), Vector3(0.11, 0.028, 0.03), INK, "head", 10, 5])
			for side: float in [-1.0, 1.0]:
				p.append([Vector3(side * 0.05, 0.615, -0.15), Vector3(0.025, 0.014, 0.01), Color(0.5, 1.0, 1.0, 0), "head", 6, 4])
				p.append([Vector3(side * 0.3, 0.52, 0), Vector3(0.04, 0.08, 0.04), STEEL, "body", 7, 5])
		"champ_archer":
			p.append([Vector3(0, 0.66, 0.02), Vector3(0.165, 0.11, 0.165), CAPE, "head", 14, 8])
			p.append([Vector3(0, 0.3, 0.17), Vector3(0.12, 0.19, 0.025), CAPE, "body", 12, 8])
			_eyes(p, 0.6, -0.135, 0.055, 0.032, Color(0.1, 0.5, 0.2, 0))
			for k in 7:
				var t := (k - 3) / 3.0
				p.append([Vector3(-0.38, 0.28 + t * 0.26, -0.1 + t * t * 0.13), Vector3(0.022, 0.05, 0.022), Color(0.55, 0.3, 0.12, 0), "hand_l", 6, 4])
			p.append([Vector3(-0.37, 0.28, 0.03), Vector3(0.006, 0.26, 0.006), WHITE, "hand_l", 4, 4])
		"champ_mecha":
			p.append([Vector3(0, 0.61, -0.12), Vector3(0.11, 0.035, 0.04), Color(0.3, 1.0, 0.95, 0), "head", 12, 6])
			p.append([Vector3(0, 0.36, -0.15), Vector3(0.09, 0.09, 0.03), STEEL, "body", 10, 6])
			p.append([Vector3(0, 0.36, -0.175), Vector3(0.04, 0.04, 0.015), RUBY, "body", 8, 5])
			for side: float in [-1.0, 1.0]:
				p.append([Vector3(side * 0.09, 0.74, 0), Vector3(0.012, 0.075, 0.012), STEEL, "head", 6, 4])
				p.append([Vector3(side * 0.09, 0.82, 0), Vector3(0.028, 0.028, 0.028), RUBY, "head", 7, 5])
				p.append([Vector3(side * 0.13, 0.42, 0.18), Vector3(0.055, 0.13, 0.055), STEEL, "body", 9, 6])
		"champ_dino":
			p.append([Vector3(0, 0.57, -0.14), Vector3(0.105, 0.075, 0.13), TEAM, "head", 12, 8])
			p.append([Vector3(0, 0.54, -0.2), Vector3(0.085, 0.02, 0.085), INK, "head", 10, 5])
			_eyes(p, 0.66, -0.12, 0.065, 0.036, INK)
			for side: float in [-1.0, 1.0]:
				p.append([Vector3(side * 0.05, 0.535, -0.245), Vector3(0.014, 0.025, 0.014), WHITE, "head", 5, 4])
			for k in 4:
				p.append([Vector3(0, 0.7 - k * 0.14, 0.12 + k * 0.035), Vector3(0.025, 0.07, 0.05), Color(0.2, 0.85, 0.35, 0), "body", 7, 5])
				p.append([Vector3(0, 0.22 - k * 0.04, 0.18 + k * 0.085), Vector3(0.09 - k * 0.018, 0.075 - k * 0.014, 0.09), TEAM, "body", 9, 6])
		"golem":
			for spot in [Vector3(-0.22, 0.54, 0), Vector3(0.24, 0.55, 0.02), Vector3(0, 0.5, 0.13)]:
				p.append([spot, Vector3(0.09, 0.09, 0.09), TEAM_DARK, "body", 6, 4])
			p.append([Vector3(0, 0.37, -0.15), Vector3(0.07, 0.09, 0.03), Color(1.0, 0.75, 0.1, 0), "body", 6, 4])
			_eyes(p, 0.62, -0.125, 0.055, 0.032, RUBY)
			p.append([Vector3(0, 0.55, -0.12), Vector3(0.07, 0.018, 0.02), INK, "head", 8, 4])
		"warlord":
			_eyes(p, 0.63, -0.12, 0.057, 0.036, RUBY)
			p.append([Vector3(0, 0.55, -0.11), Vector3(0.08, 0.035, 0.035), INK, "head", 10, 5])
			for side: float in [-1.0, 1.0]:
				p.append([Vector3(side * 0.06, 0.68, -0.12), Vector3(0.055, 0.018, 0.02), INK, "head", 6, 4])
				p.append([Vector3(side * 0.05, 0.562, -0.14), Vector3(0.016, 0.034, 0.016), BONE, "head", 6, 4])
				p.append([Vector3(side * 0.15, 0.72, 0), Vector3(0.05, 0.085, 0.05), BONE, "head", 9, 6])
				p.append([Vector3(side * 0.2, 0.81, -0.01), Vector3(0.028, 0.06, 0.028), BONE, "head", 7, 5])
				p.append([Vector3(side * 0.28, 0.54, 0), Vector3(0.045, 0.09, 0.045), BONE, "body", 7, 5])
			p.append([Vector3(0, 0.2, 0), Vector3(0.2, 0.045, 0.15), GOLD, "body", 14, 5])
			p.append([Vector3(0, 0.37, -0.155), Vector3(0.075, 0.075, 0.025), GOLD, "body", 10, 6])
			p.append([Vector3(0, 0.37, -0.175), Vector3(0.035, 0.035, 0.015), RUBY, "body", 8, 5])
			p.append([Vector3(0, 0.34, 0.17), Vector3(0.2, 0.26, 0.04), Color(0.3, 0.05, 0.4, 0), "body", 12, 8])
	_weapon(p, kind)
	if kind in ["champ_titan", "champ_archer", "champ_mecha", "giant"]:
		# Crowned silhouettes and gold shoulder plates mark allied legends at range.
		p.append([Vector3(0, 0.75, -0.01), Vector3(0.11, 0.025, 0.12), GOLD, "head", 9, 4])
		for side: float in [-1.0, 1.0]:
			p.append([Vector3(side * 0.25, 0.47, 0.015), Vector3(0.115, 0.075, 0.12), GOLD, "body", 9, 5])
	return p

## Swing of a limb about its joint: [pivot height, angle in radians].
static func _swing(motion: String, attack: bool, k: float, victory := false) -> Vector2:
	var s := sin(k * TAU)
	if victory:
		# Both arms up, hands shaking with the cheer.
		match motion:
			"arm_l", "arm_r":
				return Vector2(0.29, -2.2 + s * 0.35)
			"hand_l", "hand_r":
				return Vector2(0.29, -2.2 + s * 0.35)
			"leg_l", "leg_r":
				return Vector2(0.17, 0.0)
		return Vector2.ZERO
	match motion:
		"leg_l":
			return Vector2(0.17, 0.0 if attack else s * 0.85)
		"leg_r":
			return Vector2(0.17, 0.0 if attack else -s * 0.85)
		"arm_l":
			return Vector2(0.29, maxf(0.0, s) * 1.5 if attack else -s * 0.75)
		"arm_r":
			return Vector2(0.29, maxf(0.0, -s) * 2.2 if attack else s * 0.75)
	return Vector2.ZERO

static func _offset(motion: String, attack: bool, k: float, victory := false) -> Vector3:
	var s := sin(k * TAU)
	if victory:
		var hop := absf(sin(k * TAU)) * (0.09 if BIG.has("") else 0.09)
		return Vector3(0, hop, 0)
	var bob := Vector3(0, absf(s) * (0.012 if attack else 0.035), 0)
	var lunge := Vector3(0, 0, -maxf(0.0, s) * 0.05) if attack else Vector3.ZERO
	if motion.begins_with("leg_"):
		return Vector3.ZERO
	if motion.begins_with("arm_"):
		return bob + lunge
	match motion:
		"foot_l":
			return Vector3.ZERO if attack else Vector3(0, maxf(0.0, s) * 0.06, -s * 0.085)
		"foot_r":
			return Vector3.ZERO if attack else Vector3(0, maxf(0.0, -s) * 0.06, s * 0.085)
		"hand_r":
			if attack:
				return Vector3(0, maxf(0.0, -s) * 0.13, -maxf(0.0, s) * 0.16) + lunge
			return bob + Vector3(0, 0, -s * 0.07)
		"hand_l":
			return bob + lunge + (Vector3.ZERO if attack else Vector3(0, 0, s * 0.07))
		"head":
			return bob * 1.25 + lunge * 1.3
	return bob + lunge

## Same dictionary layout as ModelLibrary.unit().
## `detail` < 1 builds the crowd version: the same parts, colours and motion
## with coarser spheres, for when hundreds of small soldiers are on screen.
static func build(kind: String, detail := 1.0, tier := 0) -> Dictionary:
	var parts := _parts(kind, tier)
	var colours := PackedColorArray()
	var index := PackedInt32Array()
	var base := PackedVector3Array()
	var normals := PackedVector3Array()
	var owner := PackedInt32Array()
	for n in parts.size():
		var part: Array = parts[n]
		var centre: Vector3 = part[0]
		var r: Vector3 = part[1]
		var segs: int = maxi(5, roundi(part[4] * detail))
		var rings: int = maxi(3, roundi(part[5] * detail))
		var first := base.size()
		for j in rings + 1:
			var v := PI * j / rings
			for i in segs:
				var u := TAU * i / segs
				var d := Vector3(sin(v) * cos(u), cos(v), sin(v) * sin(u))
				base.append(centre + d * r)
				normals.append(Vector3(d.x / r.x, d.y / r.y, d.z / r.z).normalized())
				colours.append(part[2])
				owner.append(n)
		for j in rings:
			for i in segs:
				var a := first + j * segs + i
				var b := first + j * segs + (i + 1) % segs
				var c := a + segs
				var d := b + segs
				# The pole rows collapse to a point: skip their empty triangles.
				if j > 0:
					index.append_array(PackedInt32Array([a, c, b]))
				if j < rings - 1:
					index.append_array(PackedInt32Array([b, c, d]))
	var verts := base.size()
	var rows := ceili(float(verts) / TEX_W)
	var frames := RUN_FRAMES + ATTACK_FRAMES + VICTORY_FRAMES
	var pos_img := Image.create(TEX_W, rows * frames, false, Image.FORMAT_RGBH)
	var nrm_img := Image.create(TEX_W, rows * frames, false, Image.FORMAT_RGBH)
	var rest := PackedVector3Array()
	for f in frames:
		var victory := f >= RUN_FRAMES + ATTACK_FRAMES
		var attack := f >= RUN_FRAMES and not victory
		var k := float((f - (RUN_FRAMES + ATTACK_FRAMES) if victory else f % RUN_FRAMES)) / RUN_FRAMES
		for i in verts:
			var motion: String = parts[owner[i]][3]
			var p := base[i]
			var nr := normals[i]
			var swing := _swing(motion, attack, k, victory)
			if swing.y != 0.0:
				var turn := Basis(Vector3.RIGHT, swing.y)
				var pivot := Vector3(p.x, swing.x, 0.0)
				p = pivot + turn * (p - pivot)
				nr = turn * nr
			p += _offset(motion, attack, k, victory)
			if f == 0:
				rest.append(p)
			var x := i % TEX_W
			var y := f * rows + i / TEX_W
			pos_img.set_pixel(x, y, Color(p.x, p.y, p.z))
			nrm_img.set_pixel(x, y, Color(nr.x, nr.y, nr.z))
	var ids := PackedVector2Array()
	for i in verts:
		ids.append(Vector2(i, 0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = rest
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV2] = ids
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return {
		"mesh": mesh,
		"pos": ImageTexture.create_from_image(pos_img), "nrm": ImageTexture.create_from_image(nrm_img),
		"rows": rows, "run_frames": RUN_FRAMES, "attack_frames": ATTACK_FRAMES,
		"victory_frames": VICTORY_FRAMES, "first_victory": RUN_FRAMES + ATTACK_FRAMES,
		"run_seconds": 0.75 if BIG.has(kind) else 0.5, "attack_seconds": 0.7 if BIG.has(kind) else 0.5,
		"victory_seconds": 1.0,
	}
