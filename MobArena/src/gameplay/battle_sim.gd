extends RefCounted
## Deterministic battle simulation with no Node/scene dependencies, so the same
## code runs in the game, in headless tests and in the balance bot.
## Coordinates: x = lateral, z = depth (0 = player line, length = enemy end).

const UT := preload("res://src/units/unit_types.gd")
const Store := preload("res://src/units/unit_store.gd")
const Grid := preload("res://src/units/spatial_grid.gd")
const GateEffects := preload("res://src/gates/gate_effects.gd")
const LevelData := preload("res://src/levels/level_data.gd")
const NavField := preload("res://src/levels/nav_field.gd")
const Loadout := preload("res://src/gameplay/loadout.gd")

const CANNON_Z := 0.9
const BASE_LINE := 0.7
const TOWER_RADIUS := 1.25
const SENSE := 2.6
const MAX_EVENTS := 160
const ESCALATE_AFTER := 25.0
const ESCALATE_PERIOD := 30.0
const DRAGON_TIME := 3.2
const SPECIAL_EVERY := 3.6
## Enemy keeps shell the cannon: a marked spot, then the fireball lands.
const SHELL_WARNING := 1.3
const SHELL_RADIUS := 1.15
const BLAST_RADIUS := 1.4
const BLAST_DAMAGE := 4.0
const SUMMON_INTERVAL := 3.5
## Every cannon stream fires this many soldiers side by side.
const VOLLEY := 5
## The legion creeps at this share of its speed and wakes within this reach.
const MARCH_SPEED := 0.45
const WAKE_REACH := 1.5
## The keeps stop calling troops while the field is already this full, so a
## stalled battle never snowballs beyond recovery.
const RED_FIELD_LIMIT := 600
const FEVER_COST := 400
const FEVER_TIME := 6.0

## Weak point: seconds the boss stays open after a blow, and the extra damage.
const BOSS_EXPOSED := 1.5
## An aimed blow the player can walk out of: marked on the road, then landed.
const BOSS_AIM_WARN := 1.4
const BOSS_AIM_RADIUS := 1.2
const BOSS_WEAK_BONUS := 1.5
## Each tyrant's weak point is its own: the frost drake shatters, the
## hunter overextends after a dash, the dragon's hide barely gives and
## the guardian's shell cracks wide open for one short moment.
const BOSS_WEAK := {"warlord": 1.5, "necro": 1.5, "dragon": 1.35, "frost": 1.9, "guardian": 1.6, "hunter": 1.7}
var level: Dictionary
var loadout: Dictionary
var _eq_champ_id := -1
var dragon_time := DRAGON_TIME
var store = Store.new()
var _grid_blue = Grid.new(Store.CAPACITY)
var _grid_red = Grid.new(Store.CAPACITY)

var gates: Array = []
var obstacles: Array = []
var towers: Array = []
var turrets: Array = []
var crates: Array = []
var fever_meter := 0
var fever_until := 0.0
var endless_wave := 0
var _endless_next := 0.0
var _blasts: Array = []
var waves: Array = []
var lane: Array = []
var length := 24.0
var mode := "siege"

var cannon_x := 0.0
var cannon_target_x := 0.0
var firing := false
var _fire_timer := 0.0

var player_hp := 100.0
var player_max_hp := 100.0
var champion_charge := 0
var _champ_acc := 0.0
var ult_charge := 0
## Seconds since the dragon took off; negative when it is not in the air.
var dragon_t := -1.0
var _dragon_power := 1.0
## "warlord" (stomp), "dragon" (fire breath) or "necro" (raises the dead).
var boss_kind := "warlord"
var boss_enraged := false
## Share of blows owed to the army (see _damage).
var _tough_debt := 0.0
## 1 to 3: the fight changes at two thirds and one third of the boss's health.
var boss_phase := 1
## After each blow the boss is open for a moment: its weak point.
var boss_exposed_until := 0.0
## Where the drake's next breath will fall (announced before it does).
var boss_aim := 0.0
## Flank the warlord is charging to.
var _boss_goal := INF
var _boss_next := 0.0
var _boss_blows := 0
var _boss_warned := -1.0
var _boss_full := 1.0
## Next special attack of each champion on the field, by pool slot.
var _special_next := {}
## Fireballs in the air: {x, t} with t the landing time.
var shells: Array = []
## Aimed boss blows, waiting for their moment to land.
var boss_strikes: Array = []
var _shell_next := 0.0
var _shell_every := 0.0 # 0 = this battle has no bombardment
var stun_until := 0.0
## Timed world events authored per stage: telegraphed meteors and rockfalls
## that punish a clumped stream, and storms that slow the enemy line.
var world_events: Array = []
var _pending_strikes: Array = []
var storm_until := 0.0
## The frost drake's breath: the cannon locks solid and the blue stream
## slows where the cold column lands.
var cannon_frozen_until := 0.0
var blue_slow_until := 0.0
var bonus_score := 0
## The loot window: when a keep cracks, every kill for the next seconds pays
## double (triple if a second keep cracks inside the window). Timing a burst --
## or the ult -- to that window is the reward for reading the fight.
const LOOT_TIME := 3.0
var loot_until := 0.0
var loot_mult := 1
var _looted := {}
## Fork choices: as the spearhead crosses a fork line, the road the
## cannon stands on is the road the army takes. Each bargain is real:
## fresh soldiers, firepower, coins, a healed keep — or the price.
var forks: Array = []
var fork_power_mult := 1.0
## Stage mutator: the stage's own law this battle. Every mutator
## favours the player or the purse, never the enemy — a stage's
## character comes from opportunity, not unfairness.
var mutator := ""
var _mutator_t := 0.0
var _mutator_done := false
## Kill streak: red kills since our last loss. Milestones pay.
var streak := 0
var boss_index := -1
var boss_required := false
## Winding road: soldiers follow the bend instead of scraping along the edge.
var curved := false
## Non-null only on stages that opt into open routing (forks, mazes, bridges).
var nav = null
var _shield_was := false
var enemy_power := 1.0

## Cached flow direction per soldier: a heading is good for a few ticks, and
## the field lookups are the hot path on open stages.
var _nav_vx := PackedFloat32Array()
var _nav_vz := PackedFloat32Array()
var _nav_at := PackedInt32Array()
var _pending_target := PackedInt32Array()
var _pending_damage := PackedFloat32Array()
var _pending_type := PackedInt32Array()
var _pending_count := 0
## Where the attacker stood when the blow was struck (the shield reads it).
var _totem_at := 0.0
var _pending_x := PackedFloat32Array()
var _pending_z := PackedFloat32Array()

var time := 0.0
var tick := 0
var result := "" # "", "win", "lose"
var events: Array = []
var _blue_front := 0.0
var _blue_cx := 0.0
var stats := {"fired": 0, "kills": 0, "gate_passes": 0, "champions": 0, "ultimates": 0, "towers": 0, "losses": 0, "bosses": 0, "loot": 0, "gold": 0, "forks": 0, "streak": 0}

func setup(level_data: Dictionary, p_loadout: Dictionary = {}) -> void:
	level = level_data.duplicate(true)
	_nav_vx.resize(Store.CAPACITY)
	_nav_vz.resize(Store.CAPACITY)
	_nav_at.resize(Store.CAPACITY)
	_nav_at.fill(-4)
	_pending_target.resize(Store.CAPACITY)
	_pending_damage.resize(Store.CAPACITY)
	_pending_type.resize(Store.CAPACITY)
	_pending_x.resize(Store.CAPACITY)
	_pending_z.resize(Store.CAPACITY)
	loadout = Loadout.default_loadout()
	loadout.merge(p_loadout, true)
	_eq_champ_id = UT.id_of(str(loadout.get("champion", "")))
	dragon_time = DRAGON_TIME
	store.clear()
	lane = level["lane"]
	if LevelData.is_curved(lane):
		_build_center_table(float(level["length"]) + 20.0)
	curved = LevelData.is_curved(lane)
	length = float(level["length"])
	mode = level.get("mode", "siege")
	enemy_power = float(level.get("enemy_power", 1.0))
	player_max_hp = float(level["player_hp"]) * float(loadout["base_hp"])
	player_hp = player_max_hp
	gates = []
	var id := 0
	for g in level.get("gates", []):
		gates.append({
			"id": id, "x": float(g["x"]), "base_x": float(g["x"]), "z": float(g["z"]),
			"half_w": float(g.get("w", 2.0)) * 0.5, "effects": g["effects"], "rung": bool(g.get("rung", false)),
			"team": int(g.get("team", 0)), "move": g.get("move", {}), "broken": g.has("from"),
		})
		if g.has("from"):
			gates[id]["from"] = float(g["from"])
		id += 1
	obstacles = []
	for o in level.get("obstacles", []):
		var ob: Dictionary = o.duplicate()
		ob["base_x"] = float(o["x"])
		ob["x"] = float(o["x"])
		ob["z"] = float(o["z"])
		ob["angle"] = float(o.get("angle", 0.0))
		ob["open"] = false
		if ob["kind"] == "barricade":
			ob["hp"] = float(o["hp"])
			ob["max_hp"] = ob["hp"]
		obstacles.append(ob)
	towers = []
	for t in level.get("towers", []):
		var sp: Dictionary = t.get("spawn", {})
		towers.append({
			"x": float(t["x"]), "z": float(t["z"]), "hp": float(t["hp"]), "max_hp": float(t["hp"]),
			"spawn": sp, "timer": float(sp.get("delay", 1.0)), "destroyed": false,
			"base_x": float(t["x"]), "move": t.get("move", {}), "totem": bool(t.get("totem", false)),
			"flee": bool(t.get("flee", false)), "flee_speed": float(t.get("flee_speed", 1.5)),
		})
	if str(level.get("mutator", "")) == "iron_keep":
		for t in towers:
			t["hp"] *= 0.7
			t["max_hp"] *= 0.7
	turrets = []
	for t in level.get("turrets", []):
		turrets.append({
			"x": float(t["x"]), "z": float(t["z"]), "range": float(t.get("range", 3.5)),
			"interval": float(t.get("interval", 0.8)), "timer": 1.0,
			"hp": float(t.get("hp", 20)), "max_hp": float(t.get("hp", 20)), "splash": float(t.get("splash", 0.0)),
		})
	crates = []
	for c in level.get("crates", []):
		crates.append({"x": float(c["x"]), "z": float(c["z"]), "hp": float(c["hp"]), "max_hp": float(c["hp"]),
			"reward": str(c.get("reward", "soldiers")), "value": int(c.get("value", 20))})
	fever_meter = 0
	fever_until = 0.0
	endless_wave = 0
	_endless_next = 3.0
	_blasts = []
	waves = []
	for w in level.get("waves", []):
		waves.append(w.duplicate())
	waves.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
	cannon_x = 0.0
	shells = []
	boss_strikes = []
	_shell_next = 9.0
	_shell_every = 0.0
	var shell_level := int(level.get("id", 0))
	if mode == "endless":
		_shell_every = 4.5
	elif mode != "bonus" and shell_level >= 4:
		_shell_every = maxf(2.8, 7.0 - shell_level * 0.13)
	cannon_target_x = 0.0
	firing = false
	_fire_timer = 0.0
	champion_charge = 0
	ult_charge = 0
	dragon_t = -1.0
	dragon_time = DRAGON_TIME
	boss_kind = "warlord"
	_tough_debt = 0.0
	boss_enraged = false
	boss_phase = 1
	boss_exposed_until = 0.0
	boss_aim = 0.0
	_boss_goal = INF
	_boss_next = 5.0
	_boss_blows = 0
	_boss_warned = -1.0
	_special_next = {}
	stun_until = 0.0
	world_events = []
	for ev: Dictionary in level.get("events", []):
		var e := ev.duplicate()
		e["fired"] = false
		world_events.append(e)
	world_events.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
	forks = []
	for f in level.get("forks", []):
		var fork: Dictionary = f.duplicate()
		fork["done"] = false
		fork["side"] = ""
		forks.append(fork)
	fork_power_mult = 1.0
	mutator = str(level.get("mutator", ""))
	_mutator_t = 8.0
	_mutator_done = false
	streak = 0
	_pending_strikes = []
	storm_until = 0.0
	cannon_frozen_until = 0.0
	blue_slow_until = 0.0
	bonus_score = 0
	loot_until = 0.0
	loot_mult = 1
	_looted = {}
	boss_index = -1
	boss_required = level.has("boss")
	_shield_was = false
	for t in towers:
		_shield_was = _shield_was or t["totem"]
	time = 0.0
	tick = 0
	result = ""
	events = []
	for k in stats:
		stats[k] = 0
	if boss_required:
		var b: Dictionary = level["boss"]
		boss_index = store.spawn(UT.id_of(str(b.get("type", "warlord"))), float(b.get("x", 0.0)), float(b.get("z", length - 4.0)))
		if boss_index >= 0:
			store.hp[boss_index] *= float(b.get("hp_mult", 1.0))
			_boss_full = store.hp[boss_index]
			boss_kind = str(b.get("kind", "warlord"))
	_blue_front = 0.0
	nav = null
	if bool(level.get("nav", false)):
		var f = NavField.new()
		f.configure(lane, length, curved)
		if f.useful():
			f.rebuild(obstacles, _nav_goals())
			nav = f
	_spawn_horde(level.get("horde", {}))
	for u in level.get("initial", []):
		_spawn_block(UT.id_of(str(u["type"])), float(u["x"]), float(u["z"]), int(u["count"]))

## A packed red legion filling the road in front of the keeps, plus its giants.
func _spawn_horde(h: Dictionary) -> void:
	if h.is_empty():
		return
	var imp := UT.id_of("imp")
	var brute := UT.id_of("brute")
	var z0 := float(h["z0"])
	# The authoring pass moves the keeps and their final defence rank deeper.
	# Carry the back edge of the packed horde with that line too; otherwise a
	# widening gap opens between the last enemy rank and the new tower line.
	var depth := float(level.get("fortress_depth", 0.0))
	var old_front := -INF
	for tower: Dictionary in towers:
		old_front = maxf(old_front, float(tower["z"]) - depth)
	var z1 := float(h["z1"]) + depth
	var fill := float(h.get("fill", 1.0))
	var giants: Array = h.get("giants", []).duplicate(true)
	for g in giants:
		var gz := float(g["z"])
		if old_front - gz <= 8.0:
			gz += depth
			g["z"] = gz
		var gx := float(g["x"])
		var i := store.spawn(UT.id_of(str(g.get("type", "golem"))), gx, gz, 1, 0, Store.F_MARCH)
		if i >= 0:
			store.hp[i] *= float(g.get("hp_mult", 1.0))
	# A wider road must not mean a bigger legion: the horde keeps the crowd it
	# had in a corridor, spread thinner, so open stages stay winnable.
	var spread := clampf(LevelData.max_half_width(lane) / 4.8, 1.0, 2.4)
	var row := 0
	var z := z0
	while z <= z1:
		var hw := LevelData.half_width(lane, z) - 0.35
		var t := brute if bool(h.get("brutes", false)) and row % 7 == 6 else imp
		var step := (0.46 if t == imp else 0.66) * spread
		var mid := LevelData.center(lane, z)
		var x := -hw * fill + (0.23 if row % 2 == 1 else 0.0)
		while x <= hw * fill:
			var free := true
			for gi in giants.size():
				if absf(x + mid - float(giants[gi]["x"])) < 1.2 and absf(z - float(giants[gi]["z"])) < 1.0:
					free = false
			if free:
				store.spawn(t, x + mid, z, 1, 0, Store.F_MARCH)
			x += step
		z += 0.48
		row += 1

# ---------------------------------------------------------------- input API

func set_cannon_target(x_pos: float) -> void:
	if time < cannon_frozen_until:
		return
	var hw := LevelData.half_width(lane, CANNON_Z) - 0.6
	cannon_target_x = clampf(x_pos, -hw, hw)

func set_firing(v: bool) -> void:
	firing = v

func champion_cost() -> int:
	return int(Loadout.CHAMPIONS[loadout["champion"]]["charge"]) * VOLLEY / 3

func ult_cost() -> int:
	return int(Loadout.ULTIMATES[loadout["ultimate"]]["charge"] * 1.5)

func champion_ready() -> bool:
	return result == "" and champion_charge >= champion_cost()

func ult_ready() -> bool:
	return result == "" and ult_charge >= ult_cost()

func release_champion() -> bool:
	if not champion_ready():
		return false
	var t := UT.id_of(str(loadout["champion"]))
	var i := store.spawn(t, cannon_x, CANNON_Z + 0.4)
	if i < 0:
		return false
	store.hp[i] *= float(loadout["champ_power"]) * float(loadout.get("spec_hp", 1.0))
	champion_charge = 0
	_champ_acc = 0.0
	_special_next[i] = time + 1.2
	stats["champions"] += 1
	_event(["champion", cannon_x, CANNON_Z])
	return true

func use_ultimate() -> bool:
	if not ult_ready():
		return false
	ult_charge = 0
	stats["ultimates"] += 1
	var power := float(loadout["ult_power"]) * float(loadout.get("spec_ult_power", 1.0))
	var amp := float(loadout.get("spec_ult_amp", 1.0))
	var tt := float(loadout.get("spec_ult_tower", 1.0))
	var utime := float(loadout.get("spec_ult_time", 1.0))
	match str(loadout["ultimate"]):
		"meteor":
			var c := _densest_red()
			_blast(c.x, c.y, 3.0 * amp, 12.0 * power)
			for k in towers.size():
				if not towers[k]["destroyed"]:
					_hit_tower(k, 15.0 * power * tt)
			_event(["ult", "meteor", c.x, c.y])
		"rockets":
			var c := _densest_red()
			for k in 9:
				var ox := (k % 3 - 1) * 2.0
				var oz := (k / 3 - 1) * 2.6
				_blast(c.x + ox, c.y + oz, 1.6 * amp, 8.0 * power)
				_event(["blast", c.x + ox, c.y + oz])
			for k in towers.size():
				if not towers[k]["destroyed"]:
					_hit_tower(k, 30.0 * power * tt)
		"dragon":
			dragon_t = 0.0
			dragon_time = DRAGON_TIME * utime
			_dragon_power = power
			_event(["ult", "dragon", cannon_x, CANNON_Z])
		"sandstorm":
			stun_until = time + 4.0 * power * amp
			_event(["ult", "sandstorm", 0.0, length * 0.5])
		"legion":
			# Every champion already on the field answers the call again, twice,
			# beside himself. With nobody out there the equipped champion is
			# called instead, so the button is never a wasted tap.
			var calls: Array = []
			var rng := store.team_range(0)
			for i in range(rng.x, rng.y):
				if (store.flags[i] & 1) and UT.is_champion(store.type[i]):
					calls.append([store.type[i], store.x[i], store.z[i], store.count[i]])
			for c in calls:
				var hw := LevelData.half_width(lane, float(c[2])) - 0.4
				for side: float in [-1.0, 1.0]:
					var ux := clampf(float(c[1]) + side * 0.85, -hw, hw)
					_spawn_block(int(c[0]), ux, float(c[2]) - 0.3, maxi(1, int(round(float(c[3]) * amp))))
			if calls.is_empty():
				var t := UT.id_of(str(loadout["champion"]))
				for side: float in [-1.0, 1.0]:
					_spawn_block(t, clampf(cannon_x + side * 0.9, -3.5, 3.5), CANNON_Z + 0.6, 1)
			_event(["ult", "legion", cannon_x, CANNON_Z])
		"quake":
			# The ground opens along the whole road: everything on it is hit, and
			# the keeps take a real bite as well.
			var rng := store.team_range(1)
			for i in range(rng.x, rng.y):
				if store.flags[i] & 1:
					_damage(i, 9.0 * power)
			for k in towers.size():
				if towers[k]["hp"] > 0.0:
					towers[k]["hp"] = maxf(0.0, float(towers[k]["hp"]) - 220.0 * power * tt)
			_event(["ult", "quake", 0.0, length * 0.5])
		"falcon":
			# A falcon stoops down the middle: a line of damage from the cannon
			# to the last keep, thinning the road for the army behind it.
			var rng2 := store.team_range(1)
			for i in range(rng2.x, rng2.y):
				if (store.flags[i] & 1) and absf(store.x[i] - cannon_x) < 1.6 * amp:
					_damage(i, 26.0 * power)
			for k in towers.size():
				if towers[k]["hp"] > 0.0:
					towers[k]["hp"] = maxf(0.0, float(towers[k]["hp"]) - 160.0 * power * tt)
			_event(["ult", "falcon", cannon_x, 0.0])
		"portal":
			var z := minf(length * 0.35, 7.0)
			var gate := {
				"x": cannon_x, "base_x": cannon_x, "z": z, "half_w": 1.2 * power * amp,
				"effects": [{"type": "multiply", "value": 3}], "team": 0, "move": {}, "broken": false,
				"expires": time + 6.0 * utime,
			}
			var id := _runtime_gate_slot()
			gate["id"] = id
			if id == gates.size():
				gates.append(gate)
			else:
				gates[id] = gate
			_event(["ult", "portal", cannon_x, z, id])
	return true

## Reuse an expired portal slot so the 64-bit gate mask never runs out of bits.
func _runtime_gate_slot() -> int:
	for i in gates.size():
		if gates[i].has("expires") and gates[i]["broken"]:
			var keep: int = ~(1 << i)
			for j in Store.CAPACITY:
				store.gates[j] &= keep
			return i
	return gates.size()

# ---------------------------------------------------------------- stepping

func step(dt: float) -> void:
	if result != "":
		return
	time += dt
	tick += 1
	_update_movers(dt)
	_update_totems(dt)
	_update_cannon(dt)
	_update_spawners(dt)
	_build_grids()
	_update_dragon(dt)
	_update_specials()
	_update_shells()
	_update_boss()
	_update_boss_strikes()
	_update_world_events()
	_update_mutators()
	_update_units(dt)
	_update_forks()
	_update_turrets(dt)
	_check_end()

## World events fire once at their authored second. Meteors and rockfalls
## are telegraphed for 1.3 s (the same readable warning as a boss blow), so
## the counterplay is positioning: spread the stream, or move the cannon.
func _update_world_events() -> void:
	for ev: Dictionary in world_events:
		if bool(ev.get("fired", false)) or time < float(ev.get("t", 9999.0)):
			continue
		ev["fired"] = true
		match str(ev.get("kind", "")):
			"storm":
				storm_until = time + float(ev.get("value", 6.0))
				_event(["storm", float(ev.get("value", 6.0))])
			"meteor", "rockfall":
				var x := float(ev.get("x", 0.0))
				var z := float(ev.get("z", length * 0.4))
				_pending_strikes.append({"x": x, "z": z, "t": time + 1.3, "kind": str(ev["kind"])})
				_event([str(ev["kind"]) + "_warn", x, z, 1.3])
	for k in range(_pending_strikes.size() - 1, -1, -1):
		var st: Dictionary = _pending_strikes[k]
		if time < float(st["t"]):
			continue
		_pending_strikes.remove_at(k)
		var x: float = float(st["x"])
		var z: float = float(st["z"])
		if str(st["kind"]) == "meteor":
			_splash(0, x, z, 2.2, 2.0, 48)
			_event(["meteor_hit", x, z])
		else:
			_splash(0, x, z, 1.6, 3.0, 32)
			_splash(1, x, z, 1.6, 3.0, 32)
			_event(["rockfall_hit", x, z])
	_resolve_blasts()


## The next fork the spearhead has not reached yet (for the HUD chip).
func fork_ahead() -> Dictionary:
	for f in forks:
		if not f["done"]:
			return f
	return {}

## A fork is decided by where the cannon stands as the spearhead crosses
## its line: left of the road's centre takes the left road.
func _update_forks() -> void:
	for f in forks:
		if f["done"] or _blue_front < float(f["z"]):
			continue
		f["done"] = true
		var side := "right" if cannon_x > center_at(float(f["z"])) else "left"
		f["side"] = side
		stats["forks"] += 1
		_apply_fork(f, f[side])
		_event(["fork", str(f.get("kind", "road")), side, cannon_x, float(f["z"])])

## One road's bargain, priced in the open: every field is named in the
## HUD chip before the player commits by steering.
func _apply_fork(f: Dictionary, road: Dictionary) -> void:
	var z := float(f["z"])
	var mid := center_at(z)
	var spawn_n := int(road.get("spawn", 0))
	if road.has("spawn_frac"):
		spawn_n = maxi(spawn_n, mini(400, int(float(store.logical[0]) * float(road["spawn_frac"]))))
	if spawn_n > 0:
		_spawn_block(UT.id_of(str(loadout["mob"])), cannon_x, CANNON_Z + 0.6, spawn_n)
	if road.has("power"):
		fork_power_mult *= float(road["power"])
	if road.has("gold"):
		stats["gold"] += int(road["gold"]) * (2 if mutator == "gold_rush" else 1)
	if road.has("heal"):
		player_hp = minf(player_max_hp, player_hp + float(road["heal"]) * player_max_hp)
	if road.has("tower_dmg"):
		var k := _nearest_tower(mid, z)
		if k >= 0:
			_hit_tower(k, float(road["tower_dmg"]))
	if road.has("boss_hp") and boss_alive():
		store.hp[boss_index] = clampf(store.hp[boss_index] + float(road["boss_hp"]) * _boss_full, 1.0, _boss_full * 1.3)
	if road.has("ambush"):
		var a: Dictionary = road["ambush"]
		_spawn_block(UT.id_of(str(a.get("type", "brute"))), mid, z + float(a.get("ahead", 4.0)), int(a.get("count", 10)))
	if road.has("sacrifice"):
		# The front rank pays the toll: an authored share of every soldier
		# in the band, straight past the toughness debt combat obeys.
		# The fraction accumulates across slots, so single-soldier agents
		# pay their share too instead of rounding down to nothing.
		var frac := clampf(float(road["sacrifice"]), 0.0, 0.9)
		var rng := store.team_range(0)
		var carry := 0.0
		for j in range(rng.x, rng.y):
			if (store.flags[j] & 1) and store.z[j] > z - 9.0 and store.z[j] <= z + 1.0:
				carry += float(store.count[j]) * frac
				var toll := int(carry)
				carry -= float(toll)
				if toll > 0:
					stats["losses"] += store.remove(j, toll)

## The stage's own law, ticking quietly under the battle.
func _update_mutators() -> void:
	if mutator == "second_wind" and not _mutator_done and _blue_front > length * 0.55:
		_mutator_done = true
		player_hp = minf(player_max_hp, player_hp + player_max_hp * 0.3)
		_spawn_block(UT.id_of(str(loadout["mob"])), cannon_x, CANNON_Z + 0.6, 40)
		_event(["second_wind", cannon_x, CANNON_Z])
	elif mutator == "meteor_rain" and time >= _mutator_t and mode in ["siege", "boss"]:
		_mutator_t = time + 11.0
		var c := _densest_red()
		_blast(c.x, c.y, 2.3, 6.0)
		_resolve_blasts()
		_event(["meteor_hit", c.x, c.y])

func _update_shells() -> void:
	var standing := false
	for t in towers:
		if not t["destroyed"]:
			standing = true
	if _shell_every > 0.0 and standing and time >= _shell_next:
		_shell_next = time + _shell_every
		var hw := LevelData.half_width(lane, CANNON_Z) - 0.5
		var spots := [cannon_x]
		# Late keeps also cover one escape route.
		if int(level.get("id", 0)) >= 18:
			spots.append(clampf(cannon_x + (-3.4 if cannon_x > 0.0 else 3.4), -hw, hw))
		for x: float in spots:
			shells.append({"x": x, "t": time + SHELL_WARNING})
			_event(["incoming", x, SHELL_WARNING])
	for k in range(shells.size() - 1, -1, -1):
		var shell: Dictionary = shells[k]
		if time < float(shell["t"]):
			continue
		shells.remove_at(k)
		var hit := absf(cannon_x - float(shell["x"])) < SHELL_RADIUS
		if hit:
			var dmg := player_max_hp * 0.11
			player_hp = maxf(0.0, player_hp - dmg)
			_event(["base_hit", dmg])
		_splash(0, float(shell["x"]), CANNON_Z + 0.8, 1.6, 4.0, 14)
		_event(["impact", float(shell["x"]), hit])

## Every champion periodically unleashes its own signature attack.
func _update_specials() -> void:
	for i in _special_next.keys():
		if (store.flags[i] & 1) == 0 or not UT.is_champion(store.type[i]):
			_special_next.erase(i)
			continue
		if time < float(_special_next[i]):
			continue
		var is_eq: bool = store.type[i] == _eq_champ_id
		_special_next[i] = time + SPECIAL_EVERY * (float(loadout.get("spec_cd", 1.0)) * float(loadout.get("passive_cd", 1.0)) if is_eq else 1.0)
		var x: float = store.x[i]
		var z: float = store.z[i]
		var power := float(loadout["champ_power"])
		var sr := float(loadout.get("spec_radius", 1.0)) if is_eq else 1.0
		var sp := (float(loadout.get("spec_power", 1.0)) * float(loadout.get("passive_power", 1.0))) if is_eq else 1.0
		var st := float(loadout.get("spec_tower", 1.0)) if is_eq else 1.0
		match store.type[i]:
			UT.CHAMP_TITAN:
				_area_attack(x, z + 1.0, 2.8 * sr, 2.8 * sr, 7.0 * power * sp, 14.0 * power * st)
				_event(["special", "slam", x, z + 1.0])
			UT.CHAMP_MECHA:
				_area_attack(x, z + 5.0, 0.8 * sr, 5.0 * sr, 6.0 * power * sp, 18.0 * power * st)
				_event(["special", "laser", x, z])
			UT.CHAMP_ARCHER:
				var c := _densest_red()
				_area_attack(c.x, c.y, 2.2 * sr, 2.2 * sr, 5.0 * power * sp, 10.0 * power * st)
				_event(["special", "rain", c.x, c.y])
			_:
				_area_attack(x, z + 3.0, 2.6 * sr, 3.0 * sr, 6.0 * power * sp, 16.0 * power * st)
				_event(["special", "inferno", x, z + 3.0])
	_resolve_blasts()

## Hurts every enemy inside an ellipse, and any keep it touches.
func _area_attack(cx: float, cz: float, rx: float, rz: float, dmg: float, tower_dmg: float) -> void:
	var rng := store.team_range(1)
	for j in range(rng.x, rng.y):
		if store.flags[j] & 1:
			var dx: float = (store.x[j] - cx) / rx
			var dz: float = (store.z[j] - cz) / rz
			if dx * dx + dz * dz <= 1.0:
				for k in mini(store.count[j], 8):
					_damage(j, dmg)
	for k in towers.size():
		var dx: float = (towers[k]["x"] - cx) / (rx + 0.8)
		var dz: float = (towers[k]["z"] - cz) / (rz + 0.8)
		if not towers[k]["destroyed"] and dx * dx + dz * dz <= 1.0:
			_hit_tower(k, tower_dmg)

func _update_boss() -> void:
	if not boss_alive():
		return
	var i := boss_index
	if not boss_enraged and store.hp[i] < _boss_full * 0.5:
		boss_enraged = true
		_event(["enrage", store.x[i], store.z[i]])
	var share: float = store.hp[i] / _boss_full
	var phase := 1 if share > 0.66 else (2 if share > 0.33 else 3)
	if phase > boss_phase:
		boss_phase = phase
		_enter_boss_phase(i)
	if _boss_goal != INF:
		store.x[i] = move_toward(store.x[i], _boss_goal, (2.6 if boss_kind == "hunter" else 1.6) / 30.0)
	if time >= _boss_next - 1.2 and _boss_warned != _boss_next and time >= stun_until:
		_boss_warned = _boss_next
		boss_aim = _breath_spot(i) if boss_kind in ["dragon", "frost"] else store.x[i]
		_event(["boss_warn", {"dragon": "drake", "necro": "necro", "frost": "frost", "guardian": "guardian", "hunter": "hunter"}.get(boss_kind, "slam"), store.z[i], boss_aim])
		# Every other blow is aimed at the cannon: telegraph it, then land it
		# where the cannon stood. Move aside and it misses.
		if _boss_blows % 2 == 0 or boss_phase >= 2 or boss_kind == "hunter":
			boss_strikes.append({"x": cannon_x, "t": time + BOSS_AIM_WARN, "kind": boss_kind})
			_event(["boss_aim", boss_kind, cannon_x, store.z[i]])
	if time < _boss_next or time < stun_until:
		return
	var x: float = store.x[i]
	var z: float = store.z[i]
	var every := 6.0
	match boss_kind:
		"dragon":
			every = 5.0
			var rng := store.team_range(0)
			for j in range(rng.x, rng.y):
				if (store.flags[j] & 1) and absf(store.x[j] - boss_aim) < 1.8 and store.z[j] < z and store.z[j] > z - 9.0:
					var n: int = mini(store.count[j], 6)
					for k in n:
						_damage(j, 2.0)
			if boss_phase >= 3:
				# The last phase sweeps both flanks, so no side is safe.
				var other := LevelData.center(lane, z) * 2.0 - boss_aim
				for j in range(rng.x, rng.y):
					if (store.flags[j] & 1) and absf(store.x[j] - other) < 1.8 and store.z[j] < z and store.z[j] > z - 9.0:
						var m: int = mini(store.count[j], 4)
						for q in m:
							_damage(j, 2.0)
				_event(["boss_breath", other, z])
			# Close to home the flames reach the base too.
			if z < 10.0:
				player_hp = maxf(0.0, player_hp - 6.0)
				_event(["base_hit", 6.0])
			_event(["boss_breath", boss_aim, z])
		"necro":
			every = 7.0
			var hw := LevelData.half_width(lane, z) - 1.2
			for side: float in [-1.0, 1.0]:
				var mid := LevelData.center(lane, z - 1.5)
				_spawn_block(UT.IMP, clampf(x - mid + side * 2.2, -hw, hw), z - 1.5, 9)
				_event(["summon", clampf(x + side * 2.2, -hw, hw), z - 1.5])
			_event(["boss_raise", x, z])
		"frost":
			every = 5.5
			var frng := store.team_range(0)
			for j in range(frng.x, frng.y):
				if (store.flags[j] & 1) and absf(store.x[j] - boss_aim) < 1.8 and store.z[j] < z and store.z[j] > z - 9.0:
					var n: int = mini(store.count[j], 5)
					for k in n:
						_damage(j, 1.2)
			cannon_frozen_until = maxf(cannon_frozen_until, time + 0.7 + 0.2 * float(boss_phase - 1))
			blue_slow_until = maxf(blue_slow_until, time + 2.0)
			_event(["boss_frost", boss_aim, z])
		"guardian":
			every = 7.0
			_splash(0, x, z - 0.8, 3.4, 3.5, 40)
			_event(["boss_stomp", x, z])
			_event(["boss_guard", x, z])
		"hunter":
			every = 5.0
			var hmid := LevelData.center(lane, z)
			var hside := -1.0 if cannon_x < hmid else 1.0
			_boss_goal = hmid + hside * maxf(0.0, LevelData.half_width(lane, z) - 1.7)
			_splash(0, x, z - 0.8, 2.6, 3.0, 36)
			_event(["boss_dash", x, z])
		_:
			_splash(0, x, z - 0.8, 3.0, 3.0, 36)
			_event(["boss_stomp", x, z])
	_boss_blows += 1
	_boss_next = time + every * (0.6 if boss_enraged else 1.0)
	boss_exposed_until = time + (BOSS_EXPOSED + 0.7 if boss_phase >= 3 else BOSS_EXPOSED)
	_event(["boss_exposed", store.x[i], store.z[i]])

## Landed aimed blows: a dodge the player failed, or a near miss.
func _update_boss_strikes() -> void:
	for k in range(boss_strikes.size() - 1, -1, -1):
		var st: Dictionary = boss_strikes[k]
		if time < float(st["t"]):
			continue
		boss_strikes.remove_at(k)
		var x: float = float(st["x"])
		var hit: bool = absf(cannon_x - x) < BOSS_AIM_RADIUS
		_splash(0, x, CANNON_Z + 0.6, 1.5, 6.0, 16)
		if hit:
			player_hp = maxf(0.0, player_hp - player_max_hp * 0.07)
			stun_until = maxf(stun_until, time + 1.0)
			_event(["base_hit", player_max_hp * 0.07])
		_event(["boss_land", str(st["kind"]), x, hit])

## The drake breathes on whichever side of the road holds more soldiers, so
## moving the cannon across after the warning saves the next wave.
func _breath_spot(i: int) -> float:
	var mid := LevelData.center(lane, store.z[i])
	var weight := 0
	var rng := store.team_range(0)
	for j in range(rng.x, rng.y):
		if store.flags[j] & 1:
			weight += store.count[j] * (1 if store.x[j] >= mid else -1)
	return mid + (1.8 if weight >= 0 else -1.8)

func _enter_boss_phase(i: int) -> void:
	var z: float = store.z[i]
	var hw := LevelData.half_width(lane, z)
	var mid := LevelData.center(lane, z - 1.5)
	_event(["boss_phase", boss_phase, store.x[i], z])
	match boss_kind:
		"dragon":
			_spawn_block(UT.SPRINTER, 0.0, z - 1.0, 6 * boss_phase)
		"necro":
			# A wall of risen dead across the whole road.
			for k in 3:
				_spawn_block(UT.IMP, (k - 1) * (hw - 1.3), z - 2.5, 6 * boss_phase)
				_event(["summon", mid + (k - 1) * (hw - 1.3), z - 2.5])
		"frost":
			_spawn_block(UT.SPRINTER, 0.0, z - 1.0, 4 * boss_phase)
		"guardian":
			for gside: float in [-1.0, 1.0]:
				_spawn_block(UT.BRUTE, gside * (hw - 1.4), z - 1.0, boss_phase)
			_event(["boss_guard", store.x[i], z])
		"hunter":
			_spawn_block(UT.SPRINTER, 0.0, z - 1.0, 3 * boss_phase)
			var hmid2 := LevelData.center(lane, z)
			var away := -1.0 if store.x[i] > hmid2 else 1.0
			_boss_goal = hmid2 + away * maxf(0.0, hw - 1.7)
		_:
			# The warlord charges over to one flank and calls his guard to the other.
			var side := -1.0 if boss_phase == 2 else 1.0
			_boss_goal = LevelData.center(lane, z) + side * maxf(0.0, hw - 1.7)
			_spawn_block(UT.BRUTE, -side * (hw - 1.4), z - 1.0, 2 * boss_phase - 1)

## Depth of the dragon's fire front; it travels the whole lane once.
func dragon_front() -> float:
	return lerpf(0.0, length + 1.5, clampf(dragon_t / dragon_time, 0.0, 1.0))

func _update_dragon(dt: float) -> void:
	if dragon_t < 0.0:
		return
	var before := dragon_front() if dragon_t > 0.0 else -1.0
	dragon_t += dt
	var front := dragon_front()
	var rng := store.team_range(1)
	for j in range(rng.x, rng.y):
		if store.flags[j] & 1:
			var z_pos: float = store.z[j]
			if z_pos > before and z_pos <= front:
				for k in mini(store.count[j], 8):
					_damage(j, 9.0 * _dragon_power)
	for k in towers.size():
		var tz: float = towers[k]["z"]
		if not towers[k]["destroyed"] and tz > before and tz <= front + 0.01:
			_hit_tower(k, 22.0 * _dragon_power)
	_resolve_blasts()
	if dragon_t >= dragon_time:
		dragon_t = -1.0

func _event(e: Array) -> void:
	if events.size() < MAX_EVENTS:
		events.append(e)

## Live keeps are the army's destination; the field is rebuilt when one falls.
func _nav_goals() -> Array:
	var g: Array = []
	for t in towers:
		if not t["destroyed"] and not t.get("flee", false):
			g.append(Vector2(float(t["x"]), float(t["z"])))
	return g

func _update_movers(dt: float) -> void:
	for g in gates:
		var m: Dictionary = g["move"]
		if not m.is_empty():
			g["x"] = g["base_x"] + sin(time * float(m.get("speed", 1.0)) + float(m.get("phase", 0.0))) * float(m.get("amp", 1.0))
		if g.has("expires") and time >= g["expires"]:
			g["broken"] = true
		elif g.has("from"):
			g["broken"] = time < g["from"]
	for t in towers:
		if t.get("flee", false) and not t["destroyed"] and time >= stun_until:
			# A hunted keep backs off deeper into its own ground and sidesteps
			# to the empty flank. It never charges the cannon: that would drag
			# the whole army the wrong way down the road.
			var sp: float = float(t.get("flee_speed", 1.5))
			var hw := LevelData.half_width(lane, t["z"]) - 1.3
			var mid := LevelData.center(lane, t["z"]) if curved else 0.0
			var side := -1.0 if _blue_cx > t["x"] else 1.0
			t["x"] = clampf(t["x"] + side * sp * dt, mid - hw, mid + hw)
			if _blue_front > float(t["z"]) - 7.0:
				t["z"] = minf(float(t["z"]) + sp * dt, length - 0.8)
			else:
				t["z"] = maxf(float(t["z"]) - sp * 0.25 * dt, length * 0.35)
		var tm: Dictionary = t["move"]
		if not tm.is_empty() and not t["destroyed"] and time >= stun_until:
			t["x"] = t["base_x"] + sin(time * float(tm.get("speed", 0.5)) + float(tm.get("phase", 0.0))) * float(tm.get("amp", 1.0))
	for o in obstacles:
		if o["kind"] == "door":
			var open: bool = fposmod(time + float(o.get("phase", 0.0)), float(o.get("period", 5.0))) < float(o.get("open_for", 2.5))
			if open != o["open"]:
				o["open"] = open
		var m: Dictionary = o.get("move", {})
		if not m.is_empty():
			o["x"] = o["base_x"] + sin(time * float(m.get("speed", 1.0)) + float(m.get("phase", 0.0))) * float(m.get("amp", 1.0))
		if o["kind"] == "rotor":
			o["angle"] = float(o.get("angle0", 0.0)) + time * float(o.get("speed", 1.2))
		# A bridge that collapses, or a road that opens later in the fight.
		if o.has("collapse_at"):
			o["open"] = time < float(o["collapse_at"])
		if o.has("opens_at"):
			o["open"] = time >= float(o["opens_at"])
	if nav != null:
		nav.refresh(time, obstacles, _nav_goals())

func _update_cannon(dt: float) -> void:
	if time < cannon_frozen_until:
		# Locked in ice: no traverse, no volley, and the charge does not bank.
		_fire_timer = maxf(_fire_timer, 0.0)
		return
	cannon_x = lerpf(cannon_x, cannon_target_x, minf(1.0, dt * 22.0))
	_fire_timer = maxf(_fire_timer - dt, -0.2)
	if not firing:
		_fire_timer = maxf(_fire_timer, 0.0)
		return
	var spec: Dictionary = Loadout.CANNONS[loadout["cannon"]]
	# A cannon may carry its own soldier; otherwise the equipped mob is fired.
	var mob: String = str(spec.get("mob", "")) if str(spec.get("mob", "")) != "" else str(loadout["mob"])
	var interval: float = float(spec["interval"]) * float(Loadout.MOBS[mob]["interval_mult"]) / float(loadout["fire_rate"])
	var t := UT.id_of(mob)
	var fever := fever_active()
	if fever:
		interval *= 0.6
	if mutator == "heavy_volley":
		interval /= 1.3
	var volleys := 0
	while _fire_timer <= 0.0 and volleys < 3:
		volleys += 1
		_fire_timer += interval
		var hw := LevelData.half_width(lane, CANNON_Z + 0.5) - 0.2
		for off in spec["streams"]:
			for n in VOLLEY:
				var jitter := (float((stats["fired"] * 37) % 11) / 11.0 - 0.5) * 0.34
				var side := (n - (VOLLEY - 1) * 0.5) * 0.31
				var ux := clampf(cannon_x + float(off) + side + jitter, -hw, hw)
				store.spawn(t, ux, CANNON_Z + 0.5, 1, 0, Store.F_HASTE if fever else 0)
				stats["fired"] += 1
				if spec.has("giant_every") and stats["fired"] % int(spec["giant_every"]) == 0:
					store.spawn(UT.GIANT, cannon_x, CANNON_Z + 0.7)
					_event(["giant", cannon_x])
			# A quicker cannon charges the champion quicker, but only by the
			# square root: doubling the fire rate must not double the champions.
			_champ_acc += maxf(0.35, 1.0 / sqrt(maxf(0.25, float(loadout["fire_rate"]))))
			var gain := int(_champ_acc)
			if gain > 0:
				_champ_acc -= float(gain)
				champion_charge = mini(champion_charge + gain, champion_cost())
		_event(["fire", cannon_x])

func _spawn_block(t: int, ux: float, uz: float, n: int, flags: int = 0) -> void:
	if t < 0 or n <= 0:
		return
	# Big assaults come as a wide front across the road.
	var room := int((LevelData.half_width(lane, uz) * 2.0 - 0.6) / 0.48)
	var per_row := 6 if n <= 40 else maxi(6, mini(room, 17))
	var agents := mini(n, 40 if n <= 40 else 170)
	var per := n / agents
	var rem := n % agents
	for k in agents:
		var col := k % per_row
		var row := k / per_row
		var ox := (col - (per_row - 1) * 0.5) * 0.48 + (row % 2) * 0.1
		var hw := LevelData.half_width(lane, uz) - 0.3
		if per_row > 6:
			ux = 0.0
		var z := uz + row * 0.48
		store.spawn(t, clampf(ux + ox, -hw, hw) + (LevelData.center(lane, z) if curved else 0.0), z, per + (1 if k < rem else 0), 0, flags)

func fever_active() -> bool:
	return time < fever_until

## Endless mode: waves keep growing until the base falls.
func _update_endless() -> void:
	if mode != "endless" or time < _endless_next:
		return
	endless_wave += 1
	_endless_next = time + maxf(4.0, 7.0 - endless_wave * 0.12)
	var w := endless_wave
	var hw := LevelData.half_width(lane, length - 3.0) - 1.0
	var x := hw * sin(w * 2.1)
	_spawn_block(UT.IMP, x, length - 4.0, 18 + w * 9)
	if w % 2 == 0:
		_spawn_block(UT.SPRINTER, -x, length * 0.55, 5 + w * 2)
	if w % 3 == 0:
		_spawn_block(UT.BRUTE, -x, length - 4.0, 2 + w / 2)
	if w % 4 == 0:
		_spawn_block(UT.BOMBER, x * 0.5, length - 6.0, 1 + w / 4)
	if w % 5 == 0:
		_spawn_block(UT.GOLEM, 0.0, length - 3.0, w / 5)
	if w % 7 == 0:
		_spawn_block(UT.SUMMONER, -x * 0.5, length - 2.0, 1)
	if w % 10 == 0:
		store.spawn(UT.WARLORD, 0.0, length - 2.0)
		_event(["boss_in"])
	_event(["wave", w])

func _update_spawners(dt: float) -> void:
	_update_endless()
	while waves.size() > 0 and time >= float(waves[0]["t"]):
		var w: Dictionary = waves.pop_front()
		if w.has("ambush"):
			_event(["ambush", float(w.get("x", 0.0)), float(w.get("z", length - 2.0))])
		_spawn_block(UT.id_of(str(w["type"])), float(w.get("x", 0.0)), float(w.get("z", length - 2.0)), int(w.get("count", 1)),
			Store.F_HASTE if w.get("charge", false) or w.get("flank", false) else 0)
		if w.has("charge"):
			_event(["charge"])
	if time < stun_until:
		return
	for t in towers:
		if t["destroyed"] or t["spawn"].is_empty() or int(store.logical[1]) > RED_FIELD_LIMIT:
			continue
		t["timer"] -= dt
		if t["timer"] <= 0.0:
			var sp: Dictionary = t["spawn"]
			t["timer"] += float(sp.get("interval", 2.0))
			# Escalation: long stalemates are not possible, pressure keeps rising.
			var rage := 1.0 + maxf(0.0, time - ESCALATE_AFTER) / ESCALATE_PERIOD
			var mid := LevelData.center(lane, t["z"] - 1.6) if curved else 0.0
			_spawn_block(UT.id_of(str(sp.get("type", "imp"))), t["x"] - mid, t["z"] - 1.6, int(round(int(sp.get("count", 4)) * rage)))

func _build_grids() -> void:
	_grid_blue.clear()
	_grid_red.clear()
	for i in Store.CAP_BLUE:
		if store.flags[i] & 1:
			_grid_blue.insert(i, store.x[i], store.z[i])
	for i in range(Store.CAP_BLUE, Store.CAPACITY):
		if store.flags[i] & 1:
			_grid_red.insert(i, store.x[i], store.z[i])

func _nearest_in(grid, ux: float, uz: float, radius: float) -> int:
	var c0: int = grid.col_of(ux - radius)
	var c1: int = grid.col_of(ux + radius)
	var r0: int = grid.row_of(uz - radius)
	var r1: int = grid.row_of(uz + radius)
	var best := -1
	var best_d := radius * radius
	var sx: PackedFloat32Array = store.x
	var sz: PackedFloat32Array = store.z
	var visited := 0
	var used: PackedInt32Array = grid.used
	var head: PackedInt32Array = grid.head
	var link: PackedInt32Array = grid.next
	var cols: int = grid.cols
	for r in range(r0, r1 + 1):
		if used[r] == 0:
			continue
		var base := r * cols
		for c in range(c0, c1 + 1):
			var j: int = head[base + c]
			while j >= 0:
				if store.flags[j] & 1:
					var dx := sx[j] - ux
					var dz := sz[j] - uz
					var d := dx * dx + dz * dz
					if d < best_d:
						best_d = d
						best = j
					visited += 1
					if visited > 48 and best >= 0:
						return best
				j = link[j]
	return best

## Per-tick lookup tables: they let most soldiers skip work that cannot apply
## to them. Every bound is wider than the exact test it guards, so the fight is
## identical to testing everything.
var _radius: Array[float] = []
var _big := PackedByteArray()
var _gate_depths := [[], []]
var _ob_from: Array[float] = []
var _ob_to: Array[float] = []
var _objective_from := 0.0
var _tower_from := 0.0

func _prepare_tick() -> void:
	if _radius.is_empty():
		for t in UT.COUNT:
			_radius.append(float(UT.TABLE[t][6]))
			_big.append(1 if UT.is_big(t) else 0)
	_gate_depths = [[], []]
	for g in gates:
		if not g["broken"]:
			_gate_depths[g["team"]].append(g["z"])
	_ob_from.clear()
	_ob_to.clear()
	for o in obstacles:
		# Largest soldier radius is well under 1.5.
		var reach := 1.5
		match o["kind"]:
			"wall", "spikes", "speed", "door", "barricade", "pit", "rift":
				reach += float(o.get("d", 1.4)) * 0.5
			"post":
				reach += float(o.get("r", 0.5))
			"rotor":
				reach += float(o.get("len", 1.5))
			"pipe":
				reach += 2.0
		_ob_from.append(float(o["z"]) - reach)
		_ob_to.append(float(o["z"]) + reach)
	_objective_from = INF
	_tower_from = INF
	for tw in towers:
		if not tw["destroyed"]:
			_objective_from = minf(_objective_from, float(tw["z"]) - TOWER_RADIUS - 1.5)
			_tower_from = minf(_tower_from, float(tw["z"]) - 5.0)
	for list: Array in [crates, turrets]:
		for c in list:
			if c["hp"] > 0.0:
				_objective_from = minf(_objective_from, float(c["z"]) - 2.3)

## The road centre sampled every quarter metre. Curved stages ask for it per
## soldier per tick, which used to walk the lane's segments over and over; the
## table is built once per battle and interpolated in O(1).
const CENTER_STEP := 0.25
var _center_tab := PackedFloat32Array()
var _center_n := 0

func _build_center_table(span: float) -> void:
	_center_n = int(ceil(span / CENTER_STEP)) + 2
	_center_tab.resize(_center_n)
	for k in _center_n:
		_center_tab[k] = LevelData.center(lane, float(k) * CENTER_STEP)

func center_at(z: float) -> float:
	if _center_n == 0:
		return LevelData.center(lane, z)
	var f: float = clampf(z / CENTER_STEP, 0.0, float(_center_n - 2))
	var k := int(f)
	var a := _center_tab[k]
	return a + (_center_tab[k + 1] - a) * (f - float(k))

func _gate_between(team: int, a: float, b: float) -> bool:
	var lo := minf(a, b)
	var hi := maxf(a, b)
	for z: float in _gate_depths[team]:
		if z >= lo and z <= hi:
			return true
	return false

func _update_units(dt: float) -> void:
	var half := tick % 2
	# Snapshot positions so both armies judge attack range from the same state.
	for i in Store.CAPACITY:
		store.px[i] = store.x[i]
		store.pz[i] = store.z[i]
	_pending_count = 0
	var front := 0.0
	var sum_x := 0.0
	var live := 0
	for i in Store.CAP_BLUE:
		if store.flags[i] & 1:
			sum_x += store.x[i]
			live += 1
			if store.z[i] > front:
				front = store.z[i]
	_blue_front = front
	_blue_cx = sum_x / maxf(1.0, float(live))
	_prepare_tick()
	var radii := _radius
	var big := _big
	for i in Store.CAPACITY:
		if (store.flags[i] & 1) == 0:
			continue
		var t: int = store.type[i]
		var row: Array = UT.TABLE[t]
		var team: int = row[1]
		var ux: float = store.x[i]
		var uz: float = store.z[i]
		if store.hurt[i] > 0.0:
			store.hurt[i] -= dt
		if store.cd[i] > 0.0:
			store.cd[i] -= dt
		var stunned := team == 1 and time < stun_until
		if store.flags[i] & Store.F_MARCH:
			if uz - _blue_front > WAKE_REACH and uz > 6.0 and store.hurt[i] <= 0.0:
				# Dormant legion: just creep, no searching or jostling.
				var creep: float = row[5] * MARCH_SPEED * (0.1 if stunned else 1.0)
				store.z[i] = uz - creep * dt
				if curved:
					store.x[i] = ux + center_at(store.z[i]) - center_at(uz)
				store.target[i] = -1
				continue
			store.flags[i] &= ~Store.F_MARCH
		var enemy_grid = _grid_red if team == 0 else _grid_blue
		var rng: float = row[7]
		var radius: float = row[6]
		var heavy := big[t] == 1
		if t == UT.SUMMONER and not stunned and uz < length - 0.5 and (tick + i) % int(SUMMON_INTERVAL * 30.0) == 0:
			_spawn_block(UT.IMP, ux - (center_at(uz) if curved else 0.0), uz - 0.8, 5 * store.count[i])
			_event(["summon", ux, uz])
		# --- target acquisition (staggered for performance)
		var tgt: int = store.target[i]
		if tgt >= 0 and ((store.flags[tgt] & 1) == 0 or UT.team_of(store.type[tgt]) == team):
			tgt = -1
		if (i + tick) % 6 == 0 or (tgt < 0 and (i + tick) % 3 == 0):
			var sense := maxf(SENSE, rng + 0.5) if team == 0 else maxf(3.2, rng + 0.5)
			tgt = _nearest_in(enemy_grid, ux, uz, sense)
		store.target[i] = tgt
		var vx := 0.0
		var vz := 1.0 if team == 0 else -1.0
		var fighting := false
		if tgt >= 0:
			var dx: float = store.px[tgt] - ux
			var dz: float = store.pz[tgt] - uz
			var d := sqrt(dx * dx + dz * dz)
			if d <= rng + float(UT.TABLE[store.type[tgt]][6]):
				fighting = true
				if store.cd[i] <= 0.0 and not stunned:
					_attack(i, tgt)
			elif d > 0.001:
				vx = dx / d
				vz = dz / d
		else:
			if nav != null:
				# Open battlefield: follow the flow field, so a fork is a real
				# choice and a dead end is really walked out of. The heading is
				# refreshed every few ticks, not every tick.
				if tick - _nav_at[i] >= 3:
					_nav_at[i] = tick
					var d: Vector2 = nav.dir(ux, uz, team)
					if d == Vector2.ZERO and team == 0:
						# Standing on the drop-off: close in on the nearest keep.
						var k := _nearest_tower(ux, uz)
						if k >= 0:
							var to := Vector2(float(towers[k]["x"]) - ux, float(towers[k]["z"]) - uz)
							d = to.normalized() if to.length() > 0.001 else Vector2.ZERO
					if d == Vector2.ZERO:
						var away: Vector2 = nav.nearest_open(ux, uz) - Vector2(ux, uz)
						d = away.normalized() if away.length() > 0.001 else Vector2(0.0, 1.0 if team == 0 else -1.0)
					_nav_vx[i] = d.x
					_nav_vz[i] = d.y
				vx = _nav_vx[i]
				vz = _nav_vz[i]
				if team == 0:
					vx += (fposmod(store.phase[i] * 3.17, 1.0) - 0.5) * 0.16
					var k := _nearest_tower(ux, uz) if uz > _tower_from else -1
					if k >= 0 and uz > float(towers[k]["z"]) - 5.0:
						var dx: float = towers[k]["x"] - ux
						var dz: float = towers[k]["z"] - uz
						if dx * dx + dz * dz < 16.0:
							# Close on the keep itself once the flow field has brought
							# the soldier this near: pressing it lands the blows.
							var d := maxf(0.001, sqrt(dx * dx + dz * dz))
							vx = dx / d
							vz = dz / d
				elif uz < 6.0:
					var dx := cannon_x * 0.6 - ux
					var dz := 0.0 - uz
					var d := maxf(0.001, sqrt(dx * dx + dz * dz))
					vx = dx / d
					vz = dz / d
		if store.flags[i] & Store.F_FIGHTING and not fighting:
			store.flags[i] &= ~Store.F_FIGHTING
		elif fighting:
			store.flags[i] |= Store.F_FIGHTING
		var speed: float = row[5]
		if store.flags[i] & Store.F_HASTE:
			speed *= 1.45
		if stunned:
			speed *= 0.15
		if team == 1 and time < storm_until:
			speed *= 0.55
		if team == 0 and time < blue_slow_until:
			speed *= 0.6
		if team == 0 and mutator == "swift_stream":
			speed *= 1.25
		if fighting:
			if nav != null:
				# Open ground: the front rank keeps shoving forward, so an army
				# can press through a line instead of locking horns with it.
				speed *= 0.3
				if _nav_at[i] >= 0:
					vx = _nav_vx[i]
					vz = _nav_vz[i]
			else:
				speed = 0.0
		var nx := ux + vx * speed * dt
		var nz := uz + vz * speed * dt
		# --- separation (half of the agents each tick)
		if i % 2 == half and not heavy:
			var own = _grid_blue if team == 0 else _grid_red
			var c: int = own.col_of(nx)
			var r: int = own.row_of(nz)
			var cols: int = own.cols
			var checked := 0
			var push_x := 0.0
			var push_z := 0.0
			var c_from := maxi(c - 1, 0)
			var c_to := mini(c + 2, cols)
			for rr in range(maxi(r - 1, 0), mini(r + 2, own.rows)):
				if checked >= 7:
					break
				if own.used[rr] == 0:
					continue
				for cc in range(c_from, c_to):
					var j: int = own.head[rr * cols + cc]
					while j >= 0 and checked < 7:
						if j != i:
							var dx: float = nx - store.x[j]
							var dz: float = nz - store.z[j]
							var d2 := dx * dx + dz * dz
							var md: float = radius + radii[store.type[j]]
							if d2 < md * md:
								checked += 1
								if d2 > 0.0001:
									var d := sqrt(d2)
									var f := (md - d) / d * 0.5
									push_x += dx * f
									push_z += dz * f * 0.4
								else:
									push_x += 0.05 if i % 4 < 2 else -0.05
						j = own.next[j]
			nx += clampf(push_x, -0.12, 0.12)
			nz += clampf(push_z, -0.06, 0.06)
		# --- obstacles
		for k in obstacles.size():
			if nz < _ob_from[k] or nz > _ob_to[k]:
				continue
			var o: Dictionary = obstacles[k]
			match o["kind"]:
				"barricade":
					if team == 0 and not o["open"] and absf(nx - o["x"]) < float(o["w"]) * 0.5 + radius \
							and absf(nz - o["z"]) < float(o.get("d", 0.6)) * 0.5 + radius:
						_hit_barricade(i, t, o)
						nz = minf(nz, float(o["z"]) - float(o.get("d", 0.6)) * 0.5 - radius)
						if (store.flags[i] & 1) == 0:
							break
				"wall", "door", "pit", "rift":
					if o["open"]:
						continue
					var hw: float = float(o.get("w", 1.0)) * 0.5 + radius
					var hd: float = float(o.get("d", 0.6)) * 0.5 + radius
					var ox: float = nx - o["x"]
					var oz: float = nz - o["z"]
					if absf(ox) < hw and absf(oz) < hd:
						var pen_x := hw - absf(ox)
						var pen_z := hd - absf(oz)
						if pen_x < pen_z:
							nx = o["x"] + (hw if ox >= 0.0 else -hw)
						else:
							nz = o["z"] + (hd if oz >= 0.0 else -hd)
							var side := 1.0 if ox >= 0.0 else -1.0
							var lhw := LevelData.half_width(lane, nz)
							var lmid := center_at(nz) if curved else 0.0
							# Don't slide into the lane edge: go the other way.
							if absf(o["x"] + side * hw - lmid) > lhw - radius:
								side = -side
							nx += side * speed * dt
				"post":
					var pr: float = float(o.get("r", 0.5)) + radius
					var ox: float = nx - o["x"]
					var oz: float = nz - o["z"]
					var d2 := ox * ox + oz * oz
					if d2 < pr * pr:
						var d := maxf(0.001, sqrt(d2))
						if d2 < 0.0004:
							ox = 0.02 if i % 2 == 0 else -0.02
							d = 0.02
						nx = o["x"] + ox / d * pr
						nz = o["z"] + oz / d * pr
						nx += (0.6 if ox >= 0.0 else -0.6) * speed * dt
				"rotor":
					var L: float = float(o.get("len", 1.5))
					var arms := int(o.get("arms", 2))
					var ox: float = nx - o["x"]
					var oz: float = nz - o["z"]
					if ox * ox + oz * oz < (L + radius) * (L + radius):
						for a in arms:
							var ang: float = o["angle"] + a * PI / arms
							var ax := cos(ang)
							var az := sin(ang)
							var along := clampf(ox * ax + oz * az, -L, L)
							var cx := ox - along * ax
							var cz := oz - along * az
							var cd2 := cx * cx + cz * cz
							var th := 0.14 + radius
							if cd2 < th * th:
								if o.get("lethal", false) and not UT.is_big(t):
									_damage(i, 50.0)
								else:
									var cdl := maxf(0.001, sqrt(cd2))
									var sgn := 1.0 if cd2 > 0.00001 else 0.0
									nx += (cx / cdl if sgn > 0.0 else -az) * (th - cdl)
									nz += (cz / cdl if sgn > 0.0 else ax) * (th - cdl)
				"spikes":
					if absf(nx - o["x"]) < float(o.get("w", 1.0)) * 0.5 and absf(nz - o["z"]) < float(o.get("d", 1.0)) * 0.5:
						_damage(i, float(o.get("dps", 3.0)) * dt)
				"pipe":
					# Magic pipe: swallowed at the mouth, spat out deep in enemy land.
					if team == 0 and not UT.is_big(t) and uz < o["z"] and nz >= o["z"] \
							and absf(nx - o["x"]) < float(o.get("w", 1.4)) * 0.5:
						nx = float(o["to_x"]) + (fposmod(store.phase[i], 1.0) - 0.5) * 0.9
						nz = float(o["to_z"])
						uz = nz
						ux = nx
						store.px[i] = nx
						store.pz[i] = nz
						# The crystal arc is worth the gates it skips: the soldier
						# comes out tripled and sprinting.
						store.flags[i] |= Store.F_HASTE
						store.spawn(t, nx + 0.3, nz - 0.3, store.count[i] * 2, store.gates[i], Store.F_HASTE)
						_event(["pipe", o["x"], o["z"], o["to_x"], o["to_z"]])
				"speed":
					if absf(nx - o["x"]) < float(o.get("w", 1.5)) * 0.5 and absf(nz - o["z"]) < float(o.get("d", 1.2)) * 0.5:
						if team == 0:
							store.flags[i] |= Store.F_HASTE
		if (store.flags[i] & 1) == 0:
			continue
		if nav != null and not nav.walkable_at(nx, nz):
			# Separation, a hazard or a wall between it and its target pushed
			# the soldier into solid ground. Keep the half of the step that is
			# still on the map; if it is already inside, step out.
			if not nav.walkable_at(ux, uz):
				var free: Vector2 = nav.nearest_open(ux, uz)
				nx = free.x
				nz = free.y
			elif nav.walkable_at(ux, nz):
				nx = ux
			elif nav.walkable_at(nx, uz):
				nz = uz
			else:
				nx = ux
				nz = uz
			_nav_at[i] = -4 # wedged: ask the field again next tick
		var lhw2 := LevelData.half_width(lane, nz) - radius
		if curved:
			var mid := LevelData.center(lane, nz)
			nx = clampf(nx + mid - LevelData.center(lane, uz), mid - lhw2, mid + lhw2)
		else:
			nx = clampf(nx, -lhw2, lhw2)
		nz = clampf(nz, 0.0, length + 0.5)
		store.x[i] = nx
		store.z[i] = nz
		# --- gates
		if not heavy and nz != uz and _gate_between(team, uz, nz):
			_cross_gates(i, team, ux, uz, nx, nz)
			if (store.flags[i] & 1) == 0:
				continue
		# --- objectives
		if team == 0:
			if nz >= _objective_from:
				_hit_objectives(i, t)
		elif nz <= BASE_LINE:
			_hit_base(i, t)
	_resolve_attacks()
	_resolve_blasts()

## Segment test between previous and new depth, so fast units can never skip a
## gate; the per-agent bit mask guarantees each gate applies only once.
func _cross_gates(i: int, team: int, ux: float, uz: float, nx: float, nz: float) -> void:
	for g in gates:
		if g["team"] != team or g["broken"]:
			continue
		var gz: float = g["z"]
		var crossed := (uz < gz and nz >= gz) if team == 0 else (uz > gz and nz <= gz)
		if not crossed:
			continue
		var f := (gz - uz) / (nz - uz)
		var cx := lerpf(ux, nx, f)
		if absf(cx - g["x"]) > g["half_w"]:
			continue
		var bit: int = 1 << int(g["id"])
		if store.gates[i] & bit:
			continue
		store.gates[i] |= bit
		var before: int = store.logical[team]
		var n: int = store.count[i]
		GateEffects.apply(g, store, i, time)
		stats["gate_passes"] += n
		if team == 0 and not fever_active() and not GateEffects.is_negative(g["effects"]):
			fever_meter += int(round(float(n) * float(loadout.get("passive_fever", 1.0))))
			if fever_meter >= FEVER_COST:
				fever_meter = 0
				fever_until = time + FEVER_TIME
				_event(["fever"])
		_event(["gate", g["id"], store.logical[team] - before, cx, gz])
		if (store.flags[i] & 1) == 0:
			return

## Attacks are queued during movement and resolved together, so neither army
## gets a first-strike advantage from its position in the pool.
func _attack(i: int, tgt: int) -> void:
	var t: int = store.type[i]
	var row: Array = UT.TABLE[t]
	store.cd[i] = row[4]
	var dmg: float = row[3] * mini(store.count[i], 3)
	if row[1] == 0:
		dmg *= float(loadout["mob_power"]) if not UT.is_champion(t) else float(loadout["champ_power"])
		# A road bargain for firepower applies to the whole army from now on.
		dmg *= fork_power_mult
		# Champion crits ride a hash of tick and slot: wild at the
		# cannon, perfectly reproducible fight to fight.
		if UT.is_champion(t) and (tick * 31 + i * 17) % 9 == 0:
			dmg *= 1.8
			_event(["crit", store.x[i], store.z[i]])
	if store.flags[i] & Store.F_FIRE:
		dmg *= 2.0
	if UT.is_ranged(t):
		_event(["shot", store.x[i], store.z[i], store.x[tgt], store.z[tgt], row[1]])
	_pending_target[_pending_count] = tgt
	_pending_damage[_pending_count] = dmg
	_pending_type[_pending_count] = t
	_pending_x[_pending_count] = store.x[i]
	_pending_z[_pending_count] = store.z[i]
	_pending_count += 1

func _resolve_attacks() -> void:
	for k in _pending_count:
		var tgt: int = _pending_target[k]
		var t: int = _pending_type[k]
		var row: Array = UT.TABLE[t]
		if UT.is_shielded(store.type[tgt]):
			# The shield is a wall only the way it faces: a blow from the front
			# (the army always comes from the low z) lands on the boards, a blow
			# from the flank or from behind is a blow on a man.
			var side: float = absf(_pending_x[k] - store.x[tgt])
			var front: bool = _pending_z[k] < store.z[tgt] - 0.35
			if front and side < 0.55:
				_pending_damage[k] *= 0.45
				_event(["shield_block", store.x[tgt], store.z[tgt]])
		var cleave: float = row[9]
		if cleave > 0.0:
			var cx: float = store.x[tgt]
			var cz: float = store.z[tgt]
			_splash(1 - int(row[1]), cx, cz, cleave, _pending_damage[k], int(row[10]))
			if UT.is_big(t):
				_event(["smash", cx, cz, row[1]])
		else:
			_damage(tgt, _pending_damage[k])

func _splash(team: int, cx: float, cz: float, radius: float, dmg: float, max_targets: int) -> void:
	var grid = _grid_blue if team == 0 else _grid_red
	var hits := 0
	var r2 := radius * radius
	for r in range(grid.row_of(cz - radius), grid.row_of(cz + radius) + 1):
		for c in range(grid.col_of(cx - radius), grid.col_of(cx + radius) + 1):
			var j: int = grid.head[r * grid.cols + c]
			while j >= 0:
				var nxt: int = grid.next[j]
				if store.flags[j] & 1:
					var dx: float = store.x[j] - cx
					var dz: float = store.z[j] - cz
					if dx * dx + dz * dz <= r2:
						_damage(j, dmg)
						hits += 1
						if hits >= max_targets:
							return
				j = nxt

func _blast(cx: float, cz: float, radius: float, dmg: float) -> void:
	# The red grid holds every live enemy, so a blast visits only the cells it
	# can reach instead of the whole enemy half of the pool.
	var grid = _grid_red
	var r2 := radius * radius
	for r in range(grid.row_of(cz - radius), grid.row_of(cz + radius) + 1):
		var base: int = r * grid.cols
		for c in range(grid.col_of(cx - radius), grid.col_of(cx + radius) + 1):
			var j: int = grid.head[base + c]
			while j >= 0:
				var nxt: int = grid.next[j]
				var dx: float = store.x[j] - cx
				var dz: float = store.z[j] - cz
				if dx * dx + dz * dz <= r2:
					var n: int = store.count[j]
					for k in mini(n, 8):
						_damage(j, dmg)
				j = nxt

func _damage(i: int, amount: float) -> void:
	if (store.flags[i] & 1) == 0:
		return
	var team := UT.team_of(store.type[i])
	if team == 0:
		# Toughness: of every `mob_hp` blows one lands. Scaling the damage instead
		# did nothing past the first level, since a soldier has a single point.
		var tough := float(loadout["mob_hp"])
		if tough > 1.0 and not UT.is_champion(store.type[i]):
			_tough_debt += 1.0 / tough
			if _tough_debt < 1.0:
				store.hurt[i] = 0.18
				return
			_tough_debt -= 1.0
	else:
		amount /= enemy_power
		if _shield_was and store.type[i] == UT.WARLORD and boss_shielded():
			amount *= 0.12
		elif store.type[i] == UT.WARLORD and boss_kind == "guardian" and time >= boss_exposed_until:
			# The rock guardian sheds blows off its shell; only the open moment
			# after its own blow (handled below) hurts it properly.
			amount *= 0.55
		elif store.type[i] == UT.WARLORD and time < boss_exposed_until:
			amount *= float(BOSS_WEAK.get(boss_kind, BOSS_WEAK_BONUS))
	var x_pos: float = store.x[i]
	var z_pos: float = store.z[i]
	var t: int = store.type[i]
	if team == 0 and UT.is_champion(t) and t == _eq_champ_id:
		amount *= float(loadout.get("passive_taken", 1.0))
	var killed: int = store.damage(i, amount)
	if killed > 0:
		if team == 1:
			stats["kills"] += killed
			streak += killed
			stats["streak"] = maxi(int(stats["streak"]), streak)
			if streak in [25, 50, 100, 200]:
				stats["gold"] += 15
				_event(["streak", streak, x_pos, z_pos])
			if time < loot_until:
				stats["loot"] += killed * loot_mult
			ult_charge = mini(ult_charge + int(round(float(killed) * float(loadout.get("passive_ult", 1.0)))), ult_cost())
			if t == UT.WARLORD and (store.flags[i] & 1) == 0:
				stats["bosses"] += 1
				_event(["boss_down", x_pos, z_pos])
		else:
			stats["losses"] += killed
			streak = 0
		_event(["die", x_pos, z_pos, team, t])
		if t == UT.BOMBER:
			_blasts.append(Vector2(x_pos, z_pos))
		elif t == UT.SPLITTER:
			# It comes apart: two half-creatures, thrown left and right. They are
			# sprinters rather than splitters again, or a squad would never die.
			var half: int = maxi(1, (killed + 1) / 2)
			store.spawn(UT.SPRINTER, clampf(x_pos - 0.35, -3.4, 3.4), z_pos, half)
			store.spawn(UT.SPRINTER, clampf(x_pos + 0.35, -3.4, 3.4), z_pos, half)
			_event(["split", x_pos, z_pos])

## The totem is a stationary idol: every half second it mends the enemy line
## around it, so it has to be shot out of the crowd rather than walked past.
func _update_totems(dt: float) -> void:
	if _totem_at > time:
		return
	_totem_at = time + 0.5
	var rng := store.team_range(1)
	for i in range(rng.x, rng.y):
		if (store.flags[i] & 1) == 0 or store.type[i] != UT.TOTEM:
			continue
		var radius := 3.2
		for j in range(rng.x, rng.y):
			if (store.flags[j] & 1) == 0 or j == i:
				continue
			var dx: float = store.x[j] - store.x[i]
			var dz: float = store.z[j] - store.z[i]
			if dx * dx + dz * dz > radius * radius:
				continue
			var row: Array = UT.TABLE[store.type[j]]
			store.hp[j] = minf(float(row[2]) * store.count[j], store.hp[j] + 1.4 * 0.5)

func _resolve_blasts() -> void:
	while not _blasts.is_empty():
		var p: Vector2 = _blasts.pop_back()
		_event(["blast", p.x, p.y])
		_splash(0, p.x, p.y, BLAST_RADIUS, BLAST_DAMAGE, 14)

func _nearest_tower(ux: float, uz: float) -> int:
	var best := -1
	var bd := INF
	for k in towers.size():
		var t: Dictionary = towers[k]
		if t["destroyed"]:
			continue
		var d := absf(t["x"] - ux) + absf(t["z"] - uz)
		if d < bd:
			bd = d
			best = k
	return best

## Called whenever a keep loses health: the first time it drops under 15 % the
## loot window opens for LOOT_TIME seconds.
func _crack_check(k: int) -> void:
	if _looted.has(k):
		return
	var t: Dictionary = towers[k]
	if float(t["hp"]) > float(t["max_hp"]) * 0.15:
		return
	_looted[k] = true
	loot_mult = mini(3, loot_mult + 1)
	loot_until = maxf(loot_until, time + LOOT_TIME)
	_event(["loot", loot_until - time, loot_mult])

func loot_left() -> float:
	return maxf(0.0, loot_until - time)

func _hit_tower(k: int, dmg: float) -> void:
	var t: Dictionary = towers[k]
	if t["destroyed"]:
		return
	t["hp"] = maxf(0.0, t["hp"] - dmg)
	_crack_check(k)
	_event(["tower_hit", k, dmg])
	if t["hp"] <= 0.0:
		t["destroyed"] = true
		stats["towers"] += 1
		_event(["tower_down", k, t["x"], t["z"]])

func _hit_objectives(i: int, t: int) -> void:
	var ux: float = store.x[i]
	var uz: float = store.z[i]
	var row: Array = UT.TABLE[t]
	for k in towers.size():
		var tw: Dictionary = towers[k]
		if tw["destroyed"]:
			continue
		var dx: float = tw["x"] - ux
		var dz: float = tw["z"] - uz
		var reach: float = TOWER_RADIUS + float(row[6])
		if dx * dx + dz * dz <= reach * reach:
			var dmg: float = row[8] * float(loadout["mob_power"])
			if UT.is_champion(t):
				if store.cd[i] <= 0.0:
					store.cd[i] = row[4]
					_hit_tower(k, dmg * 0.4 * float(loadout["champ_power"]) * (float(loadout.get("spec_tower", 1.0)) * float(loadout.get("passive_tower", 1.0)) if t == _eq_champ_id else 1.0))
					store.damage(i, float(row[2]) * 0.06)
			else:
				var n: int = store.count[i]
				if mode == "bonus":
					bonus_score += n
				_hit_tower(k, dmg * n)
				store.remove(i, n)
			return
	for k in crates.size():
		var c: Dictionary = crates[k]
		if c["hp"] <= 0.0:
			continue
		var cx: float = c["x"] - ux
		var cz: float = c["z"] - uz
		if absf(cx) <= 1.05 + float(row[6]) and absf(cz) <= 0.75 + float(row[6]):
			if UT.is_champion(t):
				if store.cd[i] <= 0.0:
					store.cd[i] = row[4]
					_hit_crate(k, row[3] * 4.0)
			else:
				var used := mini(store.count[i], int(ceil(c["hp"] / row[3])))
				store.remove(i, used)
				_hit_crate(k, row[3] * used)
			return
	for tr in turrets:
		if tr["hp"] <= 0.0:
			continue
		var dx: float = tr["x"] - ux
		var dz: float = tr["z"] - uz
		if dx * dx + dz * dz <= pow(0.6 + float(row[6]), 2):
			if UT.is_champion(t):
				if store.cd[i] <= 0.0:
					store.cd[i] = row[4]
					tr["hp"] = maxf(0.0, tr["hp"] - row[3] * 3.0)
			else:
				var n := mini(store.count[i], int(ceil(tr["hp"] / row[3])))
				tr["hp"] = maxf(0.0, tr["hp"] - row[3] * n)
				store.remove(i, n)
			if tr["hp"] <= 0.0:
				_event(["turret_down", tr["x"], tr["z"]])
			return

func _hit_crate(k: int, dmg: float) -> void:
	var c: Dictionary = crates[k]
	c["hp"] = maxf(0.0, c["hp"] - dmg)
	if c["hp"] > 0.0:
		return
	var value: int = c["value"]
	match c["reward"]:
		"soldiers":
			var t := UT.id_of(str(loadout["mob"]))
			_spawn_block(t, c["x"] - (LevelData.center(lane, c["z"]) if curved else 0.0), c["z"] + 0.3, value)
		"charge":
			champion_charge = champion_cost()
			ult_charge = ult_cost()
		"heal":
			player_hp = minf(player_max_hp, player_hp + value)
		"fever":
			fever_until = time + FEVER_TIME
			_event(["fever"])
		"rescue":
			# A trapped squad breaks out of the cage and joins the march:
			# guardians hold the front it frees, and the base is patched up.
			_spawn_block(UT.GUARDIAN, c["x"] - (LevelData.center(lane, c["z"]) if curved else 0.0), c["z"] + 0.3, maxi(6, value))
			player_hp = minf(player_max_hp, player_hp + 5.0)
			_event(["rescue", c["x"], c["z"]])
	_event(["crate", k, c["x"], c["z"], c["reward"], value])

func _hit_base(i: int, t: int) -> void:
	var row: Array = UT.TABLE[t]
	var dmg: float = row[8]
	if t == UT.BOMBER:
		_event(["blast", store.x[i], store.z[i]])
	if t == UT.WARLORD:
		if store.cd[i] <= 0.0:
			store.cd[i] = 1.0
			player_hp -= dmg
			_event(["base_hit", dmg])
	else:
		var n: int = store.count[i]
		player_hp -= dmg * n
		store.remove(i, n)
		_event(["base_hit", dmg * n])
	player_hp = maxf(0.0, player_hp)

func _update_turrets(dt: float) -> void:
	if time < stun_until:
		return
	for tr in turrets:
		if tr["hp"] <= 0.0:
			continue
		tr["timer"] -= dt
		if tr["timer"] > 0.0:
			continue
		var j := _nearest_in(_grid_blue, tr["x"], tr["z"], tr["range"])
		if j < 0:
			tr["timer"] = 0.1
			continue
		tr["timer"] = tr["interval"]
		_event(["shot", tr["x"], tr["z"], store.x[j], store.z[j], 1])
		if tr["splash"] > 0.0:
			_splash(0, store.x[j], store.z[j], tr["splash"], 2.0, 6)
		else:
			_damage(j, 2.0)

func _densest_red() -> Vector2:
	var best := Vector2(0.0, length * 0.6)
	var best_n := 0
	var rng := store.team_range(1)
	for j in range(rng.x, rng.y, 3):
		if (store.flags[j] & 1) == 0:
			continue
		var n := 0
		for k in range(rng.x, rng.y, 2):
			if (store.flags[k] & 1) and absf(store.x[k] - store.x[j]) < 2.0 and absf(store.z[k] - store.z[j]) < 2.0:
				n += store.count[k]
		if store.type[j] == UT.WARLORD:
			n += 40
		if n > best_n:
			best_n = n
			best = Vector2(store.x[j], store.z[j])
	return best

func boss_shielded() -> bool:
	for t in towers:
		if t["totem"] and not t["destroyed"]:
			return true
	return false

## Seconds left to hold the line in a survival stage (0 otherwise).
func survive_left() -> float:
	return maxf(0.0, float(level.get("survive", 0.0)) - time)

func _hit_barricade(i: int, t: int, o: Dictionary) -> void:
	var row: Array = UT.TABLE[t]
	if UT.is_champion(t) or UT.is_big(t):
		if store.cd[i] > 0.0:
			return
		store.cd[i] = row[4]
		o["hp"] -= float(row[3]) * 4.0
	else:
		var per := float(row[3]) * float(loadout["mob_power"])
		var used := mini(store.count[i], int(ceil(o["hp"] / per)))
		store.remove(i, used)
		o["hp"] -= per * used
	if o["hp"] <= 0.0:
		o["hp"] = 0.0
		o["open"] = true
		_event(["barricade_down", o["x"], o["z"]])

func towers_alive() -> int:
	var n := 0
	for t in towers:
		if not t["destroyed"]:
			n += 1
	return n

func boss_alive() -> bool:
	return boss_required and boss_index >= 0 and (store.flags[boss_index] & 1) != 0 and store.type[boss_index] == UT.WARLORD

func _check_end() -> void:
	if mode == "bonus":
		if time >= float(level.get("duration", 30.0)) or towers_alive() == 0:
			_finish("win")
		return
	if _shield_was and not boss_shielded():
		_shield_was = false
		if boss_alive():
			_event(["shield_down", store.x[boss_index], store.z[boss_index]])
	if player_hp <= 0.0:
		_finish("lose")
	elif level.has("survive") and survive_left() <= 0.0:
		_finish("win")
	elif mode == "endless":
		return
	elif towers_alive() == 0 and not boss_alive():
		_finish("win")

func _finish(r: String) -> void:
	result = r
	firing = false
	_event(["end", r])

## 0..3 stars based on remaining base health.
func stars() -> int:
	if result != "win":
		return 0
	if mode == "bonus":
		return 3 if bonus_score >= 250 else (2 if bonus_score >= 120 else 1)
	var f := player_hp / player_max_hp
	return 3 if f >= 0.8 else (2 if f >= 0.45 else 1)
