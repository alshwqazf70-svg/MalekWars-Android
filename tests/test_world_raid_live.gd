extends SceneTree

var battle
var state
var outcome: Dictionary = {}
var failures := 0


func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("WORLD_RAID_LIVE_FAILED: " + message)


func _run() -> void:
	state = root.get_node("GameState")
	root.get_node("App").pending_battle = {}
	state.reset_new_game()
	state.tutorial_done = true
	state.settings["quality"] = "low"
	state.buildings["castle"]["level"] = 2
	state.buildings["walls"] = {"level": 4, "busy_until": 0, "pending_level": 0}
	state.buildings["watchtower"] = {"level": 2, "busy_until": 0, "pending_level": 0}
	state.campaign_stars["c1s1"] = 1
	state.army["swordsman"] = 30
	state.army["archer"] = 2
	state.buildings["alliance"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	state.ai_diplomacy["partner"] = "cedar"
	state._update_world_raid(state.now())
	state.world_raid["arrive"] = state.now() - 1.0
	state._update_world_raid(state.now())
	# A deliberately small opponent keeps this a deterministic mechanics test,
	# not evidence that naturally generated raids are balanced.
	state.world_raid["enemy"] = {"bandit": 1}
	var raid: Dictionary = state.begin_world_raid()
	var raid_id := str(raid.get("id", ""))
	var gold_before: int = int(state.resources["gold"])
	battle = load("res://scenes/battle.tscn").instantiate()
	battle.configure({"raid_id": raid_id, "stage_id": "c1s1", "player": {"swordsman": 30, "archer": 2}, "heroes": [], "enemy": {"bandit": 1}, "siege": false})
	root.add_child(battle)
	battle.rng.seed = 2026
	battle.battle_over.connect(_on_battle_over)
	battle.speed = 3.0
	check(not battle.siege_enabled and battle.enemy_units.size() == 1, "raid uses its actual enemy without enemy fortress structures")
	var ally = null
	for unit in battle.player_units:
		if unit.has_meta("ai_ally"):
			ally = unit
	check(ally != null and ally.def_id == "archer" and ally.squad_size == 4, "AI pact contributes four actual allied combatants")
	var tower = null
	for unit in battle.player_units:
		if unit.is_structure and unit.def_id == "watchtower_home":
			tower = unit
	check(tower != null and tower.team == 0 and absf(tower.max_hp - 460.0) < 0.01, "player watchtower is a real damageable defense scaled by its level")
	if tower != null:
		# Put the deterministic raid fixture inside the tower's documented 15 m
		# acquisition radius. The ordinary deployment formation can start just
		# outside it, which made this mechanics test depend on formation offsets.
		if not battle.enemy_units.is_empty():
			var fixture_enemy := battle.enemy_units[0] as UnitActor
			fixture_enemy.global_position = tower.global_position + Vector3(7.0, 0.0, 0.0)
		battle._tick_defense_towers(0.1)
		check(float(battle.tower_cooldowns.get(str(tower.get_instance_id()), 0.0)) > 0.0, "player tower fires on nearby enemies")
	var soldier = null
	for unit in battle.player_units:
		if unit.def_id == "swordsman" and not unit.has_meta("ai_ally"):
			soldier = unit
			break
	var base_def: float = float(root.get_node("Catalog").units["swordsman"]["def"]) * state.unit_stat_bonus("infantry", "def")
	check(soldier != null, "the deployed swordsman squad exists")
	if soldier != null:
		check(absf(float(soldier.defense) - base_def * 1.2) < 0.01, "level four walls contribute 20 percent defense to deployed troops")
	var deadline := Time.get_ticks_msec() + 90000
	while outcome.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	check(not outcome.is_empty() and bool(outcome.get("win", false)), "real actors defeat the small test raid")
	check(state.world_raid.is_empty() and int(state.resources["gold"]) > gold_before, "live victory settles the raid and its reward")
	check(int(state.campaign_stars.get("c1s1", 0)) == 1, "raid does not alter campaign stars")
	if ally != null and ally.alive:
		var losses_before: Dictionary = battle.actual_losses().duplicate(true)
		ally.take_damage(1000000.0)
		check(battle.actual_losses() == losses_before, "allied casualties never count as losses of same-type player troops")
	if is_instance_valid(tower) and tower.alive:
		var tower_losses: Dictionary = battle.actual_losses().duplicate(true)
		tower.take_damage(1000000.0)
		check(battle.actual_losses() == tower_losses and state.building_level("watchtower") == 2, "destroying the temporary tower neither kills troops nor erases the kingdom building")
	battle.queue_free()
	await process_frame
	if failures == 0:
		print("WORLD_RAID_LIVE_PASSED")
	quit(0 if failures == 0 else 1)


func _on_battle_over(value: Dictionary) -> void:
	outcome = value
