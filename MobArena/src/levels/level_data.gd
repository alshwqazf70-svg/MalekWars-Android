extends RefCounted
## Loads and validates level JSON. Adding a level = adding a JSON file; no code
## changes are needed. See docs/LEVEL_FORMAT.md.

const UT := preload("res://src/units/unit_types.gd")
const GateEffects := preload("res://src/gates/gate_effects.gd")

const DIR := "res://data/levels"
const MAX_GATES := 62

static func count() -> int:
	var n := 0
	while FileAccess.file_exists(path_for(n + 1)):
		n += 1
	return n

static func path_for(id: int) -> String:
	return "%s/level_%02d.json" % [DIR, id]

static func load_level(id: int) -> Dictionary:
	var f := FileAccess.open(path_for(id), FileAccess.READ)
	if f == null:
		push_error("Level %d not found" % id)
		return {}
	var data: Variant = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		push_error("Level %d is not valid JSON" % id)
		return {}
	return data

## Returns a list of human-readable problems (empty when valid).
static func validate(d: Dictionary) -> PackedStringArray:
	var errs := PackedStringArray()
	for key in ["id", "length", "lane", "towers", "player_hp"]:
		if not d.has(key):
			errs.append("missing key: %s" % key)
	if errs.size() > 0:
		return errs
	var length := float(d["length"])
	if length < 12.0 or length > 40.0:
		errs.append("length out of range")
	var lane: Array = d["lane"]
	if lane.size() < 2:
		errs.append("lane needs at least two points")
	for i in range(1, lane.size()):
		if float(lane[i][0]) <= float(lane[i - 1][0]):
			errs.append("lane z must increase")
	var gates: Array = d.get("gates", [])
	if gates.size() > MAX_GATES:
		errs.append("too many gates")
	for g in gates:
		var effects: Array = g.get("effects", [])
		if effects.is_empty():
			errs.append("gate without effects")
		for e in effects:
			if not GateEffects.is_valid(e):
				errs.append("invalid gate effect %s" % str(e))
		if float(g.get("z", -1)) <= 0.5 or float(g.get("z", 99)) >= length:
			errs.append("gate outside lane")
	var towers: Array = d["towers"]
	if towers.is_empty() and d.get("mode", "siege") != "bonus":
		errs.append("no enemy towers")
	for t in towers:
		if float(t.get("hp", 0)) <= 0:
			errs.append("tower without hp")
		if t.has("spawn") and UT.id_of(str(t["spawn"].get("type", "imp"))) < 0:
			errs.append("unknown spawn type")
	for w in d.get("waves", []):
		if UT.id_of(str(w.get("type", ""))) < 0:
			errs.append("unknown wave type")
	for o in d.get("obstacles", []):
		if not o.get("kind", "") in ["wall", "post", "rotor", "spikes", "speed"]:
			errs.append("unknown obstacle %s" % str(o.get("kind")))
	return errs

## Half width of the walkable lane at depth z (linear interpolation).
static func half_width(lane: Array, uz: float) -> float:
	if uz <= float(lane[0][0]):
		return float(lane[0][1])
	for i in range(1, lane.size()):
		var z1 := float(lane[i][0])
		if uz <= z1:
			var z0 := float(lane[i - 1][0])
			var t := (uz - z0) / maxf(0.001, z1 - z0)
			return lerpf(float(lane[i - 1][1]), float(lane[i][1]), t)
	return float(lane[lane.size() - 1][1])
