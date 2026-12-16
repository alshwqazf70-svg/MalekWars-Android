class_name TerrainRules
extends RefCounted

## Terrain is a combat system, not scenery. Every rule below is evaluated from
## the same height field and feature list that produced the visible battlefield,
## so what the player sees is what the player commands (Advance Wars style:
## road speed, forest concealment, hill range, marsh penalty).

enum Kind { ROAD, PLAZA, PLAIN, FOREST, HILL, ROCK, MARSH }

# Damage a defender in this terrain takes from an ordinary attacker.
const TAKEN := {
	Kind.ROAD: 1.00, Kind.PLAZA: 1.00, Kind.PLAIN: 1.00,
	Kind.FOREST: 0.82, Kind.HILL: 0.88, Kind.ROCK: 0.90, Kind.MARSH: 1.12,
}
# Ranged attackers are further blunted by cover (forest) and high ground (hill).
const RANGED_TAKEN := { Kind.FOREST: 0.72, Kind.HILL: 0.92 }
# Movement multiplier per terrain kind.
const SPEED := {
	Kind.ROAD: 1.18, Kind.PLAZA: 1.10, Kind.PLAIN: 1.00,
	Kind.FOREST: 0.72, Kind.HILL: 0.62, Kind.ROCK: 0.45, Kind.MARSH: 0.50,
}
# Heavy siege engines bog down far worse than infantry off-road.
const SIEGE_EXTRA := { Kind.FOREST: 0.55, Kind.HILL: 0.45, Kind.MARSH: 0.40, Kind.ROCK: 0.30 }

const RANGED_ROLES := ["archer", "magic", "siege"]


static func kind_at(px: float, pz: float, biome: String, features: Array) -> int:
	for f in features:
		var c: Vector2 = f["center"]
		if Vector2(px, pz).distance_to(c) <= float(f["radius"]):
			return int(f["kind"])
	if biome == "kingdom":
		if Vector2(px, pz).length() < 12.0:
			return Kind.PLAZA
		if absf(px) < 2.4 and pz > -2.0:
			return Kind.ROAD
	var h := TerrainFactory.height_at(px, pz, biome)
	var s := TerrainFactory.slope_at(px, pz, biome)
	if s > 0.85 or h > 3.4:
		return Kind.ROCK
	if s > 0.40 or h > 1.6:
		return Kind.HILL
	return Kind.PLAIN


static func speed_scale(kind: int, role: String) -> float:
	var m := float(SPEED.get(kind, 1.0))
	if role == "siege":
		m *= float(SIEGE_EXTRA.get(kind, 1.0))
	elif role == "cavalry" and kind == Kind.FOREST:
		m *= 0.80
	# Rain turns roads and packed earth into mud.
	return m * SkyWeather.move_mul()


static func taken_mul(defender_kind: int, attacker_role: String) -> float:
	var m := float(TAKEN.get(defender_kind, 1.0))
	if attacker_role in RANGED_ROLES:
		m *= float(RANGED_TAKEN.get(defender_kind, 1.0))
		# Wet bowstrings and snow glare shorten the effective volley.
		m *= SkyWeather.ranged_mul()
	return m


static func high_ground_mul(atk_h: float, def_h: float, role: String) -> float:
	var dh := atk_h - def_h
	if role in RANGED_ROLES and dh > 0.8:
		return 1.12
	if role == "cavalry" and dh < -0.8:
		return 1.10
	return 1.0


static func concealed(kind: int) -> bool:
	return kind == Kind.FOREST


static func can_target(atk_pos: Vector3, def_pos: Vector3, def_kind: int, atk_kind: int) -> bool:
	if not concealed(def_kind):
		return true
	# Troops inside the trees can see out of them; everybody else only spots a
	# concealed unit at close range (fog of war, shortened further by weather).
	if atk_kind == Kind.FOREST:
		return true
	return atk_pos.distance_to(def_pos) <= 6.0 * SkyWeather.vision_mul()


# Terrain modifiers folded into one call for the damage pipeline.
static func damage_mul(attacker_pos: Vector3, defender_pos: Vector3, defender_kind: int, attacker_role: String) -> float:
	return taken_mul(defender_kind, attacker_role) * high_ground_mul(attacker_pos.y, defender_pos.y, attacker_role)
