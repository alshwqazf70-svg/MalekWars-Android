extends RefCounted
## Loads and validates level JSON. Adding a level = adding a JSON file; no code
## changes are needed. See docs/LEVEL_FORMAT.md.

const UT := preload("res://src/units/unit_types.gd")
const GateEffects := preload("res://src/gates/gate_effects.gd")

const DIR := "res://data/levels"
const MAX_GATES := 62
## The first sixty stages are the authored campaign; stages beyond it
## are the veteran remixes and deep reworks. Nothing past the line is
## deleted: veteran stages keep their stars, saves and variants.
const CAMPAIGN_COUNT := 60


static func is_campaign(id: int) -> bool:
	return id >= 1 and id <= CAMPAIGN_COUNT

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
		# The whole span should rest on the road, bar a small shoulder apron.
		var span := absf(float(g.get("x", 0.0)) - center(lane, gz)) + float(g.get("w", 2.0)) * 0.5
		if span > half_width(lane, gz) + 0.75:
			errs.append("gate hangs off the road")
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
	for c in d.get("crates", []):
		var cz := clampf(float(c.get("z", 0.0)), 0.0, length)
		# Crates may sit on the shoulder apron just past the walkable edge.
		if absf(float(c.get("x", 0.0)) - center(lane, cz)) > half_width(lane, cz) + 1.25:
			errs.append("crate off the road")
	for t in d.get("turrets", []):
		var tz := clampf(float(t.get("z", 0.0)), 0.0, length)
		if absf(float(t.get("x", 0.0)) - center(lane, tz)) > half_width(lane, tz) + 1.0:
			errs.append("turret off the road")
	for w in d.get("waves", []):
		if UT.id_of(str(w.get("type", ""))) < 0:
			errs.append("unknown wave type")
	for ev: Dictionary in d.get("events", []):
		var kind := str(ev.get("kind", ""))
		if not kind in ["meteor", "rockfall", "storm"]:
			errs.append("unknown world event %s" % kind)
			continue
		if float(ev.get("t", -1.0)) < 0.0:
			errs.append("world event without a time")
		if kind != "storm":
			var ez := float(ev.get("z", -1.0))
			if ez <= 0.5 or ez >= length:
				errs.append("world event outside lane")
			else:
				var reach2 := half_width(lane, ez) - 0.2
				if absf(float(ev.get("x", 0.0)) - center(lane, ez)) > reach2:
					errs.append("world event off the road")
	if str(d.get("mutator", "")) not in ["", "gold_rush", "second_wind", "meteor_rain", "heavy_volley", "swift_stream", "iron_keep"]:
		errs.append("unknown mutator")
	for f in d.get("forks", []):
		var fz := float(f.get("z", -1.0))
		if fz <= 2.0 or fz >= length - 2.0:
			errs.append("fork outside the lane")
		elif "left" not in f or "right" not in f or (f["left"] as Dictionary).is_empty() or (f["right"] as Dictionary).is_empty():
			errs.append("fork without both roads")
	for o in d.get("obstacles", []):
		if not o.get("kind", "") in ["wall", "post", "rotor", "spikes", "speed", "pipe", "door", "barricade", "pit", "rift"]:
			errs.append("unknown obstacle %s" % str(o.get("kind")))
		if o.get("kind", "") == "pipe":
			# Both mouths have to sit on the road, and the pipe must go forward.
			for key in ["z", "to_z"]:
				var zz := float(o.get(key, 0.0))
				if absf(zz) > float(d.get("length", 30.0)):
					errs.append("pipe outside the road")
			if float(o.get("to_z", 0.0)) <= float(o.get("z", 0.0)) + 1.0:
				errs.append("pipe must lead forward")
		if o.get("kind", "") in ["pit", "rift"]:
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
	var kinds := ["warlord", "necro", "dragon", "frost", "guardian", "hunter"]
	var kind: String = kinds[week % kinds.size()]
	var themes := ["volcano", "crystal", "sakura", "night", "canyon"]
	var d := {
		"id": -3, "weekly_week": week, "name_ar": "زعيم الأسبوع", "name_en": "Weekly Boss",
		"stage_ar": "زعيم الأسبوع", "stage_en": "Weekly Boss", "mode": "boss",
		"theme": themes[week % themes.size()], "length": 34.0,
		"lane": [[0.0, 4.6], [34.0, 4.6]], "player_hp": 140, "enemy_power": 1.2,
		"towers": [{"x": -2.6, "z": 29.0, "hp": 1800, "totem": true}, {"x": 2.6, "z": 29.0, "hp": 1800, "totem": true}],
		# The frost drake's freeze steals cannon volleys and the guardian
		# sheds blows off its shell, so those weeks carry less bulk. Bulk is
		# tuned so the reference bot kills each kind with margin to spare:
		# cutting HP alone rushed the lethal final phase onto the bot, so
		# the add waves and the keep's own endurance carry part of the ease.
		"boss": {"x": 0.0, "z": 28.0, "type": "warlord", "kind": kind, "hp_mult": {"frost": 3.8, "guardian": 4.0, "hunter": 4.2}.get(kind, 4.7)},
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
			"count": 8 + i * 3, "x": -3.0 if i % 2 == 0 else 3.0, "z": 18.0})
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
	if d.has("ladder"):
		# The ladder fields ARE the fight there: a heavier colossus, a tide
		# that starts closer and regrows faster, richer blocks that stay
		# locked longer, and (on the deeper tiers) both ladders locked.
		var cfg: Dictionary = d["ladder"]
		cfg["boss_hp"] = int(round(float(cfg.get("boss_hp", 500)) * 1.25))
		cfg["regen"] = int(round(float(cfg.get("regen", 80)) * 1.2))
		cfg["block"] = int(round(float(cfg.get("block", 250)) * 1.3))
		cfg["starter"] = int(round(float(cfg.get("starter", 6)) * 1.25))
		cfg["front"] = float(cfg.get("front", 10.0)) - 1.0
		cfg["elite_every"] = snappedf(float(cfg.get("elite_every", 8.0)) * 0.85, 0.1)
		if int(cfg.get("tier", 0)) >= 1:
			cfg["double_lock"] = true
	return d

## ---------------------------------------------------------------- replay variants
##
## Attempt 0 is the authored stage. Every later attempt is a seeded remix of
## the same stage: the road may mirror, gates drift (never off the road),
## gate prizes swap sides, obstacles re-time, crates trade places, waves
## retime and re-staff within their tier, and pressure scales inside a narrow
## documented band. The seed is a pure function of (stage, attempt), so any
## variant can be reproduced exactly from a bug report. `variant_difficulty`
## is the relative pressure of the remix (1.0 = authored); Profile pays a
## small bonus above 1.0 and never less for an easier remix.

const VARIANT_WAVE_TIERS := [
	["imp", "sprinter", "splitter"],
	["brute", "shielder", "hexer"],
	["golem", "bomber", "summoner", "totem"],
]


static func variant_seed(level_id: int, attempt: int) -> int:
	return (level_id * 2654435761 + attempt * 40503 + 97) & 0x7fffffff


static func _clamp_on_road(d: Dictionary, x: float, z: float, half_w: float) -> float:
	var lane: Array = d["lane"]
	var reach := half_width(lane, z) - half_w - 0.25
	return center(lane, z) + clampf(x - center(lane, z), -reach, reach)


static func _mirror_variant(d: Dictionary) -> void:
	for group in ["gates", "obstacles", "crates", "turrets", "waves", "towers", "events", "initial"]:
		for item: Dictionary in d.get(group, []):
			if item.has("x"):
				item["x"] = -float(item["x"])
			if item.has("to_x"):
				item["to_x"] = -float(item["to_x"])
	for p: Array in d["lane"]:
		if p.size() > 2:
			p[2] = -float(p[2])
	if d.has("boss") and d["boss"].has("x"):
		d["boss"]["x"] = -float(d["boss"]["x"])
	if d.has("horde"):
		for g: Dictionary in d["horde"].get("giants", []):
			if g.has("x"):
				g["x"] = -float(g["x"])
	if d.has("ladder"):
		d["ladder"]["rich_side"] = -int(d["ladder"].get("rich_side", 1))
	if d.has("forks"):
		for f: Dictionary in d["forks"]:
			var tmp: Dictionary = f.get("left", {})
			f["left"] = f.get("right", {})
			f["right"] = tmp


static func _wave_tier(kind: String) -> Array:
	for tier: Array in VARIANT_WAVE_TIERS:
		if kind in tier:
			return tier
	return []


static func variant(base: Dictionary, attempt: int) -> Dictionary:
	var d := base.duplicate(true)
	var level_id := int(d.get("id", 1))
	d["variant_index"] = attempt
	d["variant_seed"] = variant_seed(level_id, attempt)
	if attempt <= 0:
		d["variant_difficulty"] = 1.0
		return d
	var rng := RandomNumberGenerator.new()
	rng.seed = variant_seed(level_id, attempt)
	var factors: Array[float] = []
	if rng.randf() < 0.5:
		_mirror_variant(d)
	# Gates drift along the road, and prizes may trade sides within a team.
	var gates: Array = d.get("gates", [])
	for g: Dictionary in gates:
		var half_w := float(g.get("w", 2.0)) * 0.5
		g["x"] = snappedf(_clamp_on_road(d, float(g["x"]) + rng.randf_range(-0.9, 0.9), float(g["z"]), half_w), 0.05)
	# Prize strengths step up or down a full notch now and then: the sim
	# and the gate label both read integers, and validity needs >= 2.
	for g: Dictionary in gates:
		for e: Dictionary in g.get("effects", []):
			var et := str(e.get("type", ""))
			if et in ["multiply", "divide"] and rng.randf() < 0.3:
				e["value"] = clampi(int(e["value"]) + (1 if rng.randf() < 0.5 else -1), 2, 8)
			elif et == "add" and rng.randf() < 0.3:
				e["value"] = maxi(1, int(e["value"]) + rng.randi_range(-3, 3))
	if gates.size() >= 2 and rng.randf() < 0.6:
		var pools := {0: [], 1: []}
		for i in gates.size():
			pools[int(gates[i].get("team", 0))].append(i)
		for team in pools:
			var pool: Array = pools[team]
			if pool.size() >= 2:
				var a: int = pool[rng.randi_range(0, pool.size() - 1)]
				var b: int = pool[rng.randi_range(0, pool.size() - 1)]
				if a != b:
					var tmp: Array = gates[a]["effects"]
					gates[a]["effects"] = gates[b]["effects"]
					gates[b]["effects"] = tmp
	# Obstacles keep their shape but change their timing.
	for o: Dictionary in d.get("obstacles", []):
		if o.has("collapse_at"):
			o["collapse_at"] = maxf(4.0, float(o["collapse_at"]) + rng.randf_range(-4.0, 4.0))
		if o.has("opens_at"):
			o["opens_at"] = maxf(4.0, float(o["opens_at"]) + rng.randf_range(-4.0, 4.0))
		if o.has("phase"):
			o["phase"] = float(o["phase"]) + rng.randf_range(0.0, 3.0)
		if o.get("kind", "") == "door":
			o["phase"] = float(o.get("phase", 0.0)) + rng.randf_range(0.0, float(o.get("period", 4.4)))
	# Crates trade rewards and drift sideways, still on the road.
	var crates: Array = d.get("crates", [])
	if crates.size() >= 2 and rng.randf() < 0.5:
		var a: int = rng.randi_range(0, crates.size() - 1)
		var b: int = rng.randi_range(0, crates.size() - 1)
		if a != b:
			var tr: String = str(crates[a].get("reward", ""))
			var tv: int = int(crates[a].get("value", 0))
			crates[a]["reward"] = crates[b].get("reward", "")
			crates[a]["value"] = crates[b].get("value", 0)
			crates[b]["reward"] = tr
			crates[b]["value"] = tv
	for c: Dictionary in crates:
		c["x"] = snappedf(_clamp_on_road(d, float(c["x"]) + rng.randf_range(-1.2, 1.2), float(c["z"]), 0.8), 0.05)
	for t: Dictionary in d.get("turrets", []):
		t["x"] = snappedf(_clamp_on_road(d, float(t["x"]), float(t["z"]), 0.6), 0.05)
	if d.has("boss") and d["boss"].has("x"):
		d["boss"]["x"] = snappedf(_clamp_on_road(d, float(d["boss"]["x"]), float(d["boss"]["z"]), 1.1), 0.05)
	if d.has("horde"):
		for g: Dictionary in d["horde"].get("giants", []):
			# Giants are centre-relative in the sim, like waves.
			var ghw := half_width(d["lane"], float(g["z"])) - 0.9
			g["x"] = snappedf(clampf(float(g["x"]), -ghw, ghw), 0.05)
	# Waves retime and restaff inside their tier; counts stay in a tight band.
	for w: Dictionary in d.get("waves", []):
		var cf := rng.randf_range(0.9, 1.12)
		factors.append(cf)
		w["count"] = maxi(1, int(round(float(w.get("count", 1)) * cf)))
		w["t"] = maxf(0.5, float(w.get("t", 1.0)) + rng.randf_range(-1.5, 1.5))
		var tier := _wave_tier(str(w.get("type", "")))
		if not tier.is_empty() and rng.randf() < 0.3:
			w["type"] = tier[rng.randi_range(0, tier.size() - 1)]
	var waves: Array = d.get("waves", [])
	waves.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
	for ev: Dictionary in d.get("events", []):
		ev["t"] = maxf(2.0, float(ev.get("t", 10.0)) + rng.randf_range(-3.0, 3.0))
		if ev.has("x"):
			ev["x"] = snappedf(_clamp_on_road(d, float(ev["x"]) + rng.randf_range(-1.0, 1.0), float(ev.get("z", 4.0)), 0.6), 0.05)
	# Forks slide a little along the road and may trade their roads.
	for f: Dictionary in d.get("forks", []):
		f["z"] = snappedf(clampf(float(f.get("z", 8.0)) + rng.randf_range(-1.5, 1.5), 2.5, float(d.get("length", 30.0)) - 2.5), 0.05)
		if rng.randf() < 0.35:
			var ftmp: Dictionary = f.get("left", {})
			f["left"] = f.get("right", {})
			f["right"] = ftmp
	# Keeps and their garrisons scale inside a band the bot can still beat.
	var spawn_factors: Array[float] = []
	for t: Dictionary in d.get("towers", []):
		var tz := clampf(float(t.get("z", 4.0)) + rng.randf_range(-0.8, 0.8), 3.0, float(d.get("length", 30.0)) - 2.5)
		t["z"] = snappedf(tz, 0.05)
		t["x"] = snappedf(_clamp_on_road(d, float(t["x"]), tz, 1.0), 0.05)
		t["hp"] = int(round(float(t["hp"]) * rng.randf_range(0.94, 1.08)))
		if t.has("spawn"):
			var sf := rng.randf_range(0.92, 1.08)
			spawn_factors.append(sf)
			t["spawn"]["count"] = maxi(1, int(round(float(t["spawn"]["count"]) * sf)))
			t["spawn"]["interval"] = maxf(0.4, float(t["spawn"].get("interval", 2.0)) * rng.randf_range(0.94, 1.06))
	var enemy_factor := rng.randf_range(0.98, 1.06)
	d["enemy_power"] = float(d.get("enemy_power", 1.0)) * enemy_factor
	if d.has("boss"):
		d["boss"]["hp_mult"] = snappedf(float(d["boss"].get("hp_mult", 1.0)) * rng.randf_range(0.95, 1.08), 0.01)
	if str(d.get("mode", "")) == "ladder" and d.has("ladder"):
		var cfg: Dictionary = d["ladder"]
		if rng.randf() < 0.5:
			cfg["rich_side"] = -int(cfg.get("rich_side", 1))
		cfg["boss_hp"] = int(round(float(cfg.get("boss_hp", 500)) * rng.randf_range(0.95, 1.05)))
		cfg["block"] = int(round(float(cfg.get("block", 250)) * rng.randf_range(0.95, 1.05)))
		var cards: Array = (cfg.get("cards", []) as Array).duplicate()
		for i in range(cards.size() - 1, 0, -1):
			var j: int = rng.randi_range(0, i)
			var tmp: Variant = cards[i]
			cards[i] = cards[j]
			cards[j] = tmp
		cfg["cards"] = cards
		factors.append(float(cfg["boss_hp"]) / maxf(1.0, float(base.get("ladder", {}).get("boss_hp", 1))))
	var pressure := enemy_factor
	if not spawn_factors.is_empty():
		var avg := 0.0
		for f in spawn_factors:
			avg += f
		pressure *= avg / spawn_factors.size()
	if not factors.is_empty():
		var wsum := 0.0
		for f in factors:
			wsum += f
		pressure *= 0.7 + 0.3 * (wsum / factors.size())
	d["variant_difficulty"] = snappedf(clampf(pressure, 0.88, 1.16), 0.01)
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
