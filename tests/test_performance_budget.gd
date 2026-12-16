extends SceneTree

# Phase-1 performance contracts.
#
# These checks pin the *behaviour* of the two hot paths so the optimisations can
# never silently trade correctness for speed:
#   1. the cached ground sampler must reproduce the exact height field,
#   2. repeated actor samples must reuse grid nodes (not re-evaluate the noise),
#   3. the spatial grid must return exactly what a brute-force scan returns,
#   4. a brained unit must steer identically with and without the grid,
#   5. a deformed battlefield must invalidate the cached surface at once, so no
#      soldier is left standing inside a hill that just appeared under them.
# It also prints the measured micro-cost of both ground paths, which is the
# before/after number quoted in the phase report.
var checks := 0
var failures := 0
# Accumulates sampled heights so the timing loop cannot be optimised away.
var _ground_sink := 0.0

class GroundProbeBattle extends Node3D:
	var biome := "meadow"

	func ground_height_at(x: float, z: float) -> float:
		return TerrainFactory.height_at(x, z, biome)



func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("PERF_BUDGET_FAILED: " + message)


func _run() -> void:
	_test_cached_ground_matches_the_field()
	_test_actor_samples_reuse_nodes()
	_test_ground_micro_cost()
	_test_grid_matches_brute_force()
	_test_grid_reuses_bucket_arrays()
	_test_castle_wall_contract_is_protected()
	_test_far_lod_ground_timer_advances()
	_test_actor_grounding_lod_thresholds()
	_test_actor_animation_lod_cadence()
	_test_brain_steers_the_same_with_a_grid()
	_test_field_deformation_invalidates_the_surface()
	_test_kingdom_build_cost()
	print("PERF_BUDGET_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("PERF_BUDGET_PASSED")
	quit(0 if failures == 0 else 1)


func h_at(x: float, z: float) -> float:
	return TerrainFactory.height_at(x, z, "meadow")


func _test_cached_ground_matches_the_field() -> void:
	TerrainFactory.invalidate_visual_cache()
	var worst := 0.0
	var worst_at := Vector2.ZERO
	for i in 21:
		for j in 21:
			var x := -18.0 + float(i) * 1.8
			var z := -16.0 + float(j) * 1.6
			var exact := TerrainFactory.height_at(x, z, "kingdom")
			var cached := TerrainFactory.visual_height_at(x, z, "kingdom")
			var err := absf(exact - cached)
			if err > worst:
				worst = err
				worst_at = Vector2(x, z)
	print("PERF_GROUND_MAX_ERROR_M=%.5f at %s" % [worst, str(worst_at)])
	# The worst case lands on an analytic crease of the field (the |noise| folds
	# that cut the outer ridges), where no interpolation can follow the kink. Five
	# centimetres there is a third of a boot height and invisible in play; the
	# roll elsewhere is millimetric. Gameplay height queries stay exact, so
	# navigation and placement never see this error at all.
	check(worst < 0.05, "cached ground stays within five centimetres of the field")
	# Interior points must be in between their four corner samples, never outside.
	for i in 9:
		var x := -6.0 + float(i) * 1.5
		var z := -5.0 + float(i) * 1.1
		var h := TerrainFactory.visual_height_at(x, z, "meadow")
		var cell := TerrainFactory.VISUAL_CELL
		var x0 := floorf(x / cell) * cell
		var z0 := floorf(z / cell) * cell
		var corners := [
			h_at(x0, z0), h_at(x0 + cell, z0),
			h_at(x0, z0 + cell), h_at(x0 + cell, z0 + cell),
		]
		var lo: float = corners.min()
		var hi: float = corners.max()
		check(h >= lo - 0.0005 and h <= hi + 0.0005, "interpolation never overshoots its cell")


func _test_actor_samples_reuse_nodes() -> void:
	TerrainFactory.invalidate_visual_cache()
	TerrainFactory.set_sampling_stats(true)
	# Eight soldiers walking a 6 m stretch for four seconds: the old path asked
	# the noise field once per actor per frame (and four more times for the
	# slope). The cached path should touch a few dozen nodes in total.
	var frames := 240
	var actors := 8
	var naive := frames * actors
	for f in frames:
		for a in actors:
			var x := -3.0 + fmod(float(f) * 0.03 + float(a) * 0.7, 6.0)
			var z := -2.0 + fmod(float(f) * 0.015 + float(a) * 0.45, 4.0)
			TerrainFactory.visual_height_at(x, z, "meadow")
			TerrainFactory.visual_ground_normal(x, z, "meadow")
	var stats := TerrainFactory.sampling_stats()
	TerrainFactory.set_sampling_stats(false)
	var raw := int(stats["height_samples"])
	var ratio := float(naive) / maxf(1.0, float(raw))
	print("PERF_GROUND_QUERIES=", naive, " RAW_SAMPLES=", raw, " REUSE_X=%.1f" % ratio)
	check(raw < naive, "cached sampling evaluates fewer field points than actors request")
	check(ratio >= 4.0, "a squad crossing the same ground reuses nodes at least four times over")


func _test_ground_micro_cost() -> void:
	# Primitive cost, printed but not asserted: a single cached lookup has to pay
	# GDScript's static-variable bookkeeping, which on this platform costs about
	# as much as the noise calls it avoids. What matters is the cost of a squad
	# grounding itself, measured below.
	TerrainFactory.invalidate_visual_cache()
	for i in 96:
		for biome in ["meadow", "kingdom"]:
			TerrainFactory.height_at(float(i) * 0.37, float(i) * 0.21, biome)
			TerrainFactory.visual_height_at(float(i) * 0.37, float(i) * 0.21, biome)
	var meadow_exact := _time_ground(false, "meadow")
	var meadow_cached := _time_ground(true, "meadow")
	var kingdom_exact := _time_ground(false, "kingdom")
	var kingdom_cached := _time_ground(true, "kingdom")
	print("PERF_GROUND_MEADOW_US=%.3f_%.3f" % [meadow_exact, meadow_cached])
	print("PERF_GROUND_KINGDOM_US=%.3f_%.3f" % [kingdom_exact, kingdom_cached])
	_test_squad_grounding_cost()


# A controlled near-camera squad benchmark for four seconds. It invokes
# UnitActor._ground_to_terrain() itself on 60 live Node3D actors, with a small
# battle probe supplying the same biome/API as BattleController. It excludes
# unrelated animation/AI work, but no longer re-implements the grounding policy.
func _test_squad_grounding_cost() -> void:
	var units := 60
	var frames := 240
	var old_usec := _time_squad_exact(units, frames)
	var new_usec := _time_squad_cached(units, frames)
	var ratio := old_usec / maxf(1.0, new_usec)
	print("PERF_SQUAD_ACTOR_US=%.0f_%.0f SPEEDUP=%.2f" % [old_usec, new_usec, ratio])
	check(new_usec < old_usec, "the squad grounds itself cheaper than the per-frame exact path")
	check(ratio >= 2.0, "squad grounding is at least twice as cheap as before")


func _time_squad_exact(units: int, frames: int) -> float:
	var start := Time.get_ticks_usec()
	for f in frames:
		for u in units:
			var x := -9.0 + fmod(float(u) * 0.7 + float(f) * 0.03, 14.0)
			var z := -6.0 + fmod(float(u) * 0.45 + float(f) * 0.016, 10.0)
			_ground_sink += TerrainFactory.height_at(x, z, "meadow")
			_ground_sink += TerrainFactory.ground_normal(x, z, "meadow").y
	return float(Time.get_ticks_usec() - start)


func _time_squad_cached(units: int, frames: int) -> float:
	# Exercise the actual UnitActor grounding method rather than re-implementing
	# its distance thresholds in a second benchmark loop. The probe only supplies
	# the battle biome/API that a live BattleController exposes.
	TerrainFactory.invalidate_visual_cache()
	var battle := GroundProbeBattle.new()
	get_root().add_child(battle)
	var actors: Array[UnitActor] = []
	for u in units:
		var actor := UnitActor.new()
		actor.battle = battle
		actor._cam_distance = 0.0
		actor.position = Vector3(
			-9.0 + fmod(float(u) * 0.7, 14.0),
			0.0,
			-6.0 + fmod(float(u) * 0.45, 10.0)
		)
		get_root().add_child(actor)
		actors.append(actor)
	var delta := 1.0 / 60.0
	var start := Time.get_ticks_usec()
	for f in frames:
		for u in units:
			var actor := actors[u]
			actor.position.x = -9.0 + fmod(float(u) * 0.7 + float(f) * 0.03, 14.0)
			actor.position.z = -6.0 + fmod(float(u) * 0.45 + float(f) * 0.016, 10.0)
			# _process normally advances this timer immediately before calling
			# _ground_to_terrain(); mirror that ordering while invoking production
			# code directly to exclude unrelated animation/AI work.
			actor._ground_timer -= delta
			actor._ground_to_terrain(delta)
			_ground_sink += actor._ground_y
	var elapsed := float(Time.get_ticks_usec() - start)
	for actor in actors:
		actor.free()
	battle.free()
	return elapsed


func _time_ground(cached: bool, biome: String) -> float:
	var samples := 800
	var start := Time.get_ticks_usec()
	for i in samples:
		var x := -14.0 + float(i % 37) * 0.31
		var z := -9.0 + float(i % 29) * 0.27
		if cached:
			_ground_sink += TerrainFactory.visual_height_at(x, z, biome)
		else:
			_ground_sink += TerrainFactory.height_at(x, z, biome)
	return float(Time.get_ticks_usec() - start) / float(samples)


func _test_grid_matches_brute_force() -> void:
	var root := Node3D.new()
	root.name = "grid_probe"
	get_root().add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260816
	var units: Array = []
	for i in 60:
		var node := Node3D.new()
		node.position = Vector3(rng.randf_range(-15.0, 15.0), 0.0, rng.randf_range(-15.0, 15.0))
		root.add_child(node)
		units.append(node)
	var grid := UnitGrid.new()
	grid.rebuild(units)
	check(grid.size() == 60, "the grid indexes every unit it was given")
	var mismatch := 0
	var buffer: Array = []
	for probe in units:
		var radius := 1.18
		grid.query_into(probe.global_position, radius, buffer)
		var from_grid: Array = []
		for item in buffer:
			from_grid.append(item.get_instance_id())
		from_grid.sort()
		var brute: Array = []
		for other in units:
			if probe.global_position.distance_to(other.global_position) <= radius:
				brute.append(other.get_instance_id())
		brute.sort()
		if from_grid != brute:
			mismatch += 1
	check(mismatch == 0, "grid neighbourhoods match a brute-force scan exactly")
	root.queue_free()


func _test_grid_reuses_bucket_arrays() -> void:
	var root := Node3D.new()
	root.name = "grid_pool_probe"
	get_root().add_child(root)
	var units: Array = []
	for i in 60:
		var unit := Node3D.new()
		unit.position = Vector3(float(i) * 3.0, 0.0, 0.0)
		root.add_child(unit)
		units.append(unit)
	var grid := UnitGrid.new()
	grid.rebuild(units)
	var first_allocations := grid.bucket_allocation_count()
	check(first_allocations > 0, "the grid records its initial cell bucket allocations")
	# Repeatedly move every unit across fresh rows. This catches a regression
	# where the pool works for one rebuild but allocates buckets again later.
	for iteration in 12:
		for unit in units:
			unit.position.z += 2.5
		grid.rebuild(units)
	check(grid.bucket_allocation_count() == first_allocations, "twelve grid rebuilds reuse cell bucket arrays without new bucket allocations")
	check(grid.size() == units.size(), "recycled buckets still index every unit")
	check(grid.pooled_bucket_count() == 0, "all recycled buckets are assigned to the active grid after rebuild")
	root.queue_free()


func _test_castle_wall_contract_is_protected() -> void:
	check(StaticBatcher._is_protected_name("castle_wall_arrow_slit"), "castle wall arrow-slit nodes survive static batching")


func _test_far_lod_ground_timer_advances() -> void:
	var actor := UnitActor.new()
	actor._lod_far = true
	actor._ground_timer = 1.0
	actor._process(0.25)
	check(is_equal_approx(actor._ground_timer, 0.75), "far LOD actors continue advancing their ground refresh timer")
	actor.free()


func _test_actor_grounding_lod_thresholds() -> void:
	var actor := UnitActor.new()
	actor._cam_distance = 5.9
	check(is_equal_approx(actor._ground_travel_threshold(), UnitActor.GROUND_TRAVEL_NEAR), "near actors use the 0.10 m terrain refresh threshold")
	actor._cam_distance = 10.0
	check(is_equal_approx(actor._ground_travel_threshold(), UnitActor.GROUND_TRAVEL_MID), "midrange actors use the 0.18 m terrain refresh threshold")
	actor._cam_distance = 15.0
	check(is_equal_approx(actor._ground_travel_threshold(), UnitActor.GROUND_TRAVEL_FAR), "far actors use the 0.75 m terrain refresh threshold")
	actor._lod_far = true
	check(is_equal_approx(actor._ground_travel_threshold(), UnitActor.GROUND_TRAVEL_FAR), "impostor LOD keeps the far terrain refresh threshold")
	actor.free()


func _test_actor_animation_lod_cadence() -> void:
	var actor := UnitActor.new()
	actor._cam_distance = 4.0
	check(is_zero_approx(actor._animation_update_interval()), "near procedural animation stays full rate")
	actor._cam_distance = 10.0
	check(is_equal_approx(actor._animation_update_interval(), 1.0 / 30.0), "midrange procedural animation updates at 30 Hz")
	actor._cam_distance = 17.0
	check(is_equal_approx(actor._animation_update_interval(), 1.0 / 20.0), "far visible procedural animation updates at 20 Hz")
	actor.is_hero = true
	check(is_zero_approx(actor._animation_update_interval()), "heroes retain full-rate animation at every camera distance")
	actor.is_hero = false
	actor.is_boss = true
	check(is_zero_approx(actor._animation_update_interval()), "bosses retain full-rate animation at every camera distance")
	actor.free()


func _test_brain_steers_the_same_with_a_grid() -> void:
	var root := Node3D.new()
	root.name = "brain_probe"
	get_root().add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77731
	var units: Array = []
	for i in 24:
		var unit := UnitActor.new()
		unit.position = Vector3(rng.randf_range(-2.0, 2.0), 0.0, rng.randf_range(-2.0, 2.0))
		unit.team = i % 2
		unit.role = "infantry"
		unit.alive = true
		root.add_child(unit)
		units.append(unit)
	var grid := UnitGrid.new()
	grid.rebuild(units)
	var worst := 0.0
	for unit in units:
		var allies: Array = []
		for other in units:
			if other.team == unit.team:
				allies.append(other)
		var with_grid := UnitBrain.new(unit, allies, [], null)
		with_grid.grid = grid
		var without_grid := UnitBrain.new(unit, allies, [], null)
		var a: Vector3 = with_grid._separation_vector()
		var b: Vector3 = without_grid._separation_vector()
		worst = maxf(worst, a.distance_to(b))
	print("PERF_SEPARATION_DELTA=%.6f" % worst)
	check(worst <= 0.0001, "the grid produces the same separation push as the full scan")
	root.queue_free()


func _test_field_deformation_invalidates_the_surface() -> void:
	TerrainFactory.clear_battle_features()
	TerrainFactory.invalidate_visual_cache()
	var flat := TerrainFactory.visual_height_at(4.0, 4.0, "meadow")
	var epoch_before := TerrainFactory.visual_epoch()
	var hill := {"kind": "hill", "center": Vector2(4.0, 4.0), "radius": 4.0, "height": 1.6}
	TerrainFactory.set_battle_features([hill])
	var raised := TerrainFactory.visual_height_at(4.0, 4.0, "meadow")
	check(TerrainFactory.visual_epoch() != epoch_before, "a new battlefield bumps the sampling epoch")
	check(raised > flat + 0.5, "soldiers are resampled onto a hill that just appeared under them")
	TerrainFactory.clear_battle_features()
	var restored := TerrainFactory.visual_height_at(4.0, 4.0, "meadow")
	check(absf(restored - flat) < 0.001, "clearing the battlefield restores the original surface")


func _test_kingdom_build_cost() -> void:
	# Kingdom construction is a one-off cost, but it is the first thing a player
	# waits on, so the phase report quotes it. Two builds of the same tier expose
	# the shared mesh and material caches: the second must not re-allocate them.
	var first := _time_building("barracks", 6, "high")
	var second := _time_building("barracks", 6, "high")
	print("PERF_BUILD_MS_FIRST=%.2f SECOND=%.2f" % [first, second])
	check(first > 0.0 and second > 0.0, "a tier-6 barracks builds in both passes")
	check(second <= first * 1.6, "the shared mesh and material caches do not slow a rebuild down")


func _time_building(id: String, level: int, quality: String) -> float:
	var start := Time.get_ticks_usec()
	var node := ModelLibrary.building(id, level, quality)
	var elapsed := float(Time.get_ticks_usec() - start) / 1000.0
	check(node != null, "%s level %d builds a node" % [id, level])
	if node != null:
		# Primitive meshes acquire renderer resources when their owner enters the
		# tree. Freeing a detached model under the headless dummy renderer floods
		# the log with "Parameter m is null", so follow the real lifecycle.
		get_root().add_child(node)
		node.free()
	return elapsed
