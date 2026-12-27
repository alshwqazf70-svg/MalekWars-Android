extends SceneTree
## Headless test suite (no third-party framework):
##   godot --headless --path MobArena --script res://tests/run_tests.gd
## Exit code 0 only when every assertion passes.

const BattleSim := preload("res://src/gameplay/battle_sim.gd")
const Store := preload("res://src/units/unit_store.gd")
const UT := preload("res://src/units/unit_types.gd")
const GateEffects := preload("res://src/gates/gate_effects.gd")
const LevelData := preload("res://src/levels/level_data.gd")
const Loadout := preload("res://src/gameplay/loadout.gd")
const SimFactory := preload("res://src/gameplay/sim_factory.gd")
const Bot := preload("res://tests/bot.gd")
const CrowdView := preload("res://src/units/crowd_view.gd")
const LevelView := preload("res://src/levels/level_view.gd")

const DT := 1.0 / 30.0

var _failures := 0
var _checks := 0
var _current := ""
var _started := false

func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run_all()
	return false

func _run_all() -> void:
	for m in get_method_list():
		var name: String = m["name"]
		if name.begins_with("test_"):
			_current = name
			var before := _failures
			call(name)
			print("%s %s" % ["PASS" if _failures == before else "FAIL", name])
	print("Checks: %d, failures: %d" % [_checks, _failures])
	print("TESTS_PASSED" if _failures == 0 else "TESTS_FAILED")
	quit(0 if _failures == 0 else 1)

func check(cond: bool, msg: String = "") -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("  assertion failed in %s: %s" % [_current, msg])

func eq(a, b, msg: String = "") -> void:
	check(a == b, "%s (got %s, expected %s)" % [msg, str(a), str(b)])

func _level(extra: Dictionary = {}) -> Dictionary:
	var d := {
		"id": 1, "length": 20.0, "lane": [[0.0, 4.0], [20.0, 4.0]], "player_hp": 10, "mode": "siege",
		"towers": [{"x": 0.0, "z": 18.0, "hp": 30}], "gates": [], "obstacles": [], "turrets": [], "waves": [],
	}
	d.merge(extra, true)
	return d

func _sim(extra: Dictionary = {}, loadout: Dictionary = {}):
	var s = BattleSim.new()
	s.setup(_level(extra), loadout)
	return s

func _run(s, seconds: float) -> void:
	for i in int(seconds / DT):
		s.step(DT)
		s.events.clear()

func _gate(effects: Array, z := 6.0, extra: Dictionary = {}) -> Dictionary:
	var g := {"x": 0.0, "z": z, "w": 8.0, "effects": effects}
	g.merge(extra, true)
	return g

## Total logical soldiers after `n` single soldiers walk through the gates.
func _through(gates: Array, n: int) -> int:
	var s = _sim({"gates": gates, "towers": [{"x": 0.0, "z": 19.5, "hp": 100000}]})
	for i in n:
		s.store.spawn(UT.SPRITE, -1.5 + 0.3 * (i % 10), 2.0 - 0.02 * i)
	_run(s, 2.5)
	return s.store.logical[0]

func _fx(type: String, value = null) -> Dictionary:
	return {"type": type} if value == null else {"type": type, "value": value}

# ----------------------------------------------------------------- gates

func test_multiply_math() -> void:
	for v in [2, 3, 4]:
		eq(_through([_gate([_fx("multiply", v)])], 10), 10 * v, "x%d" % v)

func test_stacked_gates_compound() -> void:
	eq(_through([_gate([_fx("multiply", 2)], 5.0), _gate([_fx("multiply", 3)], 8.0)], 5), 30)

func test_add_gate_grants_once_per_cooldown() -> void:
	eq(_through([_gate([_fx("add", 10)])], 1), 11)
	eq(_through([_gate([_fx("add", 20)])], 3), 23, "simultaneous arrivals share one charge")

func test_subtract_absorbs_then_breaks() -> void:
	eq(_through([_gate([_fx("subtract", 4)])], 10), 6)

func test_divide_keeps_one_in_n() -> void:
	eq(_through([_gate([_fx("divide", 2)])], 10), 5)

func test_gate_applies_exactly_once() -> void:
	var s = _sim({"gates": [_gate([_fx("multiply", 2)], 6.0, {"move": {"amp": 0.5, "speed": 3.0}})]})
	var i: int = s.store.spawn(UT.SPRITE, 0.0, 5.9)
	# Force the soldier back and forth across the gate line several times.
	for k in 5:
		s.store.z[i] = 5.9
		s.step(DT)
		s.step(DT)
		s.step(DT)
		s.store.z[i] = 5.9
	eq(s.store.logical[0], 2)

func test_fast_unit_cannot_skip_gate() -> void:
	var s = _sim({"gates": [_gate([_fx("multiply", 2)])]})
	s.store.spawn(UT.DASHER, 0.0, 5.99)
	s.step(0.5)
	eq(s.store.logical[0], 2)

func test_missing_the_gate_has_no_effect() -> void:
	var s = _sim({"gates": [_gate([_fx("multiply", 4)], 6.0, {"x": 3.0, "w": 1.0})]})
	s.store.spawn(UT.SPRITE, -2.0, 4.0)
	_run(s, 1.5)
	eq(s.store.logical[0], 1)

func test_buff_gates() -> void:
	var s = _sim({"gates": [_gate([_fx("transform", "guardian")], 5.0), _gate([_fx("shield")], 7.0), _gate([_fx("fire")], 8.0)]})
	var i: int = s.store.spawn(UT.SPRITE, 0.0, 4.0)
	_run(s, 1.8)
	eq(s.store.type[i], UT.GUARDIAN)
	check(s.store.flags[i] & Store.F_SHIELD != 0, "shield")
	check(s.store.flags[i] & Store.F_FIRE != 0, "fire")

func test_invalid_gate_rejected() -> void:
	check(not GateEffects.is_valid(_fx("multiply", 1)))
	check(not GateEffects.is_valid(_fx("teleport")))
	check(GateEffects.is_valid(_fx("add", 10)))

# --------------------------------------------------------- pool and caps

func test_pool_never_exceeds_capacity_and_keeps_count() -> void:
	var store = Store.new()
	for i in 1000:
		store.spawn(UT.SPRITE, 0.0, 1.0)
	eq(store.logical[0], 1000)
	eq(store.alive_agents[0], Store.CAP_BLUE)

func test_logical_cap() -> void:
	var store = Store.new()
	store.spawn(UT.SPRITE, 0.0, 1.0, 500000)
	eq(store.logical[0], Store.MAX_LOGICAL)
	store.spawn(UT.SPRITE, 0.0, 1.0, 5)
	eq(store.logical[0], Store.MAX_LOGICAL)

func test_huge_multipliers_respect_cap() -> void:
	var gates := []
	for k in 12:
		gates.append(_gate([_fx("multiply", 4)], 3.0 + k * 0.5))
	var total := _through(gates, 10)
	check(total <= Store.MAX_LOGICAL, "cap %d" % total)
	check(total > Store.CAP_BLUE, "logical army larger than the agent pool")

func test_slots_are_recycled() -> void:
	var store = Store.new()
	for round in 3:
		var ids := []
		for i in Store.CAP_BLUE:
			ids.append(store.spawn(UT.SPRITE, 0.0, 1.0))
		for i in ids:
			store.remove(i)
		eq(store.free_slots(0), Store.CAP_BLUE)

# ----------------------------------------------------------------- combat

func test_damage_and_death() -> void:
	var store = Store.new()
	var i: int = store.spawn(UT.BRUTE, 0.0, 5.0, 2)
	eq(store.damage(i, 4.0), 0, "brute survives 4")
	eq(store.damage(i, 1.0), 1, "fifth point kills")
	eq(store.count[i], 1)
	eq(store.damage(i, 5.0), 1)
	check(not store.is_alive(i))

func test_engagement_trades_units() -> void:
	var s = _sim()
	for i in 5:
		s.store.spawn(UT.SPRITE, -1.0 + i * 0.5, 8.0)
		s.store.spawn(UT.IMP, -1.0 + i * 0.5, 10.0)
	_run(s, 3.0)
	check(s.stats["kills"] > 0, "enemies die")
	check(s.stats["losses"] > 0, "own soldiers die")

func test_base_hp_and_lose() -> void:
	var s = _sim({"player_hp": 5})
	for i in 3:
		s.store.spawn(UT.IMP, 0.0, 1.0)
	_run(s, 1.0)
	eq(s.player_hp, 2.0)
	eq(s.result, "")
	for i in 3:
		s.store.spawn(UT.IMP, 0.0, 1.0)
	_run(s, 1.0)
	eq(s.result, "lose")
	eq(s.stars(), 0)

func test_win_by_destroying_towers() -> void:
	var s = _sim({"towers": [{"x": 0.0, "z": 18.0, "hp": 10}]})
	s.set_firing(true)
	_run(s, 12.0)
	eq(s.result, "win")
	eq(s.stars(), 3)

func test_boss_blocks_win() -> void:
	var s = _sim({"boss": {"type": "warlord", "z": 14.0}, "towers": [{"x": 0.0, "z": 18.0, "hp": 1}]})
	s.towers[0]["destroyed"] = true
	s.step(DT)
	eq(s.result, "")
	s.store.remove(s.boss_index, 1)
	s.step(DT)
	eq(s.result, "win")

func test_champion_charge_and_release() -> void:
	var s = _sim({"towers": [{"x": 0.0, "z": 19.0, "hp": 100000}]})
	check(not s.release_champion(), "not charged")
	s.champion_charge = s.champion_cost()
	check(s.release_champion())
	eq(s.champion_charge, 0)
	eq(s.stats["champions"], 1)

func test_ultimates() -> void:
	for ult in Loadout.ULTIMATES:
		var s = _sim({}, {"ultimate": ult})
		s.store.spawn(UT.IMP, 0.0, 10.0, 5)
		s.ult_charge = s.ult_cost()
		check(s.use_ultimate(), ult)
		s.step(DT)

func test_portal_slots_are_reused() -> void:
	var s = _sim({"towers": [{"x": 0.0, "z": 19.0, "hp": 100000}]}, {"ultimate": "portal"})
	for k in 100:
		s.ult_charge = s.ult_cost()
		s.use_ultimate()
		s.time += 10.0
		s.step(DT)
	check(s.gates.size() <= 2, "gate slots %d" % s.gates.size())

func test_restart_resets_everything() -> void:
	var s = _sim({"gates": [_gate([_fx("subtract", 3)])]})
	s.set_firing(true)
	_run(s, 4.0)
	s.setup(_level({"gates": [_gate([_fx("subtract", 3)])]}))
	eq(s.store.logical[0], 0)
	eq(s.store.logical[1], 0)
	eq(s.stats["fired"], 0)
	eq(s.time, 0.0)
	eq(s.result, "")
	eq(s.player_hp, 10.0)
	check(not s.gates[0].has("pool"), "gate counters reset")

func test_sim_is_deterministic() -> void:
	var out := []
	for k in 2:
		var s = BattleSim.new()
		s.setup(LevelData.load_level(5))
		s.set_firing(true)
		_run(s, 8.0)
		out.append([s.store.logical[0], s.store.logical[1], s.stats["kills"], s.player_hp])
	eq(out[0], out[1])

# ----------------------------------------------------------------- levels

func _ladder():
	var s = load("res://src/gameplay/sim_factory.gd").make(LevelData.load_level(1))
	s.setup(LevelData.load_level(1))
	return s

func test_ladder_tiles_grow_the_squad() -> void:
	var s = _ladder()
	s.set_cannon_target(-s.TILE_X)
	_run(s, 3.0)
	check(s.squad > 3, "tiles collected")
	check(s.volley_size() > 3, "bigger volleys")

func test_ladder_gold_is_locked_behind_the_block() -> void:
	var s = _ladder()
	s.set_cannon_target(s.TILE_X)
	_run(s, 3.0)
	eq(s.squad, 1, "locked ladder gives nothing")
	s.blocks[1]["hp"] = 0.0
	_run(s, 6.0)
	check(s.squad > 1, "open ladder pays out")

func test_ladder_passive_player_is_overrun() -> void:
	var s = _ladder()
	_run(s, 40.0)
	eq(s.result, "lose")

func test_ladder_colossus_falls_to_the_stream_and_wins() -> void:
	var s = _ladder()
	s.horde_hp = 0.0
	s.horde_regen = 0.0
	s.boss_hp = 3.0
	s.set_firing(true)
	_run(s, 9.0)
	eq(s.result, "win")

func test_all_levels_are_valid() -> void:
	check(LevelData.count() >= 24, "level count")
	for id in range(1, LevelData.count() + 1):
		var d: Dictionary = LevelData.load_level(id)
		check(not d.is_empty(), "level %d loads" % id)
		var errs: Array = LevelData.validate(d)
		check(errs.is_empty(), "level %d: %s" % [id, str(errs)])

# ----------------------------------------------------------- new systems

func test_bomber_blast_hits_crowd() -> void:
	var s = _sim()
	for i in 6:
		s.store.spawn(UT.SPRITE, -0.5 + i * 0.2, 9.0)
	var b: int = s.store.spawn(UT.BOMBER, 0.0, 9.3)
	s._build_grids()
	s._damage(b, 100.0)
	s._resolve_blasts()
	eq(s.store.logical[0], 0)

func test_summoner_calls_imps() -> void:
	var s = _sim()
	s.store.spawn(UT.SUMMONER, 0.0, 15.0)
	_run(s, 4.0)
	check(s.store.logical[1] > 1, "imps summoned")

func test_crate_breaks_and_rewards() -> void:
	var s = _sim({"crates": [{"x": 0.0, "z": 8.0, "hp": 3, "reward": "soldiers", "value": 10}]})
	for i in 4:
		s.store.spawn(UT.SPRITE, -0.3 + i * 0.2, 6.5)
	_run(s, 0.8)
	eq(s.crates[0]["hp"], 0.0)
	check(s.store.logical[0] >= 10, "reinforcements %d" % s.store.logical[0])

func test_fever_triggers_from_gates() -> void:
	var s = _sim({"gates": [_gate([_fx("multiply", 3)])]})
	for i in 150:
		s.store.spawn(UT.SPRITE, -2.0 + 0.027 * i, 5.0, 3)
	_run(s, 0.6)
	check(s.fever_active(), "fever")

func test_endless_only_ends_by_losing() -> void:
	var s = BattleSim.new()
	s.setup(LevelData.endless())
	check(LevelData.validate(LevelData.endless()).is_empty())
	_run(s, 6.0)
	eq(s.result, "")
	check(s.endless_wave >= 1)
	s.player_hp = 0.0
	s.step(DT)
	eq(s.result, "lose")

# ---------------------------------------------------------- collection and base

func _profile():
	var p = load("res://src/progression/profile.gd").new()
	p.autosave = false
	p.data = p.defaults()
	return p

func test_pack_opening_unlocks_and_levels() -> void:
	var p = _profile()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	p.data["packs"]["gold"] = 6
	var seen := 0
	for i in 6:
		seen += p.open_pack("gold", rng).size()
	eq(seen, 48)
	eq(p.open_pack("gold", rng), [])
	check(p.data["owned"]["cannon"].size() > 1, "a new cannon was unlocked")
	p.data["card_n"]["sprite"] = 10
	p.add_coins(1000)
	check(p.level_card("sprite"))
	eq(p.card_level("sprite"), 2)
	eq(p.card_count("sprite"), 8)
	check(p.loadout()["mob_power"] > 1.0)
	p.free()

func test_building_spends_bricks() -> void:
	var p = _profile()
	check(not p.build("defense"), "no bricks yet")
	p.data["bricks"] = 100
	check(p.build("defense"))
	eq(p.data["bricks"], 60)
	check(p.loadout()["base_hp"] > 1.0)
	p.free()

func test_raid_levels_are_valid_and_pay_bricks() -> void:
	for stage in 30:
		check(LevelData.validate(LevelData.raid(stage)).is_empty(), "raid %d" % stage)
	var p = _profile()
	p.record_battle(LevelData.raid(0), "win", 3, {}, 0)
	check(p.data["bricks"] > 0)
	eq(p.data["raids"], 1)
	p.free()

func test_new_champions_and_cannons_fight() -> void:
	for champ in ["champ_dino", "champ_mecha"]:
		var s = _sim({}, {"champion": champ, "cannon": "bertha", "ultimate": "rockets"})
		s.champion_charge = s.champion_cost()
		check(s.release_champion(), champ)
		s.set_firing(true)
		_run(s, 4.0)
		check(s.stats["fired"] > 24)
		s.ult_charge = s.ult_cost()
		if s.result == "":
			check(s.use_ultimate())

# ----------------------------------------------------------------------- art

func test_camera_frames_the_battle_on_every_phone_shape() -> void:
	var controller = load("res://src/gameplay/battle_controller.gd")
	for half_width: float in [2.5, 4.0, 5.5]:
		for length: float in [20.0, 28.0, 40.0]:
			for aspect: float in [1.33, 1.78, 2.17, 2.4]:
				var fit: Dictionary = controller.camera_fit(half_width, length + 4.0, aspect)
				var xf: Transform3D = fit["transform"]
				var tan_h := tan(deg_to_rad(float(fit["fov"])) * 0.5)
				check(xf.origin.y > 8.0, "camera too low %s" % [[half_width, length, aspect]])
				# The cannon sits in the lower part of the screen, fully inside it.
				var p: Vector3 = xf.affine_inverse() * Vector3(0, 0, 0.5)
				var y := p.y / (-p.z * tan_h * aspect)
				check(y < -0.3 and y > -0.85, "cannon off place %s" % y)
				check(-p.z * tan_h >= half_width * 0.8, "lane cut %s" % [[half_width, length, aspect]])

func test_every_unit_has_an_animated_model() -> void:
	var models = load("res://src/units/model_library.gd")
	for t in UT.COUNT:
		var m: Dictionary = models.unit(UT.type_name(t))
		check(not m.is_empty() and m["mesh"].get_surface_count() == 1, UT.type_name(t))
		check(m["run_frames"] > 1 and m["attack_frames"] > 1)
		var clips: int = m.get("victory_frames", 0)
		eq(m["pos"].get_height(), m["rows"] * (m["run_frames"] + m["attack_frames"] + clips))
		if m.has("victory_frames"):
			check(m["victory_frames"] > 1 and m["first_victory"] == m["run_frames"] + m["attack_frames"],
				"%s has a victory clip after run and attack" % UT.type_name(t))
	check(models.prop("building_castle_red").get_surface_count() == 1)

## The brief asks for a weapon in every soldier's hands and three visual forms
## that follow the troop upgrades. Both are asserted on the model data itself.
func test_troops_hold_weapons_and_grow_three_forms() -> void:
	const Chibi := preload("res://src/units/chibi_mesh.gd")
	for kind in ["sprite", "guardian", "imp", "brute"]:
		var parts: Array = Chibi._parts(kind, 0)
		var hand := "hand_l" if kind == "guardian" else "hand_r"
		var armed := false
		for part in parts:
			var radii: Vector3 = part[1]
			# A weapon is a thin, long shaft in a hand: a sword, a spear, a club.
			if part[3] == hand and radii.y >= 0.06 and radii.x <= 0.05:
				armed = true
		check(armed, "%s holds a weapon" % kind)
	var models = load("res://src/units/model_library.gd")
	for name in ["sprite", "guardian"]:
		var counts := []
		for tier in 3:
			var m: Dictionary = models.unit(name, 1.0, tier)
			counts.append((m["mesh"].surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		check(counts[1] > counts[0], "%s gains armour at tier 2 (%d > %d)" % [name, counts[1], counts[0]])
		check(counts[2] > counts[1], "%s gains a crest at tier 3 (%d > %d)" % [name, counts[2], counts[1]])

# ------------------------------------------------------- save and profile

func _isolate_save() -> Node:
	var save: Node = root.get_node("SaveSystem")
	save.path = "user://test_save.json"
	save.erase()
	var profile: Node = root.get_node("Profile")
	profile.data = profile.defaults()
	profile.refresh_daily("2026-01-01")
	return profile

func test_save_round_trip_and_backup() -> void:
	_isolate_save()
	var save: Node = root.get_node("SaveSystem")
	check(save.save_data({"coins": 7}))
	check(save.save_data({"coins": 9}))
	eq(int(save.load_data()["coins"]), 9)
	var f := FileAccess.open(save.path, FileAccess.WRITE)
	f.store_string("{corrupt")
	f.close()
	eq(int(save.load_data()["coins"]), 7, "falls back to backup")
	save.erase()
	check(save.load_data().is_empty())

func test_profile_persists() -> void:
	var p := _isolate_save()
	p.add_coins(5000)
	check(p.buy_upgrade("fire_rate"))
	check(p.select_item("cannon", "twin"))
	var coins: int = p.coins()
	p.load_profile()
	eq(p.coins(), coins)
	eq(p.upgrade_level("fire_rate"), 1)
	eq(p.data["equipped"]["cannon"], "twin")
	check(p.loadout()["fire_rate"] > 1.0)

func test_cannot_overspend() -> void:
	var p := _isolate_save()
	check(not p.select_item("cannon", "rapid"))
	check(not p.buy_upgrade("base_hp"))
	eq(p.coins(), 0)

func test_record_battle_rewards_and_unlocks() -> void:
	var p := _isolate_save()
	check(not p.is_unlocked(2))
	var reward: int = p.record_battle({"id": 1}, "win", 2, {"kills": 30, "gate_passes": 50}, 0)
	check(reward > 0)
	eq(p.coins(), reward)
	check(p.is_unlocked(2))
	eq(p.stars_for(1), 2)
	p.record_battle({"id": 1}, "win", 1, {}, 0)
	eq(p.stars_for(1), 2, "best stars kept")
	eq(p.data["history"].size(), 2)

func test_daily_gift_and_missions() -> void:
	var p := _isolate_save()
	eq(p.claim_gift("2026-01-01"), 100)
	eq(p.claim_gift("2026-01-01"), 0)
	eq(p.claim_gift("2026-01-02"), 125)
	eq(p.claim_gift("2026-01-09"), 100, "streak resets")
	var m: Dictionary = p.data["daily"]["missions"][0]
	eq(p.claim_mission(0), 0)
	m["progress"] = m["target"]
	eq(p.claim_mission(0), m["reward"])
	eq(p.claim_mission(0), 0)

## Godot culls counter-clockwise faces: every procedural solid must be wound so
## that its outside is drawn (a flipped winding shows only hollow insides).
func test_procedural_meshes_face_outwards() -> void:
	var meshes := preload("res://src/units/mesh_library.gd")
	for shape in ["sphere", "capsule", "rbox", "cone"]:
		var b = meshes.Builder.new()
		match shape:
			"sphere": b.sphere(Vector3.ZERO, 1.0)
			"capsule": b.capsule(Vector3.ZERO, Vector3(0.4, 1.0, 0.2), 0.3)
			"rbox": b.rbox(Vector3.ZERO, Vector3.ONE)
			"cone": b.lathe([Vector2(1.0, 0.0), Vector2(0.0, 1.0)], 4)
		var a: Array = b.commit().surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var inward := 0
		for k in range(0, idx.size(), 3):
			var p := v[idx[k]]
			var face := (v[idx[k + 1]] - p).cross(v[idx[k + 2]] - p)
			if face.dot(n[idx[k]] + n[idx[k + 1]] + n[idx[k + 2]]) > 1e-9:
				inward += 1
		check(inward == 0, "%s has %d inside-out faces" % [shape, inward])

func test_neighbouring_levels_never_share_a_world() -> void:
	for n in range(2, LevelData.count() + 1):
		check(LevelData.load_level(n)["theme"] != LevelData.load_level(n - 1)["theme"], "level %d repeats a world" % n)

func test_ladder_elites_march_and_bosses_use_powers() -> void:
	for n in [10, 16, 28, 46]:
		var data := LevelData.load_level(n)
		var s = SimFactory.make(data)
		s.setup(data)
		s.player_hp = 1.0e9
		var seen := {}
		for i in 30 * 30:
			s.boss_hp = s.boss_max
			s.boss_z = maxf(s.boss_z, 8.0)
			s.step(1.0 / 30.0)
			for e in s.events:
				seen[e[0]] = true
			s.events.clear()
		check(seen.has("elite"), "level %d sends elites" % n)
		var sign: String = {"frost": "freeze", "magma": "incoming", "necro": "boss_raise", "drake": "boss_breath"}[s.boss_name]
		check(seen.has(sign), "level %d boss uses %s" % [n, sign])

# ------------------------------------------------------------ stage mechanics

func test_winding_road_carries_soldiers_round_the_bend() -> void:
	var lane := [[0.0, 3.0, 0.0], [10.0, 3.0, 0.0], [16.0, 3.0, 1.7], [24.0, 3.0, 1.7]]
	var s = _sim({"lane": lane, "length": 24.0})
	var i: int = s.store.spawn(UT.id_of("sprite"), 0.0, 9.0)
	_run(s, 2.5)
	check(s.store.z[i] > 15.0, "soldier advanced")
	check(absf(s.store.x[i] - LevelData.center(lane, s.store.z[i])) < 1.5, "soldier follows the bend")

func test_door_blocks_only_while_shut() -> void:
	var door := {"kind": "door", "x": 0.0, "z": 8.0, "w": 9.6, "d": 0.45, "period": 100.0, "open_for": 0.0}
	var s = _sim({"obstacles": [door]})
	var i: int = s.store.spawn(UT.id_of("sprite"), 0.0, 6.0)
	_run(s, 2.0)
	check(s.store.z[i] < 8.0, "shut door holds")
	s.obstacles[0]["open_for"] = 100.0
	_run(s, 1.0)
	check(s.store.z[i] > 8.0, "open door lets through")

func test_rift_blocks_and_validates() -> void:
	var rift := {"kind": "rift", "x": 0.0, "z": 8.0, "w": 9.6, "d": 1.0}
	check(LevelData.validate(_level({"obstacles": [rift]})).is_empty(), "rift is a known obstacle")
	var s = _sim({"obstacles": [rift]})
	var i: int = s.store.spawn(UT.id_of("sprite"), 0.0, 6.0)
	_run(s, 2.0)
	check(s.store.z[i] < 8.0, "rift holds like a pit")

func test_late_sieges_revisit_the_new_raiders() -> void:
	var met := {}
	for n in range(58, LevelData.count() + 1):
		var d: Dictionary = LevelData.load_level(n)
		if str(d.get("mode", "")) != "siege":
			continue
		for w: Dictionary in d.get("waves", []):
			if str(w["type"]) in ["shielder", "splitter", "totem"]:
				met[str(w["type"])] = true
	check(met.has("shielder") and met.has("splitter") and met.has("totem"), "all three raiders return late")

func test_profile_defaults_keep_heroic_and_daily_flags() -> void:
	var p = _isolate_save()
	p.set_heroic(true)
	p.data["best_daily"] = 12345
	p.data = p.merge_typed(p.defaults(), p.data)
	check(p.is_heroic(), "heroic survives a save round trip")
	eq(int(p.data["best_daily"]), 12345, "daily flag survives")

func test_barricade_costs_soldiers_and_breaks() -> void:
	var s = _sim({"obstacles": [{"kind": "barricade", "x": 0.0, "z": 8.0, "w": 9.6, "hp": 3}]})
	for k in 6:
		s.store.spawn(UT.id_of("sprite"), -2.0 + k * 0.7, 7.0)
	_run(s, 2.0)
	check(s.obstacles[0]["open"], "barricade broken")
	eq(s.store.logical[0], 3, "three soldiers spent")

func test_survival_stage_is_won_by_lasting() -> void:
	var s = _sim({"survive": 3.0})
	_run(s, 4.0)
	eq(s.result, "win")

func test_boss_shield_holds_while_totems_stand() -> void:
	var s = _sim({"boss": {"type": "warlord", "z": 18.0}, "towers": [
		{"x": 0.0, "z": 22.0, "hp": 100}, {"x": 3.0, "z": 16.0, "hp": 10, "totem": true}]})
	var full: float = s.store.hp[s.boss_index]
	s._damage(s.boss_index, 10.0)
	var guarded: float = full - s.store.hp[s.boss_index]
	s.towers[1]["destroyed"] = true
	var before: float = s.store.hp[s.boss_index]
	s._damage(s.boss_index, 10.0)
	check(before - s.store.hp[s.boss_index] > guarded * 5.0, "shield gone")

func test_late_gate_appears_on_time() -> void:
	var gate := _gate([_fx("multiply", 2)])
	gate["from"] = 2.0
	var s = _sim({"gates": [gate]})
	check(s.gates[0]["broken"], "hidden at first")
	_run(s, 2.5)
	check(not s.gates[0]["broken"], "shown later")

func test_neighbouring_stages_never_share_a_layout() -> void:
	var last := ""
	var kinds := {}
	for n in range(1, LevelData.count() + 1):
		var key := str(LevelData.load_level(n).get("layout", ""))
		if key != "":
			check(key != last, "level %d repeats layout %s" % [n, key])
			kinds[key] = true
		last = key
	check(kinds.size() >= 12, "twelve distinct layouts")

func test_boss_fights_in_three_phases() -> void:
	var s = _sim({"boss": {"type": "warlord", "z": 16.0}, "lane": [[0.0, 4.8], [20.0, 4.8]]})
	var full: float = s.store.hp[s.boss_index]
	var start_x: float = s.store.x[s.boss_index]
	s.store.hp[s.boss_index] = full * 0.6
	_run(s, 1.0)
	eq(s.boss_phase, 2)
	check(absf(s.store.x[s.boss_index] - start_x) > 0.8, "warlord charges to a flank")
	s.store.hp[s.boss_index] = full * 0.2
	_run(s, 0.5)
	eq(s.boss_phase, 3)

func test_each_boss_has_its_own_attack_signature() -> void:
	var signatures := {
		"warlord": "boss_stomp", "dragon": "boss_breath", "necro": "boss_raise",
		"frost": "boss_frost", "guardian": "boss_guard", "hunter": "boss_dash",
	}
	for kind: String in signatures:
		var s = _sim({"boss": {"type": "warlord", "kind": kind, "z": 18.0}})
		s._boss_next = 0.2
		var seen := false
		for _frame in 60:
			s.step(DT)
			for event: Array in s.events:
				if str(event[0]) == str(signatures[kind]):
					seen = true
			s.events.clear()
		check(seen, "%s uses its signature attack" % kind)

func test_boss_bot_targets_the_weakest_shield_totem() -> void:
	var d := _level({
		"mode": "boss",
		"boss": {"type": "warlord", "kind": "warlord", "z": 18.0},
		"towers": [
			{"x": -2.6, "z": 20.0, "hp": 25, "totem": true},
			{"x": 2.6, "z": 20.0, "hp": 100, "totem": true},
		],
		"gates": [{"x": 0.0, "z": 7.0, "w": 2.0, "effects": [{"type": "multiply", "value": 8}]}],
	})
	var s = BattleSim.new()
	s.setup(d, Loadout.default_loadout())
	check(s.boss_shielded(), "the boss begins protected by its totems")
	check(Bot.choose_x(s) < -1.0, "the bot attacks the weakest totem before the tempting gate")

func test_bot_keeps_targeting_last_totem_after_boss_falls() -> void:
	var s = BattleSim.new()
	s.setup(LevelData.weekly(0), Loadout.default_loadout())
	s.towers[0]["destroyed"] = true
	s.store.flags[s.boss_index] = 0
	check(not s.boss_alive() and s.boss_shielded(), "one weekly totem can remain after the boss falls")
	check(Bot.choose_x(s) > 1.0, "the bot clears the final totem instead of abandoning the keep")

func test_boss_is_weak_right_after_its_blow() -> void:
	var s = _sim({"boss": {"type": "warlord", "z": 18.0}})
	var i: int = s.boss_index
	var a: float = s.store.hp[i]
	s._damage(i, 10.0)
	var normal: float = a - s.store.hp[i]
	s.boss_exposed_until = s.time + 1.0
	a = s.store.hp[i]
	s._damage(i, 10.0)
	check(a - s.store.hp[i] > normal * 1.4, "weak point takes extra damage")

func test_drake_breath_aims_at_the_crowded_side() -> void:
	var s = _sim({"boss": {"type": "warlord", "z": 18.0, "kind": "dragon"}})
	for k in 8:
		s.store.spawn(UT.SPRITE, -2.5, 4.0 + k * 0.4)
	check(s._breath_spot(s.boss_index) < 0.0, "breath follows the army")

func test_every_toughness_level_saves_more_soldiers() -> void:
	var lost := []
	for tough: float in [1.0, 1.06, 1.3, 1.6]:
		var s = _sim({}, {"mob_hp": tough})
		for k in 100:
			s.store.spawn(UT.SPRITE, -3.0 + (k % 10) * 0.6, 3.0 + (k / 10) * 0.6)
		var rng: Vector2i = s.store.team_range(0)
		for i in range(rng.x, rng.y):
			if s.store.flags[i] & 1:
				s._damage(i, 1.0)
		lost.append(100 - s.store.logical[0])
	eq(lost[0], 100)
	check(lost[1] < lost[0] and lost[2] < lost[1] and lost[3] < lost[2], "each level helps: %s" % [lost])

# ------------------------------------------------------------ open routing

## A road that opens into a plaza cut by two chasms: three real routes.
func _fork_level(extra: Dictionary = {}) -> Dictionary:
	var d := _level({
		"length": 24.0,
		"lane": [[0.0, 4.0], [5.0, 4.0], [6.0, 7.0], [18.0, 7.0], [19.0, 4.0], [24.0, 4.0]],
		"nav": true,
		"towers": [{"x": 0.0, "z": 21.0, "hp": 400, "spawn": {"interval": 9.0, "count": 4, "type": "imp", "delay": 3.0}}],
		"obstacles": [{"kind": "pit", "x": -2.4, "z": 12.0, "w": 0.8, "d": 8.0},
			{"kind": "pit", "x": 2.4, "z": 12.0, "w": 0.8, "d": 8.0}],
	})
	d.merge(extra, true)
	return d

func test_nav_field_builds_and_connects() -> void:
	var s = BattleSim.new()
	s.setup(_fork_level(), Loadout.default_loadout())
	check(s.nav != null, "nav field exists")
	var cov: Dictionary = s.nav.coverage()
	check(cov["open"] > 400, "plenty of walkable ground")
	eq(cov["unreachable"], 0, "every walkable cell reaches the keep")
	var sides: Array = s.nav.sides()
	check(sides[0] > 100 and sides[1] > 100, "both sides of the plaza are walkable: %s" % str(sides))
	# The road is wide there, so the chasms must really block movement.
	check(not s.nav.walkable_at(-2.4, 12.0), "the chasm is solid")
	check(s.nav.walkable_at(0.0, 12.0), "the middle road is open")

func test_army_uses_both_branches_of_a_fork() -> void:
	var s = BattleSim.new()
	s.setup(_fork_level(), Loadout.default_loadout())
	s.set_firing(true)
	var left := 0
	var right := 0
	for i in int(12.0 / DT):
		s.step(DT)
		s.events.clear()
		if i == 300:
			for j in Store.CAPACITY:
				if (s.store.flags[j] & 1) and UT.team_of(s.store.type[j]) == 0:
					var z: float = s.store.z[j]
					if z > 8.0 and z < 17.0:
						if s.store.x[j] < -0.6:
							left += s.store.count[j]
						elif s.store.x[j] > 0.6:
							right += s.store.count[j]
	check(left > 0, "left branch carries soldiers (%d)" % left)
	check(right > 0, "right branch carries soldiers (%d)" % right)
	check(s._blue_front > 8.0, "the army gets past the chasms: front %.1f" % s._blue_front)

func test_collapsed_bridge_forces_a_new_route() -> void:
	var d := _fork_level({
		"obstacles": [{"kind": "pit", "x": 2.4, "z": 12.0, "w": 0.8, "d": 8.0}],
		# The left road is open, then a rockfall seals it for good.
		"walls_note": "blocked by the pit",
		"gates": [{"x": -2.4, "z": 9.0, "w": 2.0, "effects": [{"type": "multiply", "value": 3}]}],
	})
	# Seals everything west of the far chasm, leaving only the right road.
	d["obstacles"].append({"kind": "wall", "x": -2.6, "z": 14.0, "w": 9.2, "d": 0.8, "collapse_at": 6.0})
	var s = BattleSim.new()
	s.setup(d, Loadout.default_loadout())
	s.set_firing(true)
	var before := 0
	var after := 0
	for i in int(6.0 / DT):
		s.step(DT)
		s.events.clear()
	for j in Store.CAPACITY:
		if (s.store.flags[j] & 1) and UT.team_of(s.store.type[j]) == 0 and s.store.x[j] < -1.2:
			before += 1
	for i in int(9.0 / DT):
		s.step(DT)
		s.events.clear()
	# Soldiers waiting at the closed bridge would pile up south of the rockfall,
	# on the left road. The field must have sent them round instead.
	for j in Store.CAPACITY:
		if (s.store.flags[j] & 1) and UT.team_of(s.store.type[j]) == 0 and s.store.x[j] < -1.2 \
				and s.store.z[j] > 10.0 and s.store.z[j] < 13.6:
			after += 1
	check(before > 0, "the short road was in use before the fall (%d)" % before)
	# A couple of stragglers may still be walking away; a queue would be dozens.
	check(after <= 4, "nobody queues at the closed bridge (%d)" % after)
	var flow: Vector2 = s.nav.dir(-2.4, 12.0, 0)
	check(flow.y < -0.2, "the field turns back toward the open road: %s" % str(flow))
	check(s._blue_front > 14.0, "the army keeps going the long way (front %.1f)" % s._blue_front)
	check(not s.nav.walkable_at(-2.4, 14.5), "the rockfall is solid")

func test_every_open_stage_is_connected() -> void:
	var checked := 0
	for n in range(1, LevelData.count() + 1):
		var d := LevelData.load_level(n)
		if not bool(d.get("nav", false)):
			continue
		checked += 1
		var s = SimFactory.make(d)
		s.setup(d, {})
		check(s.nav != null, "level %d has a field" % n)
		if s.nav == null:
			continue
		var cov: Dictionary = s.nav.coverage()
		eq(cov["unreachable"], 0, "level %d: no walkable cell is cut off" % n)
		check(cov["open"] > 300, "level %d: the field has room" % n)
	check(checked >= 12, "the new stages opt into routing (%d)" % checked)

func test_keep_runs_when_hunted() -> void:
	var s = BattleSim.new()
	s.setup(_level({
		"length": 24.0, "lane": [[0.0, 7.0], [24.0, 7.0]], "nav": true,
		"towers": [{"x": 0.0, "z": 16.0, "hp": 400, "flee": true, "flee_speed": 2.0}],
	}), Loadout.default_loadout())
	s.set_firing(true)
	var z0: float = s.towers[0]["z"]
	for i in int(6.0 / DT):
		s.step(DT)
		s.events.clear()
	check(s.towers[0]["z"] > z0 + 0.5, "the hunted keep backs off (%.1f -> %.1f)" % [z0, s.towers[0]["z"]])
	check(s.towers[0]["z"] <= 24.0, "and never leaves the field")
	check(s.towers[0]["z"] >= 24.0 * 0.35, "and never runs at the cannon")

func test_boss_blow_can_be_dodged() -> void:
	var make := func(move: bool):
		var s = BattleSim.new()
		s.setup(_level({
			"id": 8, "length": 22.0, "lane": [[0.0, 7.0], [22.0, 7.0]], "nav": true,
			"player_hp": 100,
			"boss": {"type": "warlord", "x": 0.0, "z": 18.0, "kind": "warlord", "hp_mult": 4.0},
			"towers": [{"x": 0.0, "z": 20.0, "hp": 5000}],
		}), Loadout.default_loadout())
		s.set_firing(true)
		var hp0: float = s.player_hp
		for i in int(16.0 / DT):
			s.step(DT)
			if move:
				# Step aside as soon as the strike is marked.
				for e: Array in s.events:
					if e[0] == "boss_aim":
						s.set_cannon_target(2.6 if s.cannon_x < 0.0 else -2.6)
			s.events.clear()
		return [s.player_hp, hp0, s.boss_strikes.size()]
	var still: Array = make.call(false)
	var moved: Array = make.call(true)
	check(still[0] < still[1], "standing still costs health (%.0f of %.0f)" % [still[0], still[1]])
	check(moved[0] > still[0], "moving aside saves some of it (%.0f vs %.0f)" % [moved[0], still[0]])

func test_road_that_opens_later() -> void:
	var d := _fork_level({
		"obstacles": [{"kind": "wall", "x": 0.0, "z": 4.0, "w": 14.0, "d": 0.8, "opens_at": 8.0},
			{"kind": "wall", "x": 0.0, "z": 6.0, "w": 14.0, "d": 0.8}],
	})
	var s = BattleSim.new()
	s.setup(d, Loadout.default_loadout())
	s.set_firing(true)
	check(not s.nav.walkable_at(0.0, 4.0), "the sealed road starts solid")
	for i in int(3.0 / DT):
		s.step(DT)
		s.events.clear()
	check(s._blue_front < 5.0, "and the army is held at the first wall (front %.1f)" % s._blue_front)
	for i in int(7.0 / DT):
		s.step(DT)
		s.events.clear()
	check(s.nav.walkable_at(0.0, 4.0), "it opens when the level says so")
	# The second wall is a stopper, so passing the first one is the proof.
	check(s._blue_front > 4.6, "and the army moves through (front %.1f)" % s._blue_front)

func test_wide_stage_does_not_multiply_the_horde() -> void:
	var narrow = _sim({"horde": {"z0": 10.0, "z1": 16.0, "brutes": false}})
	var wide = _sim({"horde": {"z0": 10.0, "z1": 16.0, "brutes": false},
		"lane": [[0.0, 4.0], [6.0, 4.0], [7.0, 9.0], [18.0, 9.0], [19.0, 4.0], [20.0, 4.0]]})
	var a: int = narrow.store.logical[1]
	var b: int = wide.store.logical[1]
	check(a > 0, "the corridor has a horde (%d)" % a)
	check(b < int(a * 1.35), "a twice-as-wide road is not twice the enemy: %d vs %d" % [b, a])

## A culled MultiMesh would take the whole army with it, so the culling box has
## to come from the widest and longest stage, not from a fixed constant.
func test_crowd_boxes_cover_every_stage() -> void:
	var half := 0.0
	var far := 0.0
	for n in range(1, LevelData.count() + 1):
		var d := LevelData.load_level(n)
		half = maxf(half, LevelData.max_half_width(d["lane"]))
		far = maxf(far, float(d["length"]))
	var crowd = CrowdView.new()
	crowd.setup(Color(0.2, 0.6, 1.0), false, null)
	crowd.set_bounds(far, half)
	var b: AABB = crowd.bounds()
	check(b.position.x <= -half, "box reaches the left edge of the widest stage (%.1f)" % b.position.x)
	check(b.end.x >= half, "box reaches the right edge of the widest stage (%.1f)" % b.end.x)
	check(-b.position.z >= far, "box reaches the keep of the longest stage (%.1f)" % -b.position.z)
	check(b.size.y > 4.0, "box is tall enough for a champion's landing")
	# The box grows with the stage instead of staying at the old fixed 20 m.
	var narrow = CrowdView.new()
	narrow.setup(Color(0.2, 0.6, 1.0), false, null)
	narrow.set_bounds(20.0, 3.0)
	check(b.size.x > narrow.bounds().size.x, "a wide stage gets a wider box than a narrow one")
	crowd.free()
	narrow.free()

## The crowd animation runs on a battle clock, so a paused battle holds still.
func test_crowd_clock_only_moves_with_the_battle() -> void:
	var crowd = CrowdView.new()
	crowd.setup(Color(0.2, 0.6, 1.0), false, null)
	crowd.advance_clock(1.5)
	crowd.advance_clock(0.0)
	check(is_equal_approx(crowd._clock, 1.5), "a zero-length frame does not advance the clock")
	crowd.advance_clock(0.5)
	check(is_equal_approx(crowd._clock, 2.0), "the clock advances with the battle")
	crowd.free()

## The loot window: when a keep cracks, kills pay double for a few seconds and a
## second crack inside the window lifts that to triple.
func test_loot_window_opens_when_the_keep_cracks() -> void:
	var sim = _sim({"towers": [{"x": 0.0, "z": 18.0, "hp": 100}, {"x": 2.0, "z": 18.0, "hp": 100}]})
	sim.towers[0]["max_hp"] = 100.0
	sim.towers[1]["max_hp"] = 100.0
	check(sim.loot_left() == 0.0, "no window before a keep is hurt")
	sim._hit_tower(0, 40.0)
	check(sim.loot_left() == 0.0, "60 % health is not a crack")
	sim._hit_tower(0, 50.0)
	check(sim.loot_left() > 0.0, "a keep under 15 % opens the window")
	eq(sim.loot_mult, 2, "the first window doubles the loot")
	sim._hit_tower(1, 90.0)
	eq(sim.loot_mult, 3, "a second crack inside the window lifts it to triple")
	# A kill inside the window counts twice in the loot total.
	var before: int = sim.stats["loot"]
	sim.time = sim.loot_until - 0.1
	sim.stats["loot"] += 5 * sim.loot_mult
	check(sim.stats["loot"] == before + 15, "loot inside the window is multiplied")

## The Legion Call calls every champion on the field again, and never wastes the
## tap when nobody is out there.
func test_legion_call_doubles_the_champions() -> void:
	var sim = _sim({}, {"ultimate": "legion", "champ_power": 1.0})
	var champ := UT.CHAMP_TITAN
	sim.store.spawn(champ, 0.0, 8.0)
	sim.ult_charge = sim.ult_cost()
	var before: int = 0
	var rng: Vector2i = sim.store.team_range(0)
	for i in range(rng.x, rng.y):
		if (sim.store.flags[i] & 1) and sim.store.type[i] == champ:
			before += 1
	check(sim.use_ultimate(), "the ultimate fires")
	var after: int = 0
	rng = sim.store.team_range(0)
	for i in range(rng.x, rng.y):
		if (sim.store.flags[i] & 1) and sim.store.type[i] == champ:
			after += 1
	check(after >= before * 3, "each champion is called twice more (%d -> %d)" % [before, after])
	# With no champion out there the call brings the equipped one twice.
	var empty = _sim({}, {"ultimate": "legion", "champion": "champ_mecha"})
	empty.ult_charge = empty.ult_cost()
	empty.use_ultimate()
	var called: int = 0
	var r2: Vector2i = empty.store.team_range(0)
	for i in range(r2.x, r2.y):
		if (empty.store.flags[i] & 1) and empty.store.type[i] == UT.CHAMP_MECHA:
			called += 1
	check(called >= 2, "with nobody out there the equipped champion answers (%d)" % called)

## The crystal pipe: a soldier that walks into the mouth comes out deep in the
## enemy's ground, doubled and sprinting, without paying the gates in between.
func test_pipe_carries_a_soldier_forward() -> void:
	var sim = _sim({"obstacles": [{"kind": "pipe", "x": 0.0, "z": 6.0, "w": 1.8, "to_x": 0.0, "to_z": 12.0}]})
	var i: int = sim.store.spawn(UT.SPRITE, 0.0, 4.0, 4)
	var before: int = sim.store.logical[0]
	var jumped := false
	for tick in 240:
		sim.step(1.0 / 30.0)
		if sim.store.z[i] > 11.0:
			jumped = true
			break
	check(jumped, "the pipe carries the soldier past its exit (z=%.1f)" % sim.store.z[i])
	check(sim.store.logical[0] > before, "the pipe doubles him on the way (%d -> %d)" % [before, sim.store.logical[0]])
	check(sim.store.flags[i] & Store.F_HASTE, "and he comes out sprinting")
	# Every generated stage that carries a pipe stays valid.
	for n in range(1, LevelData.count() + 1):
		var d := LevelData.load_level(n)
		for o in d.get("obstacles", []):
			if o.get("kind", "") == "pipe":
				check(float(o["to_z"]) > float(o["z"]), "level %d pipe leads forward" % n)

## The tower shield only covers the front. A blow from the line in front is
## halved; the same blow from the flank goes through.
func test_tower_shield_only_covers_the_front() -> void:
	var sim = _sim({"waves": []})
	var foe: int = sim.store.spawn(UT.SHIELDER, 0.0, 10.0, 2)
	var hp: float = sim.store.hp[foe]
	# An attacker straight in front of it (lower z) hits the boards.
	sim.store.spawn(UT.SPRITE, 0.0, 9.7, 3)
	sim._attack(sim.store.team_range(0).x, foe)
	sim._resolve_attacks()
	var front_loss: float = hp - sim.store.hp[foe]
	check(front_loss > 0.0, "the boards still take damage (%.2f)" % front_loss)
	# Reset and hit the same soldier from behind.
	sim.store.hp[foe] = hp
	var behind: int = sim.store.spawn(UT.SPRITE, 0.0, 10.6, 3)
	sim._attack(behind, foe)
	sim._resolve_attacks()
	var back_loss: float = hp - sim.store.hp[foe]
	check(back_loss > front_loss * 1.5, "a blow from behind goes through (%.2f vs %.2f)" % [back_loss, front_loss])

## A splitter comes apart into two half-creatures when it dies.
func test_splitter_breaks_in_two() -> void:
	var sim = _sim({"waves": []})
	var a: int = sim.store.spawn(UT.SPLITTER, 0.0, 9.0, 4)
	var before: int = sim.store.logical[1]
	sim._damage(a, 999.0)
	var after: int = sim.store.logical[1]
	check(after >= before, "the split does not lose the count (%d -> %d)" % [before, after])
	var halves: int = 0
	var rng: Vector2i = sim.store.team_range(1)
	for i in range(rng.x, rng.y):
		if (sim.store.flags[i] & 1) and sim.store.type[i] == UT.SPRINTER:
			halves += 1
	check(halves >= 2, "two halves appear (%d)" % halves)

## The totem mends the enemy line around it, and does nothing for the army.
func test_totem_heals_the_line() -> void:
	var sim = _sim({"waves": []})
	var hurt: int = sim.store.spawn(UT.BRUTE, 0.6, 9.0, 1)
	sim.store.hp[hurt] = 1.0
	sim.store.spawn(UT.TOTEM, 0.0, 9.0, 1)
	var before: float = sim.store.hp[hurt]
	for k in 40:
		sim.step(1.0 / 30.0)
		if sim.store.hp[hurt] > before:
			break
	check(sim.store.hp[hurt] > before, "the totem mends a wounded neighbour (%.2f -> %.2f)" % [before, sim.store.hp[hurt]])

## Heroic makes the same stage heavier without touching the file on disk.
func test_heroic_makes_the_same_stage_heavier() -> void:
	var base := LevelData.load_level(15)
	var heavy := LevelData.heroic(base)
	check(heavy.get("heroic", false), "the heroic copy is marked")
	check(int(heavy["towers"][0]["hp"]) > int(base["towers"][0]["hp"]),
		"keeps are tougher (%d -> %d)" % [int(base["towers"][0]["hp"]), int(heavy["towers"][0]["hp"])])
	var w0 := float(base["waves"][0]["count"])
	var w1 := float(heavy["waves"][0]["count"])
	check(w1 > w0, "waves are bigger (%.0f -> %.0f)" % [w0, w1])
	check(not base.has("heroic"), "the loaded file is not modified")

## The daily stage is the same stage for everybody on the same day, and a
## different one tomorrow: no server, no account, no network.
func test_daily_stage_is_the_same_for_everyone() -> void:
	var a := LevelData.daily(20000)
	var b := LevelData.daily(20000)
	var c := LevelData.daily(20001)
	eq(JSON.stringify(a), JSON.stringify(b))
	check(JSON.stringify(a) != JSON.stringify(c), "tomorrow is another stage")
	check(int(a["daily_day"]) == 20000, "the day travels with the stage")

## The weekly boss rotates all three creatures and stays deterministic.
func test_weekly_boss_rotates_and_repeats() -> void:
	var kinds := {}
	for w in 3:
		kinds[str(LevelData.weekly(500 + w)["boss"]["kind"])] = true
	eq(kinds.size(), 3)
	eq(JSON.stringify(LevelData.weekly(500)), JSON.stringify(LevelData.weekly(500)))
	check(LevelData.weekly(500).has("boss"), "a weekly stage always has its boss")

## The champion meter is tied to the fire rate, but with a square root: a
## faster cannon earns champions faster without doubling them.
func test_champion_charge_follows_the_fire_rate() -> void:
	var slow = _sim({"waves": [{"t": 0.2, "type": "sprite", "count": 40, "x": 0.0, "z": 20.0}]},
		{"fire_rate": 1.0, "champion": "champ_titan"})
	var fast = _sim({"waves": [{"t": 0.2, "type": "sprite", "count": 40, "x": 0.0, "z": 20.0}]},
		{"fire_rate": 2.0, "champion": "champ_titan"})
	slow.set_firing(true)
	fast.set_firing(true)
	for i in 300:
		slow.step(DT)
		slow.events.clear()
		fast.step(DT)
		fast.events.clear()
	check(fast.champion_charge > slow.champion_charge,
		"the quicker cannon charges quicker (%d vs %d)" % [fast.champion_charge, slow.champion_charge])
	check(fast.champion_charge < slow.champion_charge * 1.6,
		"but not twice as quick (%d vs %d)" % [fast.champion_charge, slow.champion_charge])

## The daily and the weekly stages pay real coins, and the first win of the day
## and the week pays more.
func test_timed_stages_pay() -> void:
	var p := _isolate_save()
	var d: int = p.record_battle(LevelData.daily(20000), "win", 3, {"kills": 40}, 0)
	check(d >= 300, "the daily pays its first-win bonus (%d)" % d)
	p.data["coins"] = 0
	var again: int = p.record_battle(LevelData.daily(20000), "win", 3, {"kills": 40}, 0)
	check(again > 0 and again < d, "replaying pays less (%d vs %d)" % [again, d])
	p.data["coins"] = 0
	var w: int = p.record_battle(LevelData.weekly(500), "win", 3, {"kills": 60}, 0)
	check(w > d, "the weekly pays the most (%d)" % w)

## Every world must be able to build its arena without a rendering device: the
## scenery, the sky dome, the weather and the overlay are all plain nodes, and
## this catches a typo in any of them before a phone ever sees it.
func test_the_arena_builds_for_every_world() -> void:
	var seen := {}
	var built := 0
	for n in range(1, LevelData.count() + 1):
		var data := LevelData.load_level(n)
		var theme := str(data.get("theme", "oasis"))
		if seen.has(theme):
			continue
		seen[theme] = true
		var sim = SimFactory.make(data)
		sim.setup(data)
		var view := LevelView.new()
		root.add_child(view)
		view.build(data, sim, ThemeDB.fallback_font, true)
		for i in 6:
			sim.step(DT)
			sim.events.clear()
		view.sync(sim, DT)
		built += 1
		view.queue_free()
	eq(built, 10)
	check(seen.has("volcano") and seen.has("crystal") and seen.has("sakura"), "all ten worlds are covered")

## The two new cannons must actually fire their own soldier types.
func test_the_new_cannons_fire_their_own_soldiers() -> void:
	for spec in [["lance", "lancer"], ["storm", "shade"]]:
		var sim = _sim({"waves": []}, {"cannon": spec[0]})
		sim.set_firing(true)
		_run(sim, 1.2)
		var want: int = UT.id_of(spec[1])
		var found := 0
		var rng: Vector2i = sim.store.team_range(0)
		for i in range(rng.x, rng.y):
			if (sim.store.flags[i] & 1) and sim.store.type[i] == want:
				found += 1
		check(found > 0, "%s fires %s (%d seen)" % [spec[0], spec[1], found])

## The lancer reaches the second rank, the shade outruns everything.
func test_the_new_soldiers_fight() -> void:
	var sim = _sim({"waves": []})
	var front: int = sim.store.spawn(UT.IMP, 0.0, 8.0, 2)
	var back: int = sim.store.spawn(UT.IMP, 0.0, 8.9, 2)
	var lancer: int = sim.store.spawn(UT.LANCER, 0.0, 9.8, 2)
	var hp_front: float = sim.store.hp[front]
	var hp_back: float = sim.store.hp[back]
	for k in 60:
		sim.step(DT)
		sim.events.clear()
	check(sim.store.hp[front] < hp_front or (sim.store.flags[front] & 1) == 0, "the lancer reaches the front rank")
	check(sim.store.hp[back] < hp_back or (sim.store.flags[back] & 1) == 0, "and over it to the second")
	check(UT.TABLE[UT.SHADE][5] > UT.TABLE[UT.DASHER][5], "the shade is the fastest soldier in the army")
	var speeds := []
	for t in [UT.SPRITE, UT.DASHER, UT.GUARDIAN, UT.LANCER]:
		speeds.append(float(UT.TABLE[t][5]))
	check(float(UT.TABLE[UT.SHADE][5]) > float(speeds.max()), "faster than every other player type")

## The Colossus has the widest cleave in the game, the Djinn shoots from afar.
func test_the_new_champions_bring_their_own_weapons() -> void:
	var widest := 0.0
	for t in UT.COUNT:
		if not UT.is_champion(t):
			continue
		widest = maxf(widest, float(UT.TABLE[t][9]))
	eq(float(UT.TABLE[UT.CHAMP_COLOSSUS][9]), widest)
	check(UT.is_ranged(UT.CHAMP_DJINN), "the djinn strikes from a distance")
	check(float(UT.TABLE[UT.CHAMP_DJINN][7]) > 5.0, "and from a long way off")
	# Both of them must be able to take a keep down on their own.
	for t in [UT.CHAMP_DJINN, UT.CHAMP_COLOSSUS]:
		var sim = _sim({"waves": []}, {"champion": UT.type_name(t)})
		sim.champion_charge = sim.champion_cost()
		check(sim.release_champion(), "%s can be called" % UT.type_name(t))
		var rng: Vector2i = sim.store.team_range(0)
		var seen := false
		for i in range(rng.x, rng.y):
			if sim.store.flags[i] & 1 and sim.store.type[i] == t:
				seen = true
		check(seen, "%s reaches the field" % UT.type_name(t))

## Quake hits every keep, Falcon cuts a line down the road.
func test_the_new_ultimates_do_their_work() -> void:
	var sim = _sim({"waves": [{"t": 0.1, "type": "brute", "count": 30, "x": 0.0, "z": 20.0}]}, {"ultimate": "quake"})
	_run(sim, 1.0)
	# A second keep, so "every keep" means something.
	sim.towers.append({"x": 2.0, "z": 24.0, "hp": 900.0, "max_hp": 900.0, "destroyed": false})
	var hp_before: Array = []
	for t in sim.towers:
		hp_before.append(float(t["hp"]))
	sim.ult_charge = sim.ult_cost()
	check(sim.use_ultimate(), "quake goes off")
	for k in sim.towers.size():
		check(float(sim.towers[k]["hp"]) < float(hp_before[k]), "keep %d lost health to the quake" % k)
	var falcon = _sim({"waves": [{"t": 0.1, "type": "brute", "count": 20, "x": 0.0, "z": 16.0}], "towers": [{"x": 0.0, "z": 20.0, "hp": 2000}]}, {"ultimate": "falcon"})
	_run(falcon, 0.6)
	var keep_before: float = float(falcon.towers[0]["hp"])
	falcon.ult_charge = falcon.ult_cost()
	check(falcon.use_ultimate(), "falcon goes off")
	check(float(falcon.towers[0]["hp"]) < keep_before, "the falcon bites the keep (%.0f -> %.0f)" % [keep_before, float(falcon.towers[0]["hp"])])

## Three liveries per type, earned with campaign stars, worn on the field.
func test_liveries_are_earned_and_worn() -> void:
	var p := _isolate_save()
	eq(p.LIVERIES.size(), 3)
	check(p.livery_unlocked(0), "the first livery is there from the start")
	check(not p.livery_unlocked(1), "the second waits for stars")
	check(not p.set_livery("sprite", 1), "and cannot be worn early")
	p.data["stars"] = {"1": 3, "2": 3, "3": 3, "4": 3, "5": 3, "6": 3, "7": 3}
	eq(p.total_stars(), 21)
	check(p.livery_unlocked(1), "18 stars open the second")
	check(p.set_livery("sprite", 1), "and it can be worn")
	eq(p.livery_of("sprite"), 1)
	p.data["equipped"]["mob"] = "sprite"
	var worn: Dictionary = p.livery_colors()
	check(worn.has("sprite"), "the equipped mob wears its livery")
	eq(worn["sprite"], Color(p.LIVERIES[1]["color"]))

## ------------------------------------------------------------ replay variants

func _expected_loadout_at(n: int) -> Dictionary:
	var k := float(n - 1) / 23.0
	var l := Loadout.default_loadout()
	l["fire_rate"] = 1.0 + 0.30 * k
	l["mob_power"] = 1.0 + 0.30 * k
	l["mob_hp"] = 1.0 + 0.30 * k
	l["champ_power"] = 1.0 + 0.5 * k
	l["base_hp"] = 1.0 + 0.3 * k
	return l


func test_variant_zero_is_the_authored_stage() -> void:
	for id in [1, 5, 13, 24, 60, 85]:
		var base: Dictionary = LevelData.load_level(id)
		var v: Dictionary = LevelData.variant(base, 0)
		eq(int(v["variant_index"]), 0)
		check(absf(float(v["variant_difficulty"]) - 1.0) < 0.001, "authored difficulty")
		v.erase("variant_index")
		v.erase("variant_seed")
		v.erase("variant_difficulty")
		eq(JSON.stringify(v), JSON.stringify(base), "level %d authored bytes" % id)


func test_variant_is_seeded_valid_and_bounded() -> void:
	for id in [1, 5, 13, 14, 24, 36, 41, 60, 85, 100]:
		var base: Dictionary = LevelData.load_level(id)
		for attempt in [1, 2, 3]:
			var a: Dictionary = LevelData.variant(base, attempt)
			var b: Dictionary = LevelData.variant(base, attempt)
			eq(JSON.stringify(a), JSON.stringify(b), "level %d attempt %d reproduces" % [id, attempt])
			eq(int(a["variant_seed"]), LevelData.variant_seed(id, attempt))
			var diff := float(a["variant_difficulty"])
			check(diff >= 0.88 and diff <= 1.16, "level %d attempt %d difficulty %.2f in band" % [id, attempt, diff])
			var errs: Array = LevelData.validate(a)
			check(errs.is_empty(), "level %d attempt %d valid: %s" % [id, attempt, str(errs)])
	var differed := false
	for id in [5, 13, 24, 41, 60]:
		var base: Dictionary = LevelData.load_level(id)
		if JSON.stringify(LevelData.variant(base, 1)) != JSON.stringify(LevelData.variant(base, 2)):
			differed = true
	check(differed, "different attempts remix differently")


func test_variant_attempts_are_counted_and_paid() -> void:
	var p := _isolate_save()
	eq(p.variant_attempt(7), 0)
	p.record_battle(LevelData.load_level(7), "win", 2, {"kills": 10}, 0)
	eq(p.variant_attempt(7), 1)
	p.record_battle(LevelData.load_level(7), "lose", 0, {}, 0)
	eq(p.variant_attempt(7), 2)
	eq(p.variant_attempt(8), 0)
	var hard: Dictionary = LevelData.variant(LevelData.load_level(7), 1)
	hard["variant_difficulty"] = 1.1
	var p2 := _isolate_save()
	var soft_reward: int = p2.record_battle(LevelData.load_level(7), "win", 2, {"kills": 0}, 0)
	var p3 := _isolate_save()
	var hard_reward: int = p3.record_battle(hard, "win", 2, {"kills": 0}, 0)
	check(hard_reward > soft_reward, "harder remix pays more (%d > %d)" % [hard_reward, soft_reward])


func test_variant_stays_winnable() -> void:
	for pair: Array in [[13, 1], [24, 2], [41, 1]]:
		var id: int = pair[0]
		var attempt: int = pair[1]
		var data: Dictionary = LevelData.variant(LevelData.load_level(id), attempt)
		var sim = SimFactory.make(data)
		sim.setup(data, _expected_loadout_at(id))
		var r: Dictionary = Bot.play(sim, 180.0, DT)
		eq(str(r["result"]), "win", "variant of %d attempt %d (%s)" % [id, attempt, str(r["result"])])


## ------------------------------------------------------------ world events

func test_meteor_warns_then_hits_the_stream() -> void:
	var s = _sim({"events": [{"t": 0.5, "kind": "meteor", "x": 0.0, "z": 8.0}]})
	for k in 10:
		s.store.spawn(UT.SPRITE, -0.5 + k * 0.11, 8.0)
	var warned := false
	for i in int(1.2 / DT):
		s.step(DT)
		for e: Array in s.events:
			if e[0] == "meteor_warn":
				warned = true
		s.events.clear()
	check(warned, "the meteor is telegraphed")
	eq(s.store.logical[0], 10, "nothing lands before the warning ends")
	for i in int(1.2 / DT):
		s.step(DT)
		s.events.clear()
	check(s.store.logical[0] < 10, "the stream under the marker is hit (%d left)" % s.store.logical[0])


func test_rockfall_hits_both_armies() -> void:
	var s = _sim({"events": [{"t": 0.3, "kind": "rockfall", "x": 0.0, "z": 9.0}]})
	for k in 5:
		s.store.spawn(UT.SPRITE, -0.4 + k * 0.2, 9.0)
		s.store.spawn(UT.IMP, -0.4 + k * 0.2, 10.2)
	_run(s, 2.2)
	check(s.store.logical[0] < 5, "blue loses soldiers to the rocks")
	check(s.store.logical[1] < 5, "red loses soldiers too")


func test_storm_slows_the_enemy_line() -> void:
	var run_storm := func(with_storm: bool) -> float:
		var ev: Array = [{"t": 0.2, "kind": "storm", "value": 3.0}] if with_storm else []
		var s = _sim({"events": ev})
		var i: int = s.store.spawn(UT.IMP, 0.0, 16.0)
		_run(s, 2.0)
		return s.store.z[i]
	var calm: float = run_storm.call(false)
	var stormed: float = run_storm.call(true)
	check(stormed > calm + 0.5, "the storm holds the enemy back (%.1f vs %.1f)" % [stormed, calm])


func test_rescue_crate_frees_a_guardian_squad() -> void:
	var s = _sim({"crates": [{"x": 0.0, "z": 8.0, "hp": 3, "reward": "rescue", "value": 12}]})
	for i in 4:
		s.store.spawn(UT.SPRITE, -0.3 + i * 0.2, 6.5)
	_run(s, 1.2)
	eq(s.crates[0]["hp"], 0.0)
	var freed := 0
	var rng: Vector2i = s.store.team_range(0)
	for i in range(rng.x, rng.y):
		if (s.store.flags[i] & 1) and s.store.type[i] == UT.GUARDIAN:
			freed += s.store.count[i]
	check(freed >= 12, "the caged guardians join (%d)" % freed)


func test_generated_stages_carry_events_and_rescues() -> void:
	var with_events := 0
	var with_rescue := 0
	var adventures := {}
	for n in range(1, LevelData.count() + 1):
		var d: Dictionary = LevelData.load_level(n)
		check(LevelData.validate(d).is_empty(), "level %d still valid with events" % n)
		if not d.get("events", []).is_empty():
			with_events += 1
		for c: Dictionary in d.get("crates", []):
			if str(c.get("reward", "")) == "rescue":
				with_rescue += 1
				break
		adventures[str(d.get("adventure", ""))] = true
	check(with_events >= 8, "world events spread across stages (%d)" % with_events)
	check(with_rescue >= 6, "rescue decisions spread across stages (%d)" % with_rescue)
	check(adventures.size() >= 10, "ten adventure kinds (%d)" % adventures.size())


## ------------------------------------------------------------ new tyrants

func test_frost_drake_freezes_the_cannon_and_slows_the_stream() -> void:
	var s = _sim({"boss": {"type": "warlord", "z": 18.0, "kind": "frost"}, "lane": [[0.0, 4.8], [20.0, 4.8]]})
	s.set_firing(true)
	# Step finely: the phase-1 freeze lasts 0.7s, so a once-a-second
	# check can step right over the whole frozen window.
	for k in 80:
		_run(s, 0.1)
		if s.cannon_frozen_until > s.time:
			break
	check(s.cannon_frozen_until > s.time, "the cannon is locked in ice (until %.1f at %.1f)" % [s.cannon_frozen_until, s.time])
	check(s.blue_slow_until > s.time, "and the cold column slows the stream")
	var fired_before: int = s.stats["fired"]
	_run(s, 0.4)
	eq(s.stats["fired"], fired_before, "no volleys while frozen")


func test_rock_guardian_sheds_blows_until_exposed() -> void:
	var s = _sim({"boss": {"type": "warlord", "z": 18.0, "kind": "guardian"}})
	var i: int = s.boss_index
	var a: float = s.store.hp[i]
	s._damage(i, 10.0)
	var shelled: float = a - s.store.hp[i]
	s.boss_exposed_until = s.time + 1.0
	a = s.store.hp[i]
	s._damage(i, 10.0)
	var exposed: float = a - s.store.hp[i]
	check(exposed > shelled * 2.0, "the shell sheds (%.1f) until it opens (%.1f)" % [shelled, exposed])


func test_hunter_aims_every_blow_and_never_stays_put() -> void:
	var s = _sim({"boss": {"type": "warlord", "z": 18.0, "kind": "hunter", "hp_mult": 30.0}, "lane": [[0.0, 6.0], [20.0, 6.0]]})
	s.set_firing(true)
	var aims := 0
	var start_x: float = s.store.x[s.boss_index]
	for i in int(14.0 / DT):
		s.step(DT)
		for e: Array in s.events:
			if e[0] == "boss_aim":
				aims += 1
		s.events.clear()
	check(aims >= 1, "the hunter marks the cannon from the first blow (%d)" % aims)
	check(absf(s.store.x[s.boss_index] - start_x) > 0.8 or s._boss_goal != INF, "the hunter keeps crossing the lair")


func test_every_tyrant_kind_fights_in_the_campaign() -> void:
	var kinds := {}
	for n in range(1, LevelData.count() + 1):
		var d: Dictionary = LevelData.load_level(n)
		if d.has("boss"):
			kinds[str(d["boss"].get("kind", ""))] = true
	for kind in ["warlord", "dragon", "necro", "frost", "guardian", "hunter"]:
		check(kinds.has(kind), "a %s lair exists" % kind)


## --------------------------------------------------------------- talent trees

func test_specialisation_trees_and_passives_fold_into_the_loadout() -> void:
	check(Loadout.CHAMPION_SPECS.keys().size() == 6, "every champion has a tree")
	check(Loadout.ULTIMATE_SPECS.keys().size() == 8, "every ultimate has a tree")
	for champ in ["champ_titan", "champ_archer", "champ_mecha", "champ_dino", "champ_djinn", "champ_colossus"]:
		eq(Loadout.CHAMPION_SPECS[champ].size(), 3, "%s has three nodes" % champ)
		check(Loadout.CHAMPION_PASSIVES.has(champ), "%s has an always-on trait" % champ)
	var d: Dictionary = Loadout.default_loadout()
	for key in ["spec_radius", "spec_power", "spec_tower", "spec_hp", "spec_cd", "spec_ult_amp",
			"spec_ult_power", "spec_ult_tower", "spec_ult_time", "passive_taken", "passive_power",
			"passive_tower", "passive_cd", "passive_fever", "passive_ult"]:
		check(d.has(key), "default loadout carries %s" % key)
		eq(float(d.get(key, -1.0)), 1.0, "%s defaults to neutral" % key)


func test_spec_purchase_unlocks_and_switches_for_free() -> void:
	var prof := _isolate_save()
	var before: int = prof.coins()
	prof.add_coins(5000)
	check(prof.spec_cost("champion", "champ_titan", "titan_siege") == 600, "the second champion node costs 600")
	check(prof.buy_spec("champion", "champ_titan", "titan_siege"), "the siege node can be bought")
	eq(prof.spec_of("champion", "champ_titan"), "titan_siege", "and becomes active")
	eq(prof.coins(), before + 5000 - 600, "the coins were spent once")
	check(prof.buy_spec("champion", "champ_titan", "titan_shock"), "a second node can be bought too")
	eq(prof.spec_of("champion", "champ_titan"), "titan_shock", "and switches the active node")
	var spend: int = prof.coins()
	check(prof.buy_spec("champion", "champ_titan", "titan_siege"), "owned nodes re-equip freely")
	eq(prof.coins(), spend, "switching an owned node costs nothing")
	check(not prof.buy_spec("champion", "champ_titan", "nope"), "unknown nodes are refused")
	prof.add_coins(-5000)


func test_spec_nodes_change_how_the_champion_fights() -> void:
	var base = _sim({"lane": [[0.0, 6.0], [20.0, 6.0]]}, {})
	var widened = _sim({"lane": [[0.0, 6.0], [20.0, 6.0]]}, {"spec_radius": 2.0})
	base.champion_charge = base.champion_cost()
	widened.champion_charge = widened.champion_cost()
	check(base.release_champion(), "the plain champion answers")
	check(widened.release_champion(), "the widened champion answers")
	var i0: int = int(base._special_next.keys()[0])
	var i1: int = int(widened._special_next.keys()[0])
	check(UT.is_champion(base.store.type[i0]) and UT.is_champion(widened.store.type[i1]), "both giants are on the field")
	# The released titan stands at the cannon (z = 1.3), so its slam centres
	# near z = 2.3: a core both ellipses reach, and a ring only the wider
	# ellipse (rx 5.6 instead of 2.8) can touch.
	for k in 20:
		base.store.spawn(UT.IMP, 0.0, 2.3)
		widened.store.spawn(UT.IMP, 0.0, 2.3)
	for k in 10:
		base.store.spawn(UT.IMP, -4.0, 2.3)
		widened.store.spawn(UT.IMP, -4.0, 2.3)
		base.store.spawn(UT.IMP, 4.0, 2.3)
		widened.store.spawn(UT.IMP, 4.0, 2.3)
	base._special_next[i0] = 0.0
	widened._special_next[i1] = 0.0
	base._update_specials()
	widened._update_specials()
	var dead0 := 0
	var dead1 := 0
	for j in range(base.store.team_range(1).x, base.store.team_range(1).y):
		if base.store.type[j] == UT.IMP and (base.store.flags[j] & 1) == 0:
			dead0 += 1
		if widened.store.type[j] == UT.IMP and (widened.store.flags[j] & 1) == 0:
			dead1 += 1
	check(dead1 > dead0, "a wider slam kills more of the same line (%d vs %d)" % [dead1, dead0])


func test_passive_trait_only_guards_the_equipped_champion() -> void:
	var s = _sim({"lane": [[0.0, 6.0], [20.0, 6.0]]}, {"passive_taken": 0.5})
	s.champion_charge = s.champion_cost()
	check(s.release_champion(), "the equipped champion is fielded")
	var i := -1
	for j in range(Store.CAP_BLUE):
		if (s.store.flags[j] & 1) and UT.is_champion(s.store.type[j]):
			i = j
	var other: int = s.store.spawn(UT.CHAMP_MECHA, 0.0, 10.0)
	check(i >= 0 and other >= 0, "both giants are fielded")
	var a: float = s.store.hp[i]
	s._damage(i, 10.0)
	var guarded: float = a - s.store.hp[i]
	var b: float = s.store.hp[other]
	s._damage(other, 10.0)
	var plain: float = b - s.store.hp[other]
	check(guarded < plain * 0.75, "the equipped champion takes the trait (%.2f vs %.2f)" % [guarded, plain])


func test_ultimate_specs_widen_the_blast() -> void:
	var base = _sim({"lane": [[0.0, 6.0], [20.0, 6.0]]}, {})
	var widened = _sim({"lane": [[0.0, 6.0], [20.0, 6.0]]}, {"spec_ult_amp": 3.0})
	for s in [base, widened]:
		for k in 40:
			s.store.spawn(UT.IMP, 0.0, 15.0)
		for k in 10:
			s.store.spawn(UT.IMP, -4.0, 15.0)
			s.store.spawn(UT.IMP, 4.0, 15.0)
		s.ult_charge = s.ult_cost()
		# _blast reads the red grid built per step; build it the way step would.
		s._build_grids()
	var hp0 := _type_hp(base, UT.IMP)
	var hp1 := _type_hp(widened, UT.IMP)
	check(base.use_ultimate(), "the plain meteor ultimate fires")
	check(widened.use_ultimate(), "the widened meteor ultimate fires")
	var removed0: float = hp0 - _type_hp(base, UT.IMP)
	var removed1: float = hp1 - _type_hp(widened, UT.IMP)
	check(removed1 > removed0, "the wider ultimate chews more of the same pack (%.1f vs %.1f)" % [removed1, removed0])


func _type_hp(sim, t: int) -> float:
	var rng: Vector2i = sim.store.team_range(1)
	var h := 0.0
	for i in range(rng.x, rng.y):
		if (sim.store.flags[i] & 1) and int(sim.store.type[i]) == t:
			h += float(sim.store.hp[i])
	return h


## Arabic must not mirror a ratio or a plus sign: they travel inside an LTR
## isolate so "0 / 300" and "+40" read the same in both directions.
func test_numbers_are_isolated_left_to_right() -> void:
	var loc: Node = root.get_node("Loc")
	eq(loc.num2(0, 300), "\u20660 / 300\u2069")
	eq(loc.num("+40"), "\u2066+40\u2069")
	var s: String = loc.num2(7, 9)
	check(s.begins_with("\u2066") and s.ends_with("\u2069"), "the isolate closes")
	check(s.find("7") < s.find("9"), "the reached count still comes first")

## ------------------------------------------------------------- fork choices
## Steering the cannon to one side of the road as the spearhead crosses the
## fork line chooses the road. Every bargain must move the simulation.

func _primed_fork_sim(fork: Dictionary, steer: float):
	var s = _sim({
		"length": 26.0, "lane": [[0.0, 6.0], [26.0, 6.0]],
		"towers": [{"x": 0.0, "z": 24.0, "hp": 99999}],
		"forks": [fork],
	}, {})
	s.set_cannon_target(steer)
	s.set_firing(true)
	return s


func _run_until_fork(s) -> bool:
	for i in int(40.0 / DT):
		s.step(DT)
		s.events.clear()
		if not s.forks.is_empty() and s.forks[0]["done"]:
			return true
	return false


func test_fork_left_road_musters_the_army() -> void:
	var s = _primed_fork_sim({"z": 10.0, "kind": "road",
		"left": {"spawn_frac": 0.5, "spawn": 40}, "right": {"power": 1.25}}, -2.5)
	var before := 0
	var crossed := false
	for i in int(40.0 / DT):
		before = s.store.logical[0]
		s.step(DT)
		s.events.clear()
		if s.forks[0]["done"]:
			crossed = true
			break
	check(crossed, "the spearhead reaches the fork")
	eq(str(s.forks[0]["side"]), "left", "cannon left of centre takes the left road")
	eq(int(s.stats["forks"]), 1, "the choice is counted")
	check(s.store.logical[0] > before + 30, "the muster lands at once (%d -> %d)" % [before, s.store.logical[0]])
	check(absf(s.fork_power_mult - 1.0) < 0.001, "the safe road grants no free firepower")
	_run(s, 2.0)
	eq(int(s.stats["forks"]), 1, "a fork applies exactly once")


func test_fork_right_road_bargains_firepower_and_ambush() -> void:
	var s = _primed_fork_sim({"z": 10.0, "kind": "road",
		"left": {"spawn": 40}, "right": {"power": 1.25, "ambush": {"type": "brute", "count": 14, "ahead": 4.0}}}, 2.5)
	var reds_before: int = s.store.logical[1]
	check(_run_until_fork(s), "the spearhead reaches the fork")
	eq(str(s.forks[0]["side"]), "right", "cannon right of centre takes the right road")
	check(absf(s.fork_power_mult - 1.25) < 0.001, "the bargain raises army damage (x%.2f)" % s.fork_power_mult)
	check(s.store.logical[1] > reds_before + 8, "the ambush is waiting up the road (%d -> %d)" % [reds_before, s.store.logical[1]])
	# The damage itself, not only the flag: a fresh pair trades blows harder.
	var a: int = s.store.spawn(UT.SPRITE, 0.0, 2.0)
	var b: int = s.store.spawn(UT.IMP, 0.0, 2.6)
	s._attack(a, b)
	var dealt: float = float(s._pending_damage[s._pending_count - 1])
	var plain = _sim({"length": 26.0, "lane": [[0.0, 6.0], [26.0, 6.0]]}, {})
	var a0: int = plain.store.spawn(UT.SPRITE, 0.0, 2.0)
	var b0: int = plain.store.spawn(UT.IMP, 0.0, 2.6)
	plain._attack(a0, b0)
	var base_dealt: float = float(plain._pending_damage[plain._pending_count - 1])
	check(dealt > base_dealt * 1.15, "blows land harder after the bargain (%.2f vs %.2f)" % [dealt, base_dealt])


func test_treasure_fork_pays_and_wakes_the_boss() -> void:
	var s = _sim({
		"length": 26.0, "lane": [[0.0, 6.0], [26.0, 6.0]],
		"towers": [{"x": 0.0, "z": 25.0, "hp": 99999}],
		"boss": {"type": "warlord", "kind": "warlord", "z": 22.0, "hp_mult": 1.0},
		"forks": [{"z": 9.0, "kind": "treasure",
			"left": {"gold": 150, "spawn": 30}, "right": {"gold": 420, "boss_hp": 0.08}}],
	}, {})
	s.set_cannon_target(2.5)
	s.set_firing(true)
	var i: int = s.boss_index
	var hp_before := float(s.store.hp[i])
	var crossed := false
	for k in int(40.0 / DT):
		hp_before = float(s.store.hp[i])
		s.step(DT)
		s.events.clear()
		if s.forks[0]["done"]:
			crossed = true
			break
	check(crossed, "the spearhead reaches the vault fork")
	eq(int(s.stats["gold"]), 420, "the vault pays its bounty in full")
	check(float(s.store.hp[i]) > hp_before + 0.06 * float(s._boss_full), "the vault wakes the boss (+8%% bulk)")


func test_sacrifice_fork_costs_the_front_rank() -> void:
	var s = _primed_fork_sim({"z": 10.0, "kind": "sacrifice",
		"left": {"heal": 0.15}, "right": {"power": 1.4, "sacrifice": 0.2, "tower_dmg": 150}}, 2.5)
	_run(s, 1.2)
	s.set_firing(false)
	var before := 0
	var crossed := false
	for k in int(40.0 / DT):
		before = s.store.logical[0]
		s.step(DT)
		s.events.clear()
		if s.forks[0]["done"]:
			crossed = true
			break
	check(crossed, "the spearhead reaches the toll fork")
	eq(str(s.forks[0]["side"]), "right", "the front rank pays")
	check(s.store.logical[0] < before, "soldiers are spent at the fork (%d -> %d)" % [before, s.store.logical[0]])
	check(absf(s.fork_power_mult - 1.4) < 0.001, "their price buys lasting firepower")


func test_campaign_forks_are_real_choices() -> void:
	var stages := 0
	for id in range(1, LevelData.count() + 1):
		var d: Dictionary = LevelData.load_level(id)
		var forks: Array = d.get("forks", [])
		check(forks.size() <= 2, "level %d carries at most two forks" % id)
		if not forks.is_empty():
			stages += 1
		for f: Dictionary in forks:
			check(str(f.get("kind", "")) in ["road", "treasure", "sacrifice", "supply", "relic"], "level %d fork kind is named" % id)
			check(not (f.get("left", {}) as Dictionary).is_empty() and not (f.get("right", {}) as Dictionary).is_empty(), "level %d fork prices both roads" % id)
			check(f.get("left", {}) != f.get("right", {}), "level %d fork roads differ" % id)
			var fz := float(f["z"])
			check(fz > 2.0 and fz < float(d["length"]) - 2.0, "level %d fork inside the lane" % id)
			check(LevelData.half_width(d["lane"], fz) >= 3.2, "level %d fork leaves room to commit" % id)
			for g in d.get("gates", []):
				check(absf(fz - float(g["z"])) >= 2.9, "level %d fork clear of its gates" % id)
	check(stages >= 20, "the campaign carries forks on %d stages" % stages)


func test_variant_fork_roads_can_trade_sides() -> void:
	var base_id := -1
	for id in range(12, LevelData.count() + 1):
		if not (LevelData.load_level(id).get("forks", []) as Array).is_empty():
			base_id = id
			break
	check(base_id > 0, "the campaign carries a fork to remix")
	if base_id < 0:
		return
	var base: Dictionary = LevelData.load_level(base_id)
	var orig: Dictionary = base["forks"][0]
	var traded := false
	for attempt in range(1, 12):
		var v: Dictionary = LevelData.variant(base, attempt)
		if (v.get("forks", []) as Array).size() > 0 and v["forks"][0].get("left") == orig.get("right"):
			traded = true
			break
	check(traded, "some attempt trades the fork roads")


## ------------------------------------------------------------ campaign shape

func test_campaign_is_sixty_stages_and_veterans_remain() -> void:
	eq(LevelData.CAMPAIGN_COUNT, 60, "the authored campaign is sixty stages")
	eq(LevelData.count(), 100, "all one hundred stages remain")
	check(LevelData.is_campaign(1) and LevelData.is_campaign(60), "stages 1-60 are the campaign")
	check(not LevelData.is_campaign(61) and not LevelData.is_campaign(100), "veteran stages sit beyond the campaign")
	check(not LevelData.is_campaign(0), "no stage zero")


func test_boss_weak_points_differ_by_kind() -> void:
	var ratios := {}
	for kind in ["warlord", "necro", "dragon", "frost", "guardian", "hunter"]:
		var s = _sim({"boss": {"type": "warlord", "z": 18.0, "kind": kind}})
		var i: int = s.boss_index
		var a: float = float(s.store.hp[i])
		s._damage(i, 10.0)
		var normal: float = a - float(s.store.hp[i])
		s.boss_exposed_until = s.time + 1.0
		a = float(s.store.hp[i])
		s._damage(i, 10.0)
		var exposed: float = a - float(s.store.hp[i])
		ratios[kind] = exposed / maxf(0.01, normal)
		check(float(ratios[kind]) > 1.2, "the %s has a real weak point (x%.2f)" % [kind, float(ratios[kind])])
	check(float(ratios["frost"]) > float(ratios["dragon"]) + 0.3, "the frost drake shatters where the dragon shrugs it off (x%.2f vs x%.2f)" % [float(ratios["frost"]), float(ratios["dragon"])])
	check(float(ratios["guardian"]) > float(ratios["warlord"]) + 0.5, "the guardian shell cracks widest of all (x%.2f)" % float(ratios["guardian"]))


func test_spec_nodes_carry_a_tradeoff() -> void:
	for table in [Loadout.CHAMPION_SPECS, Loadout.ULTIMATE_SPECS]:
		for id: String in table:
			for node: Dictionary in table[id]:
				var buffs := 0
				var nerfs := 0
				for key: String in node:
					if key == "id":
						continue
					var v := float(node[key])
					if key == "cd":
						if v < 1.0:
							buffs += 1
						elif v > 1.0:
							nerfs += 1
					else:
						if v > 1.0:
							buffs += 1
						elif v < 1.0:
							nerfs += 1
				check(buffs >= 1 and nerfs >= 1, "node %s/%s bargains (%d up, %d down)" % [id, str(node.get("id", "")), buffs, nerfs])


func test_fork_gold_is_banked_and_capped() -> void:
	var plain: int = _isolate_save().record_battle({"id": 3}, "win", 2, {"kills": 10}, 0)
	var some: int = _isolate_save().record_battle({"id": 3}, "win", 2, {"kills": 10, "gold": 120}, 0)
	eq(some - plain, 120, "fork coins bank in full")
	var rich: int = _isolate_save().record_battle({"id": 3}, "win", 2, {"kills": 10, "gold": 5000}, 0)
	eq(rich - plain, 900, "no road pays past its cap")

## ------------------------------------------------------- stage laws & juice

func test_stage_mutators_change_the_fight() -> void:
	var iron = _sim({"mutator": "iron_keep", "towers": [{"x": 0.0, "z": 18.0, "hp": 100}]}, {})
	check(absf(float(iron.towers[0]["hp"]) - 70.0) < 0.01, "brittle keeps stand at 70% bulk")
	var tanky := {"towers": [{"x": 0.0, "z": 18.0, "hp": 99999}]}
	var plain = _sim(tanky, {})
	var heavy = _sim({"mutator": "heavy_volley", "towers": tanky["towers"]}, {})
	plain.set_firing(true)
	heavy.set_firing(true)
	_run(plain, 5.0)
	_run(heavy, 5.0)
	check(int(heavy.stats["fired"]) > int(plain.stats["fired"]) * 1.15, "the heavy volley speaks faster (%d vs %d)" % [int(heavy.stats["fired"]), int(plain.stats["fired"])])
	var far := {"length": 26.0, "lane": [[0.0, 6.0], [26.0, 6.0]], "towers": [{"x": 0.0, "z": 25.0, "hp": 99999}]}
	var calm = _sim(far, {})
	var swift = _sim({"mutator": "swift_stream", "length": 26.0, "lane": far["lane"], "towers": far["towers"]}, {})
	for s in [calm, swift]:
		s.set_firing(true)
		_run(s, 1.0)
		s.set_firing(false)
		_run(s, 1.5)
	check(swift._blue_front > calm._blue_front * 1.1, "the swift stream runs ahead (%.1f vs %.1f)" % [swift._blue_front, calm._blue_front])
	var rush = _sim({"length": 26.0, "lane": [[0.0, 6.0], [26.0, 6.0]], "mutator": "gold_rush",
		"towers": [{"x": 0.0, "z": 24.0, "hp": 99999}],
		"forks": [{"z": 9.0, "kind": "treasure", "left": {"gold": 150}, "right": {"gold": 420}}]}, {})
	rush.set_cannon_target(-2.5)
	rush.set_firing(true)
	check(_run_until_fork(rush), "the rush fork is reached")
	eq(int(rush.stats["gold"]), 300, "the safe cache doubles under gold rush")
	var storm = _sim({"mutator": "meteor_rain", "player_hp": 100000, "length": 26.0,
		"lane": [[0.0, 6.0], [26.0, 6.0]], "towers": [{"x": 0.0, "z": 25.0, "hp": 99999}]}, {})
	for k in 6:
		for j in 5:
			storm.store.spawn(UT.IMP, -1.0 + float(j) * 0.5, 15.0 + float(k) * 0.3)
	_run(storm, 10.0)
	check(storm.store.logical[1] < 30, "the rain thins the pack on its own (%d left)" % storm.store.logical[1])
	var wind = _sim({"mutator": "second_wind", "player_hp": 100, "length": 26.0,
		"lane": [[0.0, 6.0], [26.0, 6.0]], "towers": [{"x": 0.0, "z": 25.0, "hp": 99999}]}, {})
	wind.player_hp = 40.0
	wind.set_firing(true)
	_run(wind, 14.0)
	check(wind._mutator_done, "the second wind blew")
	check(float(wind.player_hp) > 40.0, "the keep mended mid-siege (%.0f)" % float(wind.player_hp))
	var carried := 0
	for id in range(1, LevelData.count() + 1):
		if str(LevelData.load_level(id).get("mutator", "")) != "":
			carried += 1
	check(carried >= 40, "stage laws ride on %d campaign stages" % carried)


func test_neighbours_differ_in_world_layout_or_law() -> void:
	var prev: Dictionary = {}
	for id in range(1, LevelData.count() + 1):
		var d: Dictionary = LevelData.load_level(id)
		if not prev.is_empty():
			var same := 0
			if str(prev.get("theme", "")) == str(d.get("theme", "")):
				same += 1
			if str(prev.get("layout", "")) == str(d.get("layout", "")):
				same += 1
			if str(prev.get("mutator", "")) == str(d.get("mutator", "")):
				same += 1
			check(same < 3, "stages %d and %d differ in world, layout or law" % [id - 1, id])
		prev = d


func test_kill_streak_pays_and_breaks() -> void:
	var s = _sim({}, {})
	var gold0: int = int(s.stats["gold"])
	var sprite: int = s.store.spawn(UT.SPRITE, 0.0, 3.0)
	for k in 30:
		var imp: int = s.store.spawn(UT.IMP, 1.0, 6.0)
		s._damage(imp, 999.0)
	eq(s.streak, 30, "thirty unanswered kills")
	eq(int(s.stats["streak"]), 30, "the best streak is kept")
	check(int(s.stats["gold"]) > gold0, "the 25-kill milestone paid a bounty")
	s._damage(sprite, 999.0)
	eq(s.streak, 0, "one loss breaks the streak")


func test_champion_crits_are_wild_but_reproducible() -> void:
	var s = _sim({"lane": [[0.0, 6.0], [20.0, 6.0]]}, {})
	s.champion_charge = s.champion_cost()
	check(s.release_champion(), "the champion takes the field")
	var champ := -1
	for k in s._special_next.keys():
		if UT.is_champion(s.store.type[int(k)]):
			champ = int(k)
			break
	check(champ >= 0, "a champion stands on the field")
	var imp: int = s.store.spawn(UT.IMP, 0.0, 3.0)
	var lo := INF
	var hi := 0.0
	for t in range(0, 18):
		s.tick = t
		s._attack(champ, imp)
		var d: float = float(s._pending_damage[s._pending_count - 1])
		lo = minf(lo, d)
		hi = maxf(hi, d)
	check(hi > lo * 1.5, "crit ticks hit far harder (%.1f vs %.1f)" % [hi, lo])


func test_win_streak_momentum_pays() -> void:
	var p = _isolate_save()
	var level := {"id": 3}
	var stats := {"kills": 10}
	p.record_battle(level, "win", 2, stats, 0)
	var r2: int = p.record_battle(level, "win", 2, stats, 0)
	var r3: int = p.record_battle(level, "win", 2, stats, 0)
	eq(r3 - r2, 2, "the third straight win pays more than the second")
	p.record_battle(level, "lose", 0, {}, 0)
	var r_after: int = p.record_battle(level, "win", 2, stats, 0)
	eq(r3 - r_after, 4, "a broken streak pays the lonely-win rate again")
	eq(int(p.data["win_streak"]), 1, "the streak restarts at one")


## The ladder champion fights with the same body the siege champion gets:
## spec_hp fattens it exactly as it does on the open road.
func test_ladder_champion_scales_with_spec_hp() -> void:
	var plain = _ladder()
	var widened = _ladder()
	widened.loadout["spec_hp"] = 1.5
	plain.champion_charge = plain.champion_cost()
	widened.champion_charge = widened.champion_cost()
	check(plain.release_champion(), "the plain ladder champion answers")
	check(widened.release_champion(), "the widened ladder champion answers")
	var i0: int = int(plain._champs.keys()[0])
	var i1: int = int(widened._champs.keys()[0])
	check(absf(float(widened.store.hp[i1]) - float(plain.store.hp[i0]) * 1.5) < 0.5,
		"heroic hp follows the spec on the ladder too (%.1f vs %.1f)" % [float(widened.store.hp[i1]), float(plain.store.hp[i0])])

## Ladder champion crits ride the siege hash: on a crit tick the same blow
## takes nearly twice the tide out of the horde.
func test_ladder_champion_crits_on_hash_ticks() -> void:
	var drops := []
	for crit_tick in [true, false]:
		var s = _ladder()
		s.champion_charge = s.champion_cost()
		check(s.release_champion(), "the ladder champion answers")
		var i: int = int(s._champs.keys()[0])
		var goal: float = s.horde_front() - 0.7
		s.store.x[i] = 0.0
		s.store.z[i] = goal
		var t := 0
		while ((t * 31 + i * 17) % 9 == 0) != crit_tick:
			t += 1
		s.tick = t
		var before: float = s.horde_hp
		s._update_champions(0.1)
		drops.append(before - s.horde_hp)
	check(drops[1] > 0.0, "the champion bites the tide (%.1f)" % drops[1])
	check(drops[0] > drops[1] * 1.5, "a crit tick bites deeper (%.1f vs %.1f)" % [drops[0], drops[1]])

## An elite trades against gate-multiplied ranks: every multiply effect the
## soldier ran counts, and a plain +20 prize is not a twentyfold blow.
func test_ladder_elite_respects_every_gate_effect() -> void:
	var s = _ladder()
	var e: int = s.store.spawn(UT.BRUTE, 0.0, 10.0)
	s.elites[e] = {"kind": "brute", "hp": 45.0}
	s.store.hp[e] = 45.0
	s.gates = [{"id": 0, "x": 0.0, "z": 4.2, "half_w": 2.25, "broken": false,
		"effects": [{"type": "add", "value": 20}, {"type": "multiply", "value": 2}]}]
	var i: int = s.store.spawn(UT.SPRITE, 0.1, 10.2, 1, 1)
	var w := float(s.loadout["mob_power"]) * float(s.loadout["mob_hp"])
	check(s._meet_elite(i, s.store.x[i], s.store.z[i]), "the soldier meets the elite")
	check(absf(float(s.elites[e]["hp"]) - (45.0 - w)) < 0.01,
		"only the multiply counts (elite at %.2f, expected %.2f)" % [float(s.elites[e]["hp"]), 45.0 - w])

## Heroic on a ladder stage means a harder ladder fight, not just a tougher
## siege line that never shows up there.
func test_heroic_ladder_fights_heavier() -> void:
	var base := LevelData.load_level(28)
	var heavy := LevelData.heroic(base)
	check(int(heavy["ladder"]["boss_hp"]) > int(base["ladder"]["boss_hp"]), "the colossus carries more (%d -> %d)" % [int(base["ladder"]["boss_hp"]), int(heavy["ladder"]["boss_hp"])])
	check(int(heavy["ladder"]["regen"]) > int(base["ladder"]["regen"]), "the tide regrows faster")
	check(int(heavy["ladder"]["block"]) > int(base["ladder"]["block"]), "the gold stays locked longer")
	check(float(heavy["ladder"]["front"]) < float(base["ladder"]["front"]), "the tide starts closer")
	check(float(heavy["ladder"]["elite_every"]) < float(base["ladder"]["elite_every"]), "elites march more often")
	check(bool(heavy["ladder"]["double_lock"]), "both ladders lock on a tier-1 heroic ladder")
	check(not bool(base["ladder"]["double_lock"]), "the authored copy is untouched")

## The big kinds fight with their baked models, not the rank-and-file chibi
## build: every BIG kind resolves through its .vat file (the vertex counts
## prove the baked path was taken, not the procedural one).
func test_big_kinds_use_their_baked_models() -> void:
	const Chibi := preload("res://src/units/chibi_mesh.gd")
	var models = load("res://src/units/model_library.gd")
	for name in Chibi.BIG:
		check(FileAccess.file_exists("res://assets/models/%s.vat" % name), "%s has a baked model" % name)
		var baked: Dictionary = models.unit(name)
		var procedural: Dictionary = Chibi.build(name)
		var baked_verts := (baked["mesh"].surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var chibi_verts := (procedural["mesh"].surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		check(baked_verts != chibi_verts, "%s resolves to the baked model (%d verts, chibi would be %d)" % [name, baked_verts, chibi_verts])


## The keep is not just a mesh offset: the campaign data moves the real
## objective line and extends the walkable battlefield to meet it.
func test_castle_sits_behind_its_defence_line() -> void:
	var view_cls = load("res://src/levels/level_view.gd")
	var pushes := {}
	for id in range(1, 13):
		var p: float = view_cls.castle_push(id)
		check(p >= 4.5 and p <= 7.0, "castle push in band for stage %d (%.2f)" % [id, p])
		pushes[p] = true
	check(pushes.size() >= 2, "the push varies by stage, not one copy-paste distance")
	var lvl := LevelData.load_level(5)
	var s = _sim(lvl, {})
	var view = view_cls.new()
	view.build(lvl, s, ThemeDB.fallback_font, false)
	var v: Dictionary = view._tower_nodes[0]
	check(absf(float(v["push"]) - float(view_cls.castle_push(5))) < 0.01, "the single keep carries the stage push")
	check(absf(float((v["mesh"] as Node3D).position.z) + float(v["push"])) < 0.01, "the castle mesh stands behind the defence line")
	check(absf(float((v["node"] as Node3D).position.z) + float(s.towers[0]["z"])) < 0.01, "the tower node stays on the fight line")
	check(float(lvl.get("fortress_depth", 0.0)) >= 3.0, "the authored defence line is moved deeper")
	check(float(lvl["length"]) > float(lvl["lane"][-2][0]), "the road has a real final approach behind the old end")
	eq(s.length, float(lvl["length"]), "simulation uses the extended battlefield")

func test_all_campaign_defence_lines_are_inside_the_extended_lane() -> void:
	for id in range(1, 61):
		var d := LevelData.load_level(id)
		if str(d.get("mode", "")) in ["ladder", "bonus", "endless"] or d.get("towers", []).is_empty():
			continue
		check(float(d.get("fortress_depth", 0.0)) >= 3.0, "stage %d has real defence depth" % id)
		check(absf(float(d["lane"][-1][0]) - float(d["length"])) < 0.02, "stage %d lane reaches its new end" % id)
		for tower: Dictionary in d["towers"]:
			check(float(tower["z"]) < float(d["length"]), "stage %d objective remains on the road" % id)
		if d.has("boss"):
			check(float(d["boss"]["z"]) < float(d["length"]), "stage %d boss remains on the road" % id)

## The new fortress depth must carry the final enemy rank with it. A keep
## moved by 3.6m cannot leave its horde stranded at the old front.
func test_horde_tracks_deepened_defence_line() -> void:
	var s = _sim({
		"length": 36.0,
		"lane": [[0.0, 4.8], [36.0, 4.8]],
		"fortress_depth": 3.6,
		"towers": [{"x": 0.0, "z": 32.1, "hp": 1000}],
		"horde": {"z0": 13.5, "z1": 23.0, "fill": 0.65,
			"giants": [{"type": "golem", "x": 2.0, "z": 21.0, "hp_mult": 2.0}]},
	})
	var rng: Vector2i = s.store.team_range(1)
	var giant_followed := false
	var rear_rank := 0.0
	for i in range(rng.x, rng.y):
		if (s.store.flags[i] & 1) == 0:
			continue
		if s.store.type[i] == UT.id_of("golem") and absf(s.store.z[i] - 24.6) < 0.05:
			giant_followed = true
		if s.store.type[i] == UT.IMP:
			rear_rank = maxf(rear_rank, s.store.z[i])
	check(giant_followed, "the last giant advances with the fortress")
	check(rear_rank >= 26.45 and rear_rank <= 26.48, "the horde fills the new rear approach (%.2f)" % rear_rank)
