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
		# A gate hanging off the road would never be passed.
		var gz := float(g.get("z", 0.0))
		var reach := half_width(lane, gz) - 0.2
		if absf(float(g.get("x", 0.0)) - center(lane, gz)) > reach:
			errs.append("gate off the road")
	var towers: Array = d["towers"]
	if towers.is_empty() and not d.get("mode", "siege") in ["bonus", "endless", "ladder"]:
		errs.append("no enemy towers")
	if d.get("mode", "") == "ladder":
		var cfg: Dictionary = d.get("ladder", {})
		for key in ["boss_hp", "regen", "block"]:
			if float(cfg.get(key, 0)) <= 0.0:
				errs.append("ladder without %s" % key)
	for t in towers:
		if float(t.get("hp", 0)) <= 0:
			errs.append("tower without hp")
		if t.has("spawn") and UT.id_of(str(t["spawn"].get("type", "imp"))) < 0:
			errs.append("unknown spawn type")
	for w in d.get("waves", []):
		if UT.id_of(str(w.get("type", ""))) < 0:
			errs.append("unknown wave type")
	for o in d.get("obstacles", []):
		if not o.get("kind", "") in ["wall", "post", "rotor", "spikes", "speed", "pipe", "door", "barricade", "pit"]:
			errs.append("unknown obstacle %s" % str(o.get("kind")))
		if o.get("kind", "") == "pipe":
			# Both mouths have to sit on the road, and the pipe must go forward.
			for key in ["z", "to_z"]:
				var zz := float(o.get(key, 0.0))
				if absf(zz) > float(d.get("length", 30.0)):
					errs.append("pipe outside the road")
			if float(o.get("to_z", 0.0)) <= float(o.get("z", 0.0)) + 1.0:
				errs.append("pipe must lead forward")
		if o.get("kind", "") == "pit":
			# A hole bigger than the road would swallow the whole stage.
			var hw := half_width(lane, float(o.get("z", 0.0)))
			if absf(float(o.get("x", 0.0))) + float(o.get("w", 1.0)) * 0.5 > hw + 6.0:
				errs.append("pit outside the road")
	return errs

## The endless arena is defined in code; waves are produced by the simulation.
static func endless() -> Dictionary:
	return {
		"id": 0, "name_ar": "التحدي اللانهائي", "name_en": "Endless Siege", "theme": "crystal", "mode": "endless",
		"length": 30.0, "lane": [[0.0, 4.8], [30.0, 4.8]], "player_hp": 100, "enemy_power": 1.0, "towers": [],
		"gates": [
			{"x": -2.4, "z": 7.0, "w": 2.0, "effects": [{"type": "multiply", "value": 3}]},
			{"x": 2.4, "z": 9.0, "w": 2.0, "effects": [{"type": "add", "value": 12}]},
			{"x": 0.0, "z": 15.0, "w": 2.4, "effects": [{"type": "multiply", "value": 2}], "move": {"amp": 2.4, "speed": 0.9}},
		],
		"obstacles": [], "turrets": [], "waves": [], "initial": [],
	}

const RIVALS := ["صقر الجبل", "ذئب الرمال", "نمر الوادي", "عقاب الليل", "أسد القلعة", "فهد الصحراء", "ريح الشمال", "حارس السد"]

## A raid on a rival keep. Deterministic per stage; difficulty grows with it.
static func raid(stage: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9176 + stage * 131
	var k := minf(float(stage), 40.0)
	var themes := ["oasis", "beach", "night", "dunes", "canyon", "volcano", "crystal", "sakura", "jungle", "sunset"]
	var towers: Array = []
	var xs := [0.0] if stage % 3 == 0 else [-2.6, 2.6]
	for x in xs:
		towers.append({"x": x, "z": 27.0, "hp": int((700 + k * 160) / xs.size()),
			"spawn": {"interval": 2.4, "count": int(6 + k * 0.9), "type": "imp", "delay": 2.0}})
	var gates: Array = []
	for i in 3:
		var x := rng.randf_range(-2.6, 2.6)
		var kind := "multiply" if rng.randf() < 0.75 else "add"
		var value: int = rng.randi_range(2, 4) if kind == "multiply" else rng.randi_range(2, 6) * 5
		var g := {"x": snappedf(x, 0.1), "z": 7.0 + i * 5.5, "w": 2.0, "effects": [{"type": kind, "value": value}]}
		if rng.randf() < 0.35:
			g["move"] = {"amp": 1.4, "speed": 1.0, "phase": rng.randf() * 6.0}
		gates.append(g)
	var turrets: Array = []
	if stage >= 2:
		turrets = [{"x": -4.2, "z": 21.0, "hp": 30 + stage * 4, "range": 3.5, "interval": 0.8}]
	var waves: Array = []
	for i in 6:
		waves.append({"t": 8.0 + i * 9.0, "type": "sprinter" if i % 2 == 0 else "brute",
			"count": int(6 + k * 0.6) if i % 2 == 0 else int(3 + k * 0.3), "x": -3.0 if i % 4 < 2 else 3.0, "z": 16.0})
	return {
		"id": -1, "raid": stage, "rival": RIVALS[stage % RIVALS.size()], "name_ar": "غارة", "name_en": "Raid",
		"theme": themes[stage % themes.size()], "mode": "siege", "length": 30.0, "lane": [[0.0, 4.8], [30.0, 4.8]],
		"player_hp": 90, "enemy_power": 1.0 + k * 0.012, "towers": towers, "gates": gates,
		"obstacles": [], "turrets": turrets, "waves": waves,
		"horde": {"z0": 17.0, "z1": 25.0, "brutes": true, "giants": [{"type": "golem", "x": 0.0, "z": 20.0, "hp_mult": 2.0 + k * 0.1}]},
		"crates": [{"x": snappedf(rng.randf_range(-3.0, 3.0), 0.1), "z": 13.0, "hp": int(40 + k * 6), "reward": "soldiers", "value": 40}],
	}

## The stage of the day: the same day gives the same stage on every device and
## every install, with no server and no network at all.
static func daily(day: int) -> Dictionary:
	var d := raid(day % 40)
	var rng := RandomNumberGenerator.new()
	rng.seed = 52011 + day * 7919
	var picks := ["shielder", "splitter", "totem", "brute", "sprinter", "bomber"]
	var t0 := 12.0
	for i in 5:
		var kind: String = picks[(day + i * 2) % picks.size()]
		d["waves"].append({"t": t0 + i * 9.0, "type": kind, "count": 6 + i * 3,
			"x": snappedf(rng.randf_range(-2.6, 2.6), 0.1), "z": 16.0})
	d["enemy_power"] = float(d["enemy_power"]) * 1.12
	d["waves"].sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
	d["daily_day"] = day
	d["id"] = -2
	d["mode"] = "siege"
	d["theme"] = ["crystal", "volcano", "sakura", "jungle", "sunset"][day % 5]
	d["name_ar"] = "تحدي اليوم"
	d["name_en"] = "Daily Siege"
	d["stage_ar"] = "تحدي اليوم رقم " + str(day % 1000)
	d["stage_en"] = "Daily Siege #" + str(day % 1000)
	d["hint_ar"] = "نفس المرحلة للجميع اليوم: أعِدها لتحسين نجومك"
	d["hint_en"] = "The same stage for everyone today: replay it to raise your stars"
	return d

## The boss of the week: one lair, one creature, the same for everyone in the
## same week, again with no network involved.
static func weekly(week: int) -> Dictionary:
	var kinds := ["warlord", "necro", "dragon"]
	var kind: String = kinds[week % kinds.size()]
	var themes := ["volcano", "crystal", "sakura", "night", "canyon"]
	var d := {
		"id": -3, "weekly_week": week, "name_ar": "زعيم الأسبوع", "name_en": "Weekly Boss",
		"stage_ar": "زعيم الأسبوع", "stage_en": "Weekly Boss", "mode": "boss",
		"theme": themes[week % themes.size()], "length": 34.0,
		"lane": [[0.0, 4.6], [34.0, 4.6]], "player_hp": 110, "enemy_power": 1.35,
		"towers": [{"x": -2.6, "z": 29.0, "hp": 3000, "totem": true}, {"x": 2.6, "z": 29.0, "hp": 3000, "totem": true}],
		"boss": {"x": 0.0, "z": 28.0, "type": "warlord", "kind": kind, "hp_mult": 12.0},
		"gates": [
			{"x": -2.2, "z": 7.0, "w": 2.0, "effects": [{"type": "multiply", "value": 3}]},
			{"x": 2.2, "z": 10.0, "w": 2.0, "effects": [{"type": "add", "value": 20}]},
			{"x": 0.0, "z": 16.0, "w": 2.4, "effects": [{"type": "multiply", "value": 2}]},
		],
		"obstacles": [], "turrets": [], "waves": [], "initial": [], "crates": [],
		"hint_ar": "اقتل الزعيم قبل أن ينهار سورك: البرجان الجانبيان يغذّيانه",
		"hint_en": "Kill the boss before the keep falls: the side keeps feed it",
	}
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210 + week * 457
	for i in 6:
		d["waves"].append({"t": 10.0 + i * 9.0, "type": "brute" if i % 2 == 0 else "sprinter",
			"count": 10 + i * 4, "x": -3.0 if i % 2 == 0 else 3.0, "z": 18.0})
	for i in 2:
		d["waves"].append({"t": 22.0 + i * 14.0, "type": "totem", "count": 1, "x": 0.0, "z": 24.0})
	return d

## Heroic is the same stage with the enemy line made heavier; the reward is
## larger and the stars are harder to keep, but nothing is locked behind it.
static func heroic(level: Dictionary) -> Dictionary:
	var d := level.duplicate(true)
	d["heroic"] = true
	d["enemy_power"] = float(d.get("enemy_power", 1.0)) * 1.22
	for t: Dictionary in d.get("towers", []):
		t["hp"] = int(round(float(t["hp"]) * 1.25 / 10.0) * 10)
		if t.has("spawn"):
			t["spawn"]["count"] = int(round(float(t["spawn"]["count"]) * 1.15))
	for w: Dictionary in d.get("waves", []):
		w["count"] = int(round(float(w["count"]) * 1.18))
	if d.has("boss"):
		d["boss"]["hp_mult"] = snappedf(float(d["boss"].get("hp_mult", 1.0)) * 1.2, 0.01)
	if d.has("horde"):
		d["horde"]["brutes"] = true
	return d

## Sideways offset of the road's middle at depth z (0 for a straight road).
## Lane points are [z, half_width] or [z, half_width, centre].
static func center(lane: Array, uz: float) -> float:
	var prev_z := float(lane[0][0])
	var prev_c := float(lane[0][2]) if lane[0].size() > 2 else 0.0
	if uz <= prev_z:
		return prev_c
	for i in range(1, lane.size()):
		var z1 := float(lane[i][0])
		var c1 := float(lane[i][2]) if lane[i].size() > 2 else 0.0
		if uz <= z1:
			return lerpf(prev_c, c1, smoothstep(0.0, 1.0, (uz - prev_z) / maxf(0.001, z1 - prev_z)))
		prev_z = z1
		prev_c = c1
	return prev_c

## The widest half width in the lane, for cameras and buffer reservations: an
## open plaza must fit on screen even if the road starts narrow.
static func max_half_width(lane: Array) -> float:
	var w := 0.0
	for p: Array in lane:
		w = maxf(w, float(p[1]))
	return w


static func is_curved(lane: Array) -> bool:
	for p: Array in lane:
		if p.size() > 2 and float(p[2]) != 0.0:
			return true
	return false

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
