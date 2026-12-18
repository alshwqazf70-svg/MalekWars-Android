class_name BattleController
extends Node3D

var stage_id: String = ""
var march_id: String = ""
var raid_id: String = ""
var biome: String = "meadow"
# Standalone probes default to siege; configured battles derive it from the stage.
var siege_enabled := true
var formation_style := "balanced"
var player_units: Array = []
var enemy_units: Array = []
var brains: Array = []
# Shared spatial index, rebuilt every tick from the same two arrays the brains
# already hold so a lookup never sees a different set of soldiers.
var unit_grid := UnitGrid.new()
var rng := RandomNumberGenerator.new()
var running := false
var ended := false
var time_acc := 0.0
var speed := 1.0
var spawn_plan_player: Dictionary = {}
var spawn_plan_enemy: Dictionary = {}
var deploy_heroes: Array = []
var initial_player := 0
var player_spawned: Dictionary = {}
var player_dead: Dictionary = {}
var camera: IsoCamera
var world_root: Node3D
var hud: BattleHUD
var rally := Vector3(-6, 0, 0)
# Tactical areas on this battlefield (hill / forest / marsh). They deform the
# terrain mesh AND drive TerrainRules, so orders and damage match what is drawn.
var terrain_features: Array = []
var rally_flag: Node3D
var gate_breached: bool = false
var gate_debris_spawned: bool = false
var wall_north_breached: bool = false
var wall_south_breached: bool = false
var wall_north_debris_spawned: bool = false
var wall_south_debris_spawned: bool = false
var tower_debris_ids: Dictionary = {}
var tower_cooldowns: Dictionary = {}
var obstacle_waypoints: Dictionary = {}
var _proj_pool: Array = []

signal battle_over(result: Dictionary)


func configure(cfg: Dictionary) -> void:
	stage_id = str(cfg.get("stage_id", "c1s1"))
	march_id = str(cfg.get("march_id", ""))
	raid_id = str(cfg.get("raid_id", ""))
	formation_style = str(cfg.get("formation", "balanced"))
	if formation_style not in ["balanced", "guard", "assault"]:
		formation_style = "balanced"
	var st: Dictionary = Catalog.stage(stage_id)
	biome = str(cfg.get("biome", st.get("biome", "meadow")))
	# Weather is opt-in per stage; clear keeps the baseline balance.
	SkyWeather.set_weather(str(cfg.get("weather", "clear")))
	siege_enabled = bool(cfg.get("siege", biome == "fortress"))
	var planned: Dictionary = cfg.get("player", st.get("player", {"swordsman": 6}))
	spawn_plan_player = {}
	var from_march: bool = cfg.has("march_id") or cfg.has("player")
	for k in planned.keys():
		var want := int(planned[k])
		if from_march and cfg.has("march_id"):
			if want > 0:
				spawn_plan_player[k] = want
			continue
		var have := GameState.army_count(str(k))
		var n := mini(want, have)
		if n > 0:
			spawn_plan_player[k] = n
	if spawn_plan_player.is_empty() and not (from_march and cfg.has("march_id")):
		var home := GameState.army_count("swordsman")
		if home > 0:
			spawn_plan_player = {"swordsman": home}
	spawn_plan_enemy = cfg.get("enemy", st.get("enemy", {"bandit": 4}))
	var requested_heroes: Array = cfg.get("heroes", GameState.available_selected_heroes())
	deploy_heroes = []
	for hid_v in requested_heroes:
		if GameState.is_active_hero(str(hid_v)) and bool(GameState.heroes_state.get(str(hid_v), {}).get("unlocked", false)) and not deploy_heroes.has(str(hid_v)) and (cfg.has("march_id") or not GameState.hero_is_away(str(hid_v))):
			deploy_heroes.append(str(hid_v))
		if deploy_heroes.size() >= 3:
			break


func _enter_tree() -> void:
	if App != null and App.pending_battle.size() > 0:
		configure(App.pending_battle)


func _ready() -> void:
	rng.seed = GameState.runtime_seed("battle|%s|%s|%s|%s" % [stage_id, march_id, raid_id, biome])
	MeshFactory.set_quality(GameState.quality())
	MeshFactory.reset_torch_budget(8)
	world_root = Node3D.new()
	add_child(world_root)
	# The battlefield is levelled around its own centre (the palisade ring at
	# 1,5 / 0) instead of the world origin: the old 9 m radius fade made deployed
	# squads float or sink wherever the arena rim met the hills. The flatten stays
	# active for the whole battle so runtime height queries match the built mesh.
	_build_terrain_features(hash("%s|%s|%s|%s" % [stage_id, march_id, raid_id, biome]))
	_apply_terrain_deformation()
	TerrainFactory.set_arena_flatten(Vector2(1.5, 0.0), 13.5)
	EnvironmentBuilder.build(world_root, biome, Vector2(22, 16), GameState.quality(), rng)
	EnvironmentBuilder.add_battle_features(world_root, terrain_features, GameState.quality(), rng, biome)
	var arena := MeshFactory.make_palisade_ring(11.5, 8.2, 24 if GameState.quality() == "low" else 32, 1.25)
	arena.name = "battle_pen"
	arena.position = Vector3(1.5, 0, 0)
	world_root.add_child(arena)
	camera = IsoCamera.new()
	# Bring the action closer to the battlefield: the previous high angle
	# made mounted units and siege engines occupy too few pixels on phones.
	camera.distance = 20.0
	camera.min_distance = 8.0
	camera.height_ratio = 0.78
	camera.fov = 46.0
	camera.bounds = Rect2(-16, -12, 32, 24)
	camera.focus = Vector3(0, 0, 0)
	camera.set_home(camera.focus, camera.distance)
	camera.double_tap_recenter = false
	camera.terrain_biome = biome
	add_child(camera)
	camera.world_tapped.connect(_on_tap)
	_spawn_side(spawn_plan_player, 0, Vector3(-8, 0, 0), deploy_heroes)
	var st: Dictionary = Catalog.stage(stage_id)
	var eh: Array = st.get("enemy_heroes", [])
	_spawn_side(spawn_plan_enemy, 1, Vector3(8, 0, 0), eh)
	if raid_id != "":
		_spawn_ai_raid_support()
		_spawn_home_fortifications()
		_spawn_home_watchtower()
	gate_breached = false
	gate_debris_spawned = false
	wall_north_breached = false
	wall_south_breached = false
	wall_north_debris_spawned = false
	wall_south_debris_spawned = false
	tower_debris_ids.clear()
	tower_cooldowns.clear()
	if siege_enabled:
		_spawn_siege_defenses()
	initial_player = 0
	for player in player_units:
		if not player.has_meta("ai_ally") and not player.is_structure:
			initial_player += player.squad_size if not player.is_hero else 1
	hud = BattleHUD.new()
	add_child(hud)
	hud.setup(self)
	rally_flag = MeshFactory.make_flag(MeshFactory.PLAYER)
	rally_flag.position = _grounded(rally)
	world_root.add_child(rally_flag)
	running = true
	AudioManager.ensure()


func ground_height_at(x: float, z: float) -> float:
	return TerrainFactory.height_at(x, z, biome)


func _grounded(p: Vector3) -> Vector3:
	return Vector3(p.x, ground_height_at(p.x, p.z), p.z)


func _build_terrain_features(seed_val: int) -> void:
	# Deterministic per stage: the same stage always fights on the same field.
	# The authoring layout below is nudged by the stage seed, never randomised
	# per run, so replays and tests stay reproducible.
	var frng := RandomNumberGenerator.new()
	frng.seed = seed_val
	var layout := [
		{"kind": TerrainRules.Kind.HILL, "center": Vector2(1.5, -7.5), "radius": 4.2},
		{"kind": TerrainRules.Kind.FOREST, "center": Vector2(-6.0, 6.5), "radius": 3.6},
		{"kind": TerrainRules.Kind.FOREST, "center": Vector2(8.5, -5.0), "radius": 3.2},
		{"kind": TerrainRules.Kind.MARSH, "center": Vector2(1.5, 7.0), "radius": 2.8},
	]
	terrain_features = []
	for entry in layout:
		var center: Vector2 = entry["center"]
		var jitter := Vector2(frng.randf_range(-0.8, 0.8), frng.randf_range(-0.8, 0.8))
		terrain_features.append({
			"kind": int(entry["kind"]),
			"center": center + jitter,
			"radius": float(entry["radius"]),
		})


func _apply_terrain_deformation() -> void:
	# Hills rise and marshes dip inside the levelled arena. TerrainFactory takes
	# plain strings so the mesh layer never depends on the combat rules.
	var deform: Array = []
	for f in terrain_features:
		match int(f["kind"]):
			TerrainRules.Kind.HILL:
				deform.append({"kind": "hill", "center": f["center"], "radius": float(f["radius"]), "height": 1.15})
			TerrainRules.Kind.MARSH:
				deform.append({"kind": "marsh", "center": f["center"], "radius": float(f["radius"]), "depth": 0.42})
			_:
				pass
	TerrainFactory.set_battle_features(deform)


func terrain_kind_at(x: float, z: float) -> int:
	return TerrainRules.kind_at(x, z, biome, terrain_features)


func terrain_speed_scale(unit: UnitActor) -> float:
	if unit == null or not is_instance_valid(unit):
		return 1.0
	return TerrainRules.speed_scale(terrain_kind_at(unit.global_position.x, unit.global_position.z), unit.role)


func _exit_tree() -> void:
	TerrainFactory.clear_arena_flatten()
	TerrainFactory.clear_battle_features()


func _spawn_ai_raid_support() -> void:
	# A real, separately-accounted AI unit fights on our side. It is never
	# added to the player's army and cannot produce player casualties.
	var partner := str(GameState.ai_diplomacy.get("partner", ""))
	if GameState.building_level("alliance") <= 0 or not GameState.AI_PARTNERS.has(partner):
		return
	var unit_id := "archer" if partner == "cedar" else ("shieldguard" if partner == "quarry" else "spearman")
	var stats: Dictionary = Catalog.units.get(unit_id, {}).duplicate(true)
	if stats.is_empty():
		return
	var ally := UnitActor.new()
	ally.set_meta("ai_ally", partner)
	ally.position = Vector3(-8.0, ground_height_at(-8.0, 5.0), 5.0)
	ally.formation_slot = ally.position
	ally.has_formation_slot = true
	ally.setup(unit_id, 0, stats, rng)
	ally.set_squad_size(GameState.ai_support_size(partner))
	ally.battle = self
	ally.rally = ally.position
	ally.died.connect(_on_died)
	world_root.add_child(ally)
	player_units.append(ally)
	brains.append(UnitBrain.new(ally, player_units, enemy_units, self))


func _spawn_home_fortifications() -> void:
	var level := clampi(GameState.building_level("walls"), 0, 10)
	if level <= 0:
		return
	var entries := [
		{"id": "wall_north", "building": "walls", "pos": Vector3(-4.8, 0, -4.8), "hp": 180.0 + 100.0 * level},
		{"id": "gate", "building": "gate", "pos": Vector3(-4.8, 0, 0), "hp": 250.0 + 140.0 * level},
		{"id": "wall_south", "building": "walls", "pos": Vector3(-4.8, 0, 4.8), "hp": 180.0 + 100.0 * level},
	]
	for entry in entries:
		var structure := UnitActor.new()
		structure.position = _grounded(entry["pos"])
		structure.setup_structure(str(entry["id"]), float(entry["hp"]), str(entry["building"]))
		structure.team = 0
		structure.battle = self
		structure.died.connect(_on_died)
		world_root.add_child(structure)
		player_units.append(structure)


func _home_gate() -> UnitActor:
	if raid_id == "" or gate_breached:
		return null
	for unit in player_units:
		if is_instance_valid(unit) and unit.alive and unit.is_structure and unit.def_id == "gate":
			return unit
	return null


func _spawn_home_watchtower() -> void:
	var level := clampi(GameState.building_level("watchtower"), 0, 10)
	if level <= 0:
		return
	var tower := UnitActor.new()
	tower.position = _grounded(Vector3(-5.4, 0, -5.0))
	tower.setup_structure("watchtower_home", 300.0 + 80.0 * float(level), "watchtower")
	tower.team = 0
	tower.set_meta("tower_damage", 9.0 + 2.0 * float(level))
	tower.battle = self
	tower.died.connect(_on_died)
	world_root.add_child(tower)
	player_units.append(tower)


func _spawn_siege_defenses() -> void:
	# The enemy fortification is a real combat objective. Siege units prefer it;
	# ordinary troops still engage defenders before attempting the gate.
	var defenses: Array[Dictionary] = [
		{"id": "wall_north", "building": "walls", "hp": 620.0, "pos": Vector3(4.8, 0, -4.8)},
		{"id": "gate", "building": "gate", "hp": 980.0, "pos": Vector3(4.8, 0, 0)},
		{"id": "wall_south", "building": "walls", "hp": 620.0, "pos": Vector3(4.8, 0, 4.8)},
		{"id": "watchtower_north", "building": "watchtower", "hp": 460.0, "pos": Vector3(5.4, 0, -8.0)},
		{"id": "watchtower_south", "building": "watchtower", "hp": 460.0, "pos": Vector3(5.4, 0, 8.0)},
	]
	for entry in defenses:
		var structure := UnitActor.new()
		structure.position = _grounded(entry["pos"])
		structure.setup_structure(str(entry["id"]), float(entry["hp"]), str(entry["building"]))
		structure.battle = self
		structure.died.connect(_on_died)
		world_root.add_child(structure)
		enemy_units.append(structure)
	# Two braced, hook-topped assault ladders provide the flank route for cavalry.
	for lane in [-4.8, 4.8]:
		var ladder := MeshFactory.make_assault_ladder()
		ladder.position = _grounded(Vector3(4.45, 0, lane))
		ladder.rotation_degrees.z = -7.0
		world_root.add_child(ladder)


func _spawn_side(plan: Dictionary, team: int, origin: Vector3, hero_ids: Array) -> void:
	var i := 0
	var role_counts: Dictionary = {}
	var cap := 22 if GameState.quality() != "low" else 14
	var valid_plan := {}
	for key in plan.keys():
		if Catalog.units.has(key) and int(plan[key]) > 0:
			valid_plan[str(key)] = int(plan[key])
	var allocations := CombatMath.allocate_squads(valid_plan, cap)
	for k in allocations.keys():
		var n := int(allocations[k])
		for j in n:
			var stats: Dictionary = Catalog.units.get(k, {}).duplicate()
			if stats.is_empty():
				continue
			var role := str(stats.get("role", "infantry"))
			if team == 0:
				stats["hp"] = float(stats["hp"]) * GameState.unit_stat_bonus(role, "hp")
				stats["atk"] = float(stats["atk"]) * GameState.unit_stat_bonus(role, "atk")
				stats["def"] = float(stats["def"]) * GameState.unit_stat_bonus(role, "def")
				if raid_id != "":
					stats["def"] *= 1.0 + 0.05 * float(mini(10, GameState.building_level("walls")))
			if str(k) in ["dragon", "giant"]:
				stats["is_boss"] = true
			var u := UnitActor.new()
			var role_index := int(role_counts.get(role, 0))
			role_counts[role] = role_index + 1
			var slot := _formation_position(role, team, origin, role_index, str(k))
			slot.y = ground_height_at(slot.x, slot.z)
			u.position = slot
			u.formation_slot = slot
			u.has_formation_slot = true
			u.setup(k, team, stats, rng)
			u.set_squad_size(CombatMath.squad_members(int(valid_plan[k]), n, j))
			u.battle = self
			u.rally = slot
			u.died.connect(_on_died)
			if team == 0:
				player_spawned[k] = int(player_spawned.get(k, 0)) + 1
			world_root.add_child(u)
			var brain
			if bool(stats.get("is_boss", false)) or k in ["dragon", "giant"]:
				u.is_boss = true
				u.skill_cd = 3.0
				brain = BossBrain.new(u, _allies(team), _enemies(team), self)
			else:
				brain = UnitBrain.new(u, _allies(team), _enemies(team), self)
			brains.append(brain)
			if team == 0:
				player_units.append(u)
			else:
				enemy_units.append(u)
			i += 1
	var hi := 0
	for hid in hero_ids:
		if hid == null or str(hid) == "":
			continue
		if team == 0 and not bool(GameState.heroes_state.get(hid, {}).get("unlocked", false)):
			continue
		if team == 0 and not GameState.is_active_hero(str(hid)):
			continue
		var hero := Hero.new()
		# Enemy leaders do not borrow the player's equipment or progression.
		var hero_state: Dictionary = GameState.heroes_state.get(hid, {}) if team == 0 else {"level": 3, "xp": 0, "gear": {}}
		hero.from_state(str(hid), hero_state)
		if team != 0:
			var chapter := 1
			var st: Dictionary = Catalog.stage(stage_id)
			if not st.is_empty():
				chapter = int(st.get("chapter", 1))
			hero.level = 3 + chapter - 1
		var h: Dictionary = hero.battle_stats()
		if h.is_empty():
			continue
		h["is_hero"] = true
		h["role"] = _role_from_hero(str(h.get("role", "infantry_lead")))
		var u := UnitActor.new()
		var hero_slot := origin + Vector3(-1.0 - float(hi) * 0.8 * (1.0 if team == 0 else -1.0), 0, -3.2 - float(hi % 2) * 1.0)
		hero_slot.y = ground_height_at(hero_slot.x, hero_slot.z)
		u.position = hero_slot
		u.formation_slot = hero_slot
		u.has_formation_slot = true
		hi += 1
		u.setup(str(hid), team, h, rng)
		u.battle = self
		u.rally = hero_slot
		u.died.connect(_on_died)
		world_root.add_child(u)
		# Hero prestige entrance: one pooled, unshaded flourish (no new lights,
		# no GPUParticles3D). CombatVfx degrades on low quality by itself.
		CombatVfx.skill_burst(
			world_root,
			u.global_position,
			MeshFactory.PLAYER if team == 0 else MeshFactory.ENEMY,
			"buff"
		)
		brains.append(UnitBrain.new(u, _allies(team), _enemies(team), self))
		if team == 0:
			player_units.append(u)
		else:
			enemy_units.append(u)


func _formation_position(role: String, team: int, origin: Vector3, index: int, unit_id: String = "") -> Vector3:
	var direction := 1.0 if team == 0 else -1.0
	var depth := 1.8
	var z_shift := 0.0
	var columns := 5
	var lateral_spacing := 1.15
	var rank_spacing := 0.85
	match role:
		"archer", "magic":
			depth = -4.2
			rank_spacing = 0.95
		"siege":
			depth = 2.0 if unit_id == "ram" else -6.2
			columns = 3
			lateral_spacing = 1.55
		"cavalry":
			# Cavalry deploys on both wings with a wider charge lane instead of
			# standing in the infantry's shield-wall footprint.
			depth = 3.0
			z_shift = -5.6 if index % 2 == 0 else 5.6
			columns = 3
			lateral_spacing = 1.8
		"infantry":
			# A tighter, slightly staggered line gives infantry a readable front.
			columns = 6
			lateral_spacing = 0.92
			rank_spacing = 0.72
		_:
			depth = 1.8
	var column := (index % columns) - int(columns / 2)
	var row := int(index / columns)
	var x := origin.x + direction * depth - direction * float(row) * rank_spacing
	var z := origin.z + z_shift + float(column) * lateral_spacing + float(row) * 0.8
	# Formations alter real deployment positions, not hidden stat bonuses.
	# The enemy keeps its authored formation regardless of the player's choice.
	if team == 0:
		if formation_style == "guard":
			if role in ["archer", "magic", "siege"] and unit_id != "ram":
				x -= 1.0
			elif role == "infantry":
				x += 0.4
				z = origin.z + (z - origin.z) * 0.78
		elif formation_style == "assault":
			if role in ["infantry", "cavalry"] or unit_id == "ram":
				x += 1.5
			else:
				x += 0.6
	return Vector3(x, 0, z)


func _role_from_hero(r: String) -> String:
	if r.begins_with("archer"):
		return "archer"
	if r.begins_with("cavalry"):
		return "cavalry"
	if r.begins_with("magic") or r == "support":
		return "magic"
	return "infantry"


func _allies(team: int) -> Array:
	return player_units if team == 0 else enemy_units


func _enemies(team: int) -> Array:
	return enemy_units if team == 0 else player_units


func _process(delta: float) -> void:
	if not running or ended:
		return
	var d := delta * speed
	time_acc += d
	# One ticker drives every sway node (flags, trees, grass tufts) with the
	# battle-scaled delta, so pausing or speeding up the fight matches the world.
	WindSway.advance(d)
	_tick_defense_towers(d)
	_refresh_unit_grid()
	var home_gate := _home_gate()
	for b in brains:
		if b.unit != null and is_instance_valid(b.unit) and b.unit.alive:
			# One shared neighbour index for the whole field: brains no longer
			# walk the allied array to find the two or three soldiers beside them.
			if b.grid == null:
				b.grid = unit_grid
			# Raiders must breach the gate before rushing into the garrison.
			if home_gate != null and b.unit.team == 1 and b.unit.global_position.x > -4.1:
				b.unit.target = home_gate
			b.tick(d)
	_check_end()


func _refresh_unit_grid() -> void:
	unit_grid.clear()
	for item in player_units:
		unit_grid.add(item)
	for item in enemy_units:
		unit_grid.add(item)


func _tick_defense_towers(delta: float) -> void:
	_tick_towers_for_team(enemy_units, player_units, 1, delta)
	if raid_id != "":
		_tick_towers_for_team(player_units, enemy_units, 0, delta)


func _tick_towers_for_team(towers: Array, targets: Array, team: int, delta: float) -> void:
	for tower in towers:
		if not is_instance_valid(tower) or not tower.alive or not tower.is_structure:
			continue
		if not str(tower.def_id).begins_with("watchtower"):
			continue
		var tower_key := str(tower.get_instance_id())
		var cooldown := maxf(0.0, float(tower_cooldowns.get(tower_key, 0.0)) - delta)
		if cooldown > 0.0:
			tower_cooldowns[tower_key] = cooldown
			continue
		var target_unit: UnitActor = null
		var best_distance := 15.0
		var tower_kind := terrain_kind_at(tower.global_position.x, tower.global_position.z)
		for candidate in targets:
			if not is_instance_valid(candidate) or not candidate.alive:
				continue
			var candidate_kind := terrain_kind_at(candidate.global_position.x, candidate.global_position.z)
			if not TerrainRules.can_target(tower.global_position, candidate.global_position, candidate_kind, tower_kind):
				continue
			var distance: float = tower.global_position.distance_to(candidate.global_position)
			if distance < best_distance:
				best_distance = distance
				target_unit = candidate
		if target_unit == null:
			tower_cooldowns[tower_key] = 0.0
			continue
		var damage := float(tower.get_meta("tower_damage", 17.0))
		_launch_projectile("arrow", team, damage, target_unit, tower.global_position + Vector3(0, 2.8, 0))
		tower_cooldowns[tower_key] = 2.35


func navigate_unit(unit: UnitActor, destination: Vector3, delta: float) -> bool:
	if unit == null or not is_instance_valid(unit):
		return false
	if raid_id != "" and GameState.building_level("walls") > 0:
		return _navigate_home_fortifications(unit, destination, delta)
	if not siege_enabled:
		return false
	# Finish a climb even if target selection changes mid-animation.
	if unit.is_climbing:
		unit.climb_progress = minf(1.0, unit.climb_progress + delta / 1.35)
		var climb_start := Vector3(3.35, 0, unit.climb_lane)
		var climb_end := Vector3(6.35, 0, unit.climb_lane)
		var progress := unit.climb_progress
		unit.global_position = climb_start.lerp(climb_end, progress)
		unit.global_position.y = sin(progress * PI) * 2.65
		unit.look_flat(climb_end)
		if progress >= 1.0:
			unit.is_climbing = false
			unit.climb_progress = 0.0
			unit.global_position = climb_end
		return true
	if unit.team != 0 or unit.global_position.x >= 6.0 or destination.x <= 3.7:
		return false
	if not gate_breached and unit.role == "cavalry" and destination.x > 5.2:
		var lane := -4.8 if int(unit.get_instance_id()) % 2 == 0 else 4.8
		var ladder_base := Vector3(3.35, 0, lane)
		if unit.global_position.distance_to(ladder_base) > 0.35:
			_move_actor_toward(unit, ladder_base, delta)
		else:
			unit.is_climbing = true
			unit.climb_lane = lane
			unit.climb_progress = 0.0
		return true
	if not gate_breached:
		# Infantry and siege crews queue at the gate until the ram breaks it.
		_move_actor_toward(unit, Vector3(3.35, 0, 0), delta)
		return true
	if destination.x > 3.7 and destination.x < 5.4 and absf(destination.z) > 3.0:
		if not _wall_open(destination.z):
			# Attack an intact wall segment from its outer face; do not walk through it.
			_move_actor_toward(unit, Vector3(3.35, 0, destination.z), delta)
			return true
	if unit.global_position.x < 5.0 and destination.x > 5.0 and absf(unit.global_position.z) > 0.8:
		if not _wall_open(unit.global_position.z):
			_move_actor_toward(unit, Vector3(unit.global_position.x, 0, 0), delta)
			return true
	return false


func _navigate_home_fortifications(unit: UnitActor, destination: Vector3, delta: float) -> bool:
	if unit.team != 1 or unit.global_position.x < -4.1:
		return false
	if not gate_breached:
		if destination.x >= -3.5:
			return false
		# Stop on the outside face: the attack brain can still reach the gate.
		_move_actor_toward(unit, Vector3(-3.85, 0, 0), delta)
		return true
	if destination.x >= -4.1:
		return false
	# After the breach, route through the central gate unless the corresponding
	# flank wall was also destroyed. Troops cannot walk through intact walls.
	if absf(unit.global_position.z) > 1.6 and not _wall_open(unit.global_position.z):
		_move_actor_toward(unit, Vector3(-3.75, 0, 0), delta)
		return true
	return false


func navigation_destination(unit: UnitActor, destination: Vector3) -> Vector3:
	if unit == null or not is_instance_valid(unit):
		return destination
	var unit_key := str(unit.get_instance_id())
	if obstacle_waypoints.has(unit_key):
		var saved: Vector3 = obstacle_waypoints[unit_key]
		if unit.global_position.distance_to(saved) > 0.55:
			return saved
		obstacle_waypoints.erase(unit_key)
	var start := Vector2(unit.position.x, unit.position.z)
	var finish := Vector2(destination.x, destination.z)
	var segment := finish - start
	if segment.length_squared() < 0.04:
		return destination
	for obstacle in enemy_units:
		if not is_instance_valid(obstacle) or not obstacle.alive or not obstacle.is_structure:
			continue
		if obstacle == unit.target or str(obstacle.def_id) in ["gate", "wall_north", "wall_south"]:
			continue
		var center := Vector2(obstacle.position.x, obstacle.position.z)
		var along := clampf((center - start).dot(segment) / segment.length_squared(), 0.0, 1.0)
		var nearest := start + segment * along
		var clearance := 2.45 if str(obstacle.def_id).begins_with("watchtower") else 1.65
		if center.distance_to(nearest) >= clearance:
			continue
		var side := Vector2(-segment.y, segment.x).normalized()
		var sign := 1.0 if int(unit.get_instance_id()) % 2 == 0 else -1.0
		var detour := center + side * (clearance + 0.55) * sign
		var waypoint := Vector3(detour.x, 0, detour.y)
		obstacle_waypoints[unit_key] = waypoint
		return waypoint
	return destination


func _move_actor_toward(unit: UnitActor, point: Vector3, delta: float) -> void:
	var offset := point - unit.global_position
	offset.y = 0.0
	if offset.length() <= 0.08:
		return
	unit.move_towards_point(point, delta, terrain_speed_scale(unit))


func resolve_attack(attacker: UnitActor, defender: UnitActor) -> void:
	if attacker == null or defender == null or not attacker.alive or not defender.alive:
		return
	var morale_mul := attacker.morale_multiplier()
	var positional := 1.0
	if not defender.is_structure:
		var forward := -defender.global_transform.basis.z
		var incoming := attacker.global_position - defender.global_position
		positional = CombatMath.positional_mul(forward, incoming)
	var dmg := CombatMath.roll_damage(attacker.atk * attacker.buff_atk * morale_mul, defender.defense, attacker.role, defender.role, rng) * positional * float(attacker.living_squad_members())
	if not defender.is_structure and not attacker.is_structure:
		# Terrain decides part of the trade: cover, high ground and bad footing.
		var dk := terrain_kind_at(defender.global_position.x, defender.global_position.z)
		dmg *= TerrainRules.taken_mul(dk, attacker.role)
		dmg *= TerrainRules.high_ground_mul(attacker.global_position.y, defender.global_position.y, attacker.role)
	if defender.is_structure:
		if attacker.def_id == "ram":
			dmg *= 3.2 if defender.def_id == "gate" else 2.4
		elif attacker.def_id in ["catapult", "trebuchet"]:
			dmg *= 1.65
		elif attacker.def_id == "ballista":
			dmg *= 1.35
	if attacker.def_id == "ballista":
		dmg *= 1.22
	if attacker.attack_range > 2.2:
		var kind := "magic" if attacker.role == "magic" else ("boulder" if attacker.def_id in ["catapult", "trebuchet"] else "arrow")
		_launch_projectile(kind, attacker.team, dmg, defender, attacker.global_position + Vector3(0, 1.1, 0))
	else:
		defender.take_damage(dmg)
		if world_root:
			var slash_col := Color(0.95, 0.82, 0.35) if attacker.team == 0 else Color(0.95, 0.32, 0.18)
			CombatVfx.melee_hit(world_root, attacker.global_position, defender.global_position, slash_col)
		AudioManager.play_hit()


func cast_skill(caster: UnitActor) -> void:
	# Skills are combat actions too: reject direct/API calls while paused or
	# after the battle has ended, not only calls routed through the HUD.
	if not running or ended or caster == null or not caster.alive:
		return
	var sk: Dictionary = caster.skill
	if sk.is_empty():
		sk = Catalog.heroes.get(caster.def_id, {}).get("skill", {})
	if sk.is_empty():
		return
	var kind := str(sk.get("kind", "aoe"))
	var radius := float(sk.get("radius", 4.0))
	var impact := caster.global_position
	if kind == "aoe" and caster.is_hero and caster.attack_range > 2.2:
		# Ranged heroes fight outside their own blast radius; center their attack
		# on a reachable enemy instead of wasting it around the caster.
		var target: UnitActor = null
		var closest := caster.attack_range
		for candidate in _enemies(caster.team):
			if not is_instance_valid(candidate) or not candidate.alive:
				continue
			var distance: float = candidate.global_position.distance_to(caster.global_position)
			if distance <= closest:
				closest = distance
				target = candidate
		if target == null:
			return
		impact = target.global_position
	caster.skill_cd = float(sk.get("cooldown", 12))
	var slv := 1
	if GameState and caster.team == 0 and caster.is_hero:
		slv = GameState.hero_skill_level(caster.def_id)
	var pmul := 1.0 + 0.08 * float(maxi(0, slv - 1))
	match kind:
		"buff":
			caster.buff_atk = float(sk.get("atk_mul", 1.25)) * pmul
			caster.buff_time = float(sk.get("duration", 6))
			for u in _allies(caster.team):
				if is_instance_valid(u) and u.alive and u.global_position.distance_to(caster.global_position) <= radius:
					u.buff_atk = float(sk.get("atk_mul", 1.25)) * pmul
					u.buff_time = float(sk.get("duration", 6))
			_burst(caster, Color(0.95, 0.78, 0.22), "buff")
		"heal":
			for u in _allies(caster.team):
				if is_instance_valid(u) and u.alive and u.global_position.distance_to(caster.global_position) <= radius:
					u.heal(u.max_hp * float(sk.get("power", 0.2)) * pmul)
			_burst(caster, Color(0.28, 0.85, 0.42), "heal")
		"shield":
			for u in _allies(caster.team):
				if is_instance_valid(u) and u.alive and u.global_position.distance_to(caster.global_position) <= radius:
					u.shield = u.max_hp * float(sk.get("power", 0.3)) * pmul
					u.play_clip("defend")
			_burst(caster, Color(0.35, 0.62, 1.0), "shield")
		"charge":
			if caster.target and is_instance_valid(caster.target):
				caster.global_position = caster.global_position.move_toward(caster.target.global_position, 2.4)
				caster.target.take_damage(caster.atk * float(caster.living_squad_members()) * float(sk.get("power", 1.8)) * pmul)
			_burst(caster, Color(0.95, 0.35, 0.18), "charge")
		_:
			for u in _enemies(caster.team):
				if is_instance_valid(u) and u.alive and u.global_position.distance_to(impact) <= radius:
					u.take_damage(caster.atk * float(caster.living_squad_members()) * float(u.living_squad_members()) * float(sk.get("power", 1.5)) * pmul)
			_burst_at(caster, impact, Color(1.0, 0.55, 0.15), "aoe")
	AudioManager.play_skill()
	if hud:
		hud.flash_skill(caster)
	if camera:
		camera.punch(0.42 if kind == "aoe" else 0.28)


func boss_phase_changed(boss: UnitActor, phase: int) -> void:
	if boss == null or not is_instance_valid(boss):
		return
	var radius := 3.8 if phase == 2 else 5.2
	var color := Color(0.95, 0.42, 0.12) if phase == 2 else Color(0.72, 0.12, 0.08)
	_burst(boss, color)
	# A phase transition is a readable shockwave, not an invisible stat change.
	for victim in _enemies(boss.team):
		if not is_instance_valid(victim) or not victim.alive:
			continue
		var distance: float = victim.global_position.distance_to(boss.global_position)
		if distance <= radius:
			var power := 0.16 if phase == 2 else 0.26
			victim.take_damage(boss.atk * float(boss.living_squad_members()) * float(victim.living_squad_members()) * power * (1.0 - distance / (radius * 1.8)))
	AudioManager.play_skill()


func _burst(caster: UnitActor, color: Color, kind := "aoe") -> void:
	if caster != null:
		_burst_at(caster, caster.global_position, color, kind)


func _burst_at(caster: UnitActor, position: Vector3, color: Color, kind := "aoe") -> void:
	if caster == null or world_root == null:
		return
	var facing := -caster.global_transform.basis.z
	facing.y = 0.0
	if facing.length() < 0.05:
		facing = Vector3.RIGHT
	MeshFactory.spawn_skill_burst(world_root, position, color, kind, facing.normalized())


func _launch_projectile(kind: String, team: int, damage: float, target: UnitActor, origin: Vector3) -> void:
	if world_root == null:
		return
	var p: Projectile = null
	while not _proj_pool.is_empty() and p == null:
		var candidate := _proj_pool.pop_back() as Projectile
		if is_instance_valid(candidate):
			p = candidate
	if p == null:
		p = Projectile.new()
		world_root.add_child(p)
	elif p.get_parent() != world_root:
		if p.get_parent() != null:
			p.get_parent().remove_child(p)
		world_root.add_child(p)
	p.recycler = Callable(self, "_recycle_projectile")
	p.battle = self
	p.launch(kind, team, damage, target, origin)


func _recycle_projectile(p: Projectile) -> void:
	if p == null or not is_instance_valid(p) or not p.in_pool:
		return
	if _proj_pool.has(p):
		return
	if p.get_parent() != world_root:
		p.queue_free()
		return
	p.visible = false
	p.set_process(false)
	if _proj_pool.size() < 28:
		_proj_pool.append(p)
	else:
		p.recycler = Callable()
		p.queue_free()


func player_cast(hero_id: String) -> void:
	if not running or ended:
		return
	for u in player_units:
		if u.def_id == hero_id and u.alive and u.skill_cd <= 0.0:
			cast_skill(u)
			return


func _on_tap(point: Vector3) -> void:
	if ended:
		return
	rally = Vector3(clampf(point.x, -16, 16), 0, clampf(point.z, -12, 12))
	if rally_flag and is_instance_valid(rally_flag):
		rally_flag.position = rally
	# tap enemy to focus
	var focus: UnitActor = null
	var best := 1.6
	for e in enemy_units:
		if is_instance_valid(e) and e.alive:
			var d := Vector2(e.global_position.x, e.global_position.z).distance_to(Vector2(point.x, point.z))
			if d < best:
				best = d
				focus = e
	for u in player_units:
		if not is_instance_valid(u) or not u.alive:
			continue
		if focus:
			u.target = focus
		u.set_rally(rally)


func _wall_open(z: float) -> bool:
	if z < 0.0:
		return wall_north_breached
	return wall_south_breached


func _spawn_structure_wreckage(u: UnitActor, factory_id: String) -> Node3D:
	if world_root == null or u == null:
		return null
	var wreckage: Node3D
	if factory_id == "gate":
		wreckage = MeshFactory.make_gate_debris()
	elif factory_id == "tower":
		wreckage = MeshFactory.make_tower_debris()
	else:
		wreckage = MeshFactory.make_wall_debris()
	# Each fortification segment keeps its own wreckage node and identity.
	wreckage.name = "%s_debris" % str(u.def_id)
	# Add the node before assigning its world transform. Reading or writing a
	# global transform while the new node is outside the SceneTree is invalid
	# and used to place destroyed fortifications' debris at the world origin.
	world_root.add_child(wreckage)
	wreckage.global_transform = u.global_transform
	CombatVfx.structure_collapse(world_root, u.global_position, factory_id)
	CombatVfx.tumble_debris(wreckage)
	if camera:
		camera.punch(0.38 if factory_id == "gate" else 0.28)
	return wreckage


func _on_died(u: UnitActor) -> void:
	if u == null:
		return
	if u.is_structure and u.def_id == "gate":
		gate_breached = true
		_burst(u, Color(0.95, 0.55, 0.18), "aoe")
		if not gate_debris_spawned:
			gate_debris_spawned = true
			_spawn_structure_wreckage(u, "gate")
	elif u.is_structure and u.def_id == "wall_north":
		wall_north_breached = true
		if not wall_north_debris_spawned:
			wall_north_debris_spawned = true
			_spawn_structure_wreckage(u, "wall")
	elif u.is_structure and u.def_id == "wall_south":
		wall_south_breached = true
		if not wall_south_debris_spawned:
			wall_south_debris_spawned = true
			_spawn_structure_wreckage(u, "wall")
	elif u.is_structure and str(u.def_id).begins_with("watchtower"):
		var tower_key := str(u.def_id)
		if not bool(tower_debris_ids.get(tower_key, false)):
			tower_debris_ids[tower_key] = true
			_spawn_structure_wreckage(u, "tower")
	# Only fallen combatants shake nearby formation cohesion; destroyed walls
	# and towers do not cause morale shocks to their own defending army.
	if not u.is_structure:
		var allies := player_units if u.team == 0 else enemy_units
		for ally in allies:
			if not is_instance_valid(ally) or not ally.alive or ally == u or ally.is_structure:
				continue
			if ally.global_position.distance_to(u.global_position) <= 7.0:
				ally.morale = maxf(0.0, ally.morale - (14.0 if u.is_hero else 8.0))
	if u.team == 0 and not u.is_hero and not u.is_structure and not u.has_meta("ai_ally"):
		player_dead[u.def_id] = int(player_dead.get(u.def_id, 0)) + u.squad_size


func _alive_count(arr: Array) -> int:
	var n := 0
	for u in arr:
		if is_instance_valid(u) and u.alive:
			n += 1
	return n


func _check_end() -> void:
	if ended:
		return
	var pa := _alive_count(player_units)
	var ea := _alive_count(enemy_units)
	if pa > 0 and ea > 0:
		return
	ended = true
	running = false
	speed = 1.0
	var win := pa > 0
	var survivors := 0
	for player in player_units:
		if is_instance_valid(player) and player.alive and not player.is_structure and not player.has_meta("ai_ally"):
			survivors += 1 if player.is_hero else player.living_squad_members()
	var remaining := CombatMath.remaining_ratio(survivors, maxi(1, initial_player))
	var st: Dictionary = Catalog.stage(stage_id)
	var stars := CombatMath.star_rating(win, remaining, time_acc, float(st.get("par_time", 60)))
	var losses := actual_losses()
	var gained := _apply_outcome(win, losses, stars)
	if TutorialDirector and raid_id == "" and stage_id != "":
		TutorialDirector.notify_battle(win, stage_id)
	if win:
		for u in player_units:
			if is_instance_valid(u) and u.alive:
				u.play_clip("victory")
	var result := {
		"win": win, "stars": stars, "stage_id": stage_id, "rewards": gained,
		"time": time_acc, "remaining": remaining, "losses": losses,
	}
	if win:
		AudioManager.play_win()
	else:
		AudioManager.play_lose()
	hud.show_result(result)
	battle_over.emit(result)


func _apply_outcome(win: bool, losses: Dictionary, stars: int) -> Dictionary:
	if raid_id != "":
		return GameState.resolve_world_raid(raid_id, win, losses)
	if march_id != "":
		return GameState.apply_march_battle_outcome(win, losses, stage_id, stars, march_id)
	return GameState.apply_campaign_battle_outcome_with_heroes(win, losses, stage_id, stars, deploy_heroes)


func actual_losses() -> Dictionary:
	var losses := {}
	for k in spawn_plan_player.keys():
		if k in Catalog.heroes:
			continue
		var sent := int(spawn_plan_player[k])
		var lost := int(player_dead.get(k, 0))
		for player in player_units:
			if is_instance_valid(player) and player.alive and not player.is_hero and not player.has_meta("ai_ally") and player.def_id == str(k):
				lost += player.squad_size - player.living_squad_members()
		lost = clampi(lost, 0, sent)
		if lost > 0:
			losses[k] = lost
	return losses


func combat_delta(raw_delta: float) -> float:
	# Single battle time source: pause freezes and speed scales ALL combat
	# timers and projectile motion, not only the brains.
	if not running or ended:
		return 0.0
	return raw_delta * speed


func set_speed(s: float) -> void:
	if ended:
		return
	speed = clampf(s, 1.0, 3.0)
	if is_instance_valid(hud):
		hud.refresh_speed(speed)


func toggle_pause() -> void:
	if ended:
		return
	running = not running
	if is_instance_valid(hud):
		hud.refresh_pause(running)


func retreat() -> void:
	if ended:
		App.go_kingdom()
		return
	ended = true
	running = false
	speed = 1.0
	# Flee: no stars/rewards. Dead troops stay lost; the rest of the march returns.
	_apply_outcome(false, actual_losses(), 0)
	App.go_kingdom()
