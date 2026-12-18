extends SceneTree

# Contracts for terrain-aware kingdom navigation and for the shared world bounds.
# The river is a border, not a shortcut: no route may cross water or a cliff, the
# stand-by points must be real ground, and the camera limits come from the same
# region the planner uses. Pure class_names, so this runs headless.
var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("KINGDOM_NAV_FAILED: " + message)


func _run() -> void:
	for quality in ["low", "med", "high"]:
		root.get_node("GameState").settings["quality"] = quality
		root.get_node("App")._apply_quality()
		_test_terrain_layer()
		_test_river_is_a_border()
		_test_paths_never_cross_water()
		_test_nodes_are_reachable_over_valid_ground()
		_test_farm_palisade_is_a_path_obstacle()
		_test_bounds_are_one_truth()
		print("KINGDOM_NAV_QUALITY=", quality, " FAILURES=", failures)
	print("KINGDOM_NAV_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("KINGDOM_NAV_PASSED")
	quit(0 if failures == 0 else 1)


func _test_terrain_layer() -> void:
	var planner := KingdomPathPlanner.new()
	planner.configure([])
	check(planner.cell_state(Vector3.ZERO) == KingdomPathPlanner.STATE_OPEN, "the keep plaza is walkable")
	check(KingdomPathPlanner.MAX_SLOPE > 0.5 and KingdomPathPlanner.MAX_SLOPE < 1.2,
			"the climb limit is a real rise-over-run derived from the king's stride")
	check(is_equal_approx(KingdomPathPlanner.MAX_SLOPE,
			KingdomPathPlanner.KING_STEP_UP / KingdomPathPlanner.KING_STRIDE),
			"the climb limit is computed, not typed as a magic number")
	# The classification must agree with the height field the player can see.
	var river_mismatch := 0
	var dry_sampled := 0
	for z in range(-30, 31, 6):
		var river_x: float = TerrainFactory.kingdom_river_x(float(z))
		var state := planner.cell_state(Vector3(river_x, 0.0, float(z)))
		if state != KingdomPathPlanner.STATE_WATER:
			river_mismatch += 1
		var meadow := Vector3(-20.0, 0.0, float(z))
		if planner.cell_state(meadow) == KingdomPathPlanner.STATE_OPEN:
			dry_sampled += 1
	check(river_mismatch == 0, "every sampled point in the river channel is classified as water")
	check(dry_sampled > 0, "the meadow on the near bank stays walkable")


func _test_river_is_a_border() -> void:
	var planner := KingdomPathPlanner.new()
	planner.configure([])
	# A crossing due east at a northern latitude clear of the pond.
	var z := 20.0
	var river_x: float = TerrainFactory.kingdom_river_x(z)
	var west := Vector3(river_x - 8.0, 0.0, z)
	var east := Vector3(river_x + 5.0, 0.0, z)
	check(planner.cell_state(west) != KingdomPathPlanner.STATE_WATER, "the west bank is dry ground")
	check(planner.cell_state(east) != KingdomPathPlanner.STATE_WATER, "the east bank is dry ground")
	check(planner.route(west, east).is_empty(), "no route crosses the river because there is no ford")
	check(planner.unreachable_reason(west, east) == KingdomPathPlanner.STATE_WATER,
			"the refusal names the river")
	# The pond is water too.
	var pond := Vector3(ResourceNodes.POND_CENTER.x, 0.0, ResourceNodes.POND_CENTER.y)
	check(planner.cell_state(pond) == KingdomPathPlanner.STATE_WATER, "the pond centre is water")
	check(planner.unreachable_reason(Vector3.ZERO, pond) == KingdomPathPlanner.STATE_WATER,
			"ordering the king into the pond is refused as water")
	# A spot inside the walls but outside the region has its own reason.
	check(planner.unreachable_reason(Vector3.ZERO, Vector3(90.0, 0.0, 0.0)) == KingdomPathPlanner.STATE_OUTSIDE,
			"a point outside the kingdom is reported as outside")


func _test_paths_never_cross_water() -> void:
	var planner := KingdomPathPlanner.new()
	planner.configure([])
	# A hand-made straight line over the channel must be rejected segment by
	# segment, not just at its endpoints.
	var z := 20.0
	var river_x: float = TerrainFactory.kingdom_river_x(z)
	var bad_path: Array[Vector3] = [
		Vector3(river_x - 6.0, 0.0, z),
		Vector3(river_x + 4.0, 0.0, z),
	]
	check(planner.validate_path(bad_path, bad_path.back(), 2.0) == KingdomPathPlanner.STATE_WATER,
			"a segment that grazes the river is rejected")
	# Real routes must stay dry everywhere, including between waypoints.
	var samples: Array = [
		Vector3(0.0, 0.0, 0.0), Vector3(-20.0, 0.0, 18.0), Vector3(-24.0, 0.0, -16.0),
		Vector3(8.0, 0.0, 28.0), Vector3(12.0, 0.0, 6.0), Vector3(-14.0, 0.0, 2.0),
	]
	var wet_steps := 0
	var steep_steps := 0
	var routed := 0
	for target in samples:
		var path: Array[Vector3] = planner.route(Vector3(0.0, 0.0, 1.2), target)
		if path.is_empty():
			continue
		routed += 1
		for i in range(path.size()):
			var state := planner.cell_state(path[i])
			if state == KingdomPathPlanner.STATE_WATER:
				wet_steps += 1
			if state == KingdomPathPlanner.STATE_STEEP:
				steep_steps += 1
			if i == 0:
				continue
			var previous: Vector3 = path[i - 1]
			var steps := 4
			for step in range(1, steps):
				var mid := previous.lerp(path[i], float(step) / float(steps))
				var mid_state := planner.cell_state(mid)
				if mid_state == KingdomPathPlanner.STATE_WATER:
					wet_steps += 1
				elif mid_state == KingdomPathPlanner.STATE_STEEP:
					steep_steps += 1
	check(routed == samples.size(), "every meadow destination inside the basin is routable")
	check(wet_steps == 0, "no waypoint and no step between waypoints stands in water")
	check(steep_steps == 0, "no waypoint stands on a cliff steeper than the king can climb")


func _test_nodes_are_reachable_over_valid_ground() -> void:
	var world := ResourceNodes.new()
	world.generate()
	var planner := KingdomPathPlanner.new()
	planner.configure([], world.nodes)
	var keep := Vector3(0.0, 0.0, 1.2)
	var reachable := 0
	var reachable_kinds := {}
	var invalid_routes := 0
	var unreachable_reasons := {}
	for node in world.nodes:
		var at: Vector3 = node["pos"]
		var flat := Vector3(at.x, 0.0, at.z)
		var path: Array[Vector3] = planner.route(keep, flat)
		if path.is_empty():
			unreachable_reasons[str(planner.unreachable_reason(keep, flat))] = true
			continue
		reachable += 1
		reachable_kinds[str(node["kind"])] = true
		if planner.validate_path(path, path.back(), KingdomPathPlanner.KING_STRIDE) != "":
			invalid_routes += 1
		for point in path:
			var state := planner.cell_state(point)
			if state == KingdomPathPlanner.STATE_WATER or state == KingdomPathPlanner.STATE_STEEP:
				invalid_routes += 1
	check(invalid_routes == 0, "every route the king is given may actually be walked")
	check(reachable >= 35, "the great majority of the fifty nodes are reachable from the keep")
	check(unreachable_reasons.size() <= 2, "the few refused nodes fail for a named reason")
	for kind in ["tree", "berry", "rock"]:
		check(reachable_kinds.has(kind), "at least one %s node is reachable" % kind)
	# The stand-by spot is beside the node, never on top of it.
	var standing_on_node := 0
	for node in world.nodes:
		var at: Vector3 = node["pos"]
		var stand := planner.nearest_open(Vector3(at.x, 0.0, at.z))
		if Vector2(stand.x - at.x, stand.z - at.z).length() < 0.9:
			standing_on_node += 1
	check(standing_on_node == 0, "the king can never be parked on the node's own trunk")


func _test_farm_palisade_is_a_path_obstacle() -> void:
	# Match the authored 14-post, 2.4 m farm ring. Its widened gate facing positive Z remains open;
	# all other rail spans are obstacles for worker navigation.
	var center := Vector3(-9.8, 0.0, -3.4)
	var obstacles: Array = []
	var posts := 14
	for i in posts:
		var a0 := TAU * float(i) / float(posts)
		var a1 := TAU * float(i + 1) / float(posts)
		var mid := wrapf((a0 + a1) * 0.5, -PI, PI)
		if absf(wrapf(mid - PI * 0.5, -PI, PI)) < 0.50:
			continue
		var p0 := Vector3(cos(a0) * 2.4, 0.0, sin(a0) * 2.4)
		var p1 := Vector3(cos(a1) * 2.4, 0.0, sin(a1) * 2.4)
		obstacles.append({"position": center + (p0 + p1) * 0.5, "radius": 0.59})
	var planner := KingdomPathPlanner.new()
	planner.configure(obstacles)
	var inside := center + Vector3(0.0, 0.0, -0.2)
	var from_gate := center + Vector3(0.0, 0.0, 4.5)
	var from_side := center + Vector3(4.5, 0.0, 0.0)
	var gate_route: Array[Vector3] = planner.route(from_gate, inside)
	check(not gate_route.is_empty(),
			"workers can enter the farm through its open gate facing positive Z")
	var side_route: Array[Vector3] = planner.route(from_side, inside)
	check(not side_route.is_empty(),
			"workers can route around the farm perimeter instead of becoming trapped")
	var uses_gate := false
	var invalid_side_steps := 0
	for point in side_route:
		if absf(point.x - center.x) < 1.5 and point.z > center.z + 1.5:
			uses_gate = true
		if planner.cell_state(point) != KingdomPathPlanner.STATE_OPEN:
			invalid_side_steps += 1
	check(uses_gate, "a worker approaching from the side is routed through the real gate")
	check(invalid_side_steps == 0, "the side route never cuts through a palisade rail")


func _test_bounds_are_one_truth() -> void:
	var region := KingdomBounds.region()
	check(region == KingdomPathPlanner.REGION, "the bounds read the planner region instead of copying it")
	var bounds := KingdomBounds.camera_bounds()
	check(is_equal_approx(bounds.position.x, float(region.position.x)), "camera west limit matches the grid")
	check(is_equal_approx(bounds.position.y, float(region.position.y)), "camera north limit matches the grid")
	check(is_equal_approx(bounds.position.x + bounds.size.x, float(KingdomBounds.max_cell().x)),
			"camera east limit matches the grid")
	check(is_equal_approx(bounds.position.y + bounds.size.y, float(KingdomBounds.max_cell().y)),
			"camera south limit matches the grid")
	var outside := 0
	var world := ResourceNodes.new()
	world.generate()
	for node in world.nodes:
		var at: Vector3 = node["pos"]
		if not bounds.has_point(Vector2(at.x, at.z)):
			outside += 1
	check(outside == 0, "every resource node is inside the camera limits")
	check(KingdomBounds.contains(Vector3(0.0, 0.0, 0.0)), "the keep is inside the kingdom")
	check(not KingdomBounds.contains(Vector3(0.0, 0.0, 200.0)), "a point far outside is not")
	var clamped := KingdomBounds.clamp_point(Vector3(-999.0, 0.0, 999.0))
	check(is_equal_approx(clamped.x, bounds.position.x), "clamping stops at the west limit")
	check(is_equal_approx(clamped.z, bounds.position.y + bounds.size.y), "clamping stops at the south limit")
