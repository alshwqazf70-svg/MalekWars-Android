extends Node3D

const KingdomPathPlannerScript = preload("res://scripts/kingdom/KingdomPathPlanner.gd")

# Slot grid. The level-10 keep is 15.2 m across (4.10 m half-wall plus the
# level-8 corner towers, all x1.28 scale), so every other slot keeps its distance:
# columns at |x| = 9.8 / 13.8 leave 0.3 m between a level-10 plot edge and the
# curtain wall, and the gold mine sits at |z| = 10 for the same reason. Columns
# are 4.0 m and rows 5.0 m apart, so two level-10 ground plates (3.0 m x 1.30 =
# 3.9 m) can never overlap and the old 2.24 m pile-ups (warehouse/barracks,
# hospital/hero hall) and 2.83 m ones (workshop/hospital) are gone. Military sits
# in front of the keep, production behind it.
const SLOTS := {
	"castle": Vector3(0, 0, 0),
	"walls": Vector3(0, 0, 11),
	"barracks": Vector3(-9.8, 0, 1.6),
	"training_grounds": Vector3(-13.8, 0, 1.6),
	"hero_hall": Vector3(9.8, 0, 1.6),
	"academy": Vector3(13.8, 0, 1.6),
	"farm": Vector3(-9.8, 0, -3.4),
	"lumber": Vector3(-13.8, 0, -3.4),
	"quarry": Vector3(9.8, 0, -3.4),
	"iron_mine": Vector3(13.8, 0, -3.4),
	"gold_mine": Vector3(0, 0, -10),
	"warehouse": Vector3(-9.8, 0, 6.6),
	"hospital": Vector3(9.8, 0, 6.6),
	"workshop": Vector3(13.8, 0, 6.6),
	"watchtower": Vector3(-13.8, 0, 6.6),
	"alliance": Vector3(0, 0, 14),
}

# Heroes stand on the hero hall's doorstep, derived from SLOTS so a future slot
# move cannot strand them inside a wall.
const HERO_SPOT_OFFSETS := [
	Vector3(-1.3, 0, 2.0), Vector3(0.0, 0, 2.0), Vector3(1.3, 0, 2.0),
	Vector3(-1.3, 0, 2.65), Vector3(0.0, 0, 2.65), Vector3(1.3, 0, 2.65),
]

# Tap-to-move: the player taps open ground and the king walks there. The speed
# is deliberately above the idle stroll (1.55 m/s) so an order feels immediate
# without letting him outrun the camera.
const HERO_WALK_SPEED := 2.4

# Manual gathering: the active answer to passive production. Every order costs
# energy and has a short cooldown so the crew's hourly rate stays the backbone
# of the economy (production_for is never touched by this system).
const ENERGY_MAX := 100.0
const ENERGY_REGEN := 4.0
const GATHER_COST := 12.0
const GATHER_COOLDOWN := 1.0
const GATHER_RANGE := 2.8
const GATHER_BASE := {"farm": 14, "lumber": 12, "quarry": 11, "iron_mine": 9, "gold_mine": 7}

# Active farm cycle and mine swings. The farm is a three-state plot (empty,
# growing, ready) and every mine fills a 0..1 meter in 0.2 steps, so a single
# finished cycle pays a production-derived amount instead of a free stream.
const FARM_GROW_SECONDS := GameState.FARM_GROW_SECONDS
const FARM_SEED_COST := 5
const FARM_HARVEST_BASE := 20.0
const MINE_STEP := 0.2
const MINE_PAYOUT_SHARE := 0.35
const PROGRESS_BAR_WIDTH := 1.4

# Drag-and-drop layout: hold a building, drag it on the ground grid, drop it.
const DRAG_HOLD := 0.4
const DRAG_SNAP := 1.0
const DRAG_SPACING := 4.5
const DRAG_CANCEL_PX := 22.0
const DRAG_HIT_RADIUS := 2.4

# GameState produces income; workers deliver bounded saved shipments.
const WORKER_RESOURCE := {"farm": "food", "lumber": "wood", "quarry": "stone", "iron_mine": "iron", "gold_mine": "gold"}
const ResourceNodesScript = preload("res://scripts/kingdom/ResourceNodes.gd")
# Worker visits to live nodes service existing production without bonus income.
const NODE_TAP_RANGE := 1.8
const NODE_REACH := 2.8
const NODE_ACTION_RANGE := 2.6
const NODE_APPROACH := 1.5
const NODE_LEVEL_BONUS := 0.10
const NODE_REGROW_TICK := 0.5
const NODE_LOD_FAR := 46.0
const NODE_LOD_TICK := 0.6
const NODE_SAVE_INTERVAL := 4.0
const NODE_VERB := {
	"tree": "act_chop",
	"berry": "act_pick",
	"rock": "act_mine_stone",
	"iron_rock": "act_mine_iron",
	"gold_vein": "act_mine_gold",
}
enum ActorKind { OTHER, RESOURCE_WORKER, HERO, BUILDER, RESIDENT, SOLDIER }

var camera: IsoCamera
var world: Node3D
var city_frame_root: Node3D
var environment_root: Node3D
var starter_visuals_active := false
var visuals: Dictionary = {}
var rng := RandomNumberGenerator.new()
var hud: CanvasLayer
var modal: Control
var resource_bar: ResourceBar
var nav: NavBar
var wanderers: Array = []
var hero_energy: float = ENERGY_MAX
# Preserve the controller API while scene changes retain paid production work.
var farm_state: Dictionary:
	get:
		return GameState.farm_state
	set(value):
		GameState.farm_state = value
var mine_progress: Dictionary:
	get:
		return GameState.mine_progress
	set(value):
		GameState.mine_progress = value
# Live gatherable world state; see ResourceNodes.gd for the data contract.
var resource_nodes = ResourceNodesScript.new()
var _building_sigs: Dictionary = {}
var _army_sig := ""
var _city_frame_sig := ""
var _civic_sites: Array = []
var _plot_sig := ""
var _worker_paths = KingdomPathPlannerScript.new()
var _worker_path_sig := ""
var _worker_path_version := 0
var _construction_sites: Array[String] = []
var _hero_command_marker: Node3D
var _gather_cooldown: float = 0.0
var _near_site := ""
var _action_row: Control
var _gather_btn: Button
var _energy_lbl: Label
var _crop_patch: Node3D
var _crop_overlay: StandardMaterial3D
var _site_bars: Dictionary = {}
var _meter_tick := 0.0
var _action_tick := 0.0
var _press_active := false
var _press_pointer := -1
var _press_timer := 0.0
var _press_pos := Vector2.ZERO
var _press_id := ""
var _dragging := false
var _drag_id := ""
var _drag_pos := Vector3.ZERO
var _drag_ghost: Node3D
var _drag_taps_backup := true
var _drag_from_mouse := false
var _drag_overlay: StandardMaterial3D
var _node_root: Node3D
var _node_visuals: Dictionary = {}
var _node_bars: Dictionary = {}
var _node_rng := RandomNumberGenerator.new()
var _target_node := ""
var _near_node := ""
var _node_job := NodeHarvestJob.new()
var _node_order_version := 0
var _regrow_tick := 0.0
var _node_lod_tick := 0.0
var _node_save_dirty := false
var _node_save_tick := 0.0
var _intelligence_tick := 0.0
var _next_task: Button
var _kingdom_cue: Label
var _joystick: KingdomJoystick
var _stick := Vector2.ZERO
var _stick_held := false
var _steer_velocity := Vector3.ZERO
var _cancel_action: Button
var _controls_open := true
var _foliage_materials: Dictionary = {}
var _toast_label: Label
var _toast_tween: Tween
var _footprint_cache: Dictionary = {}
var _ground_navigation_cache: Dictionary = {}
var bridge_system: KingdomBridges
var _selected_soldier: Dictionary = {}


func _ready() -> void:
	rng.seed = hash("malek_kingdom_scenery_v2")
	GameState.kingdom_sim_active = true
	MeshFactory.set_quality(GameState.quality())
	starter_visuals_active = _is_starter_mode()
	GameState.kingdom_sim_active = not starter_visuals_active
	world = Node3D.new()
	world.name = "KingdomWorld"
	add_child(world)
	_build_environment()
	_place_buildings()
	_setup_resource_nodes()
	_build_city_frame()
	_spawn_wanderers()
	camera = IsoCamera.new()
	# Close enough to read Malik and the keep; far zoom is capped so the map edge stays hidden.
	camera.distance = 18.0 if starter_visuals_active else 22.0
	camera.min_distance = 7.5
	camera.max_distance = 34.0
	# A slightly lower isometric angle reveals more facade and character anatomy.
	# Lower elevation reveals the keep facades, workers and surrounding terrain.
	camera.height_ratio = 0.70
	camera.yaw = 42.0
	camera.fov = 36.0
	# The basin is walkable out to the woodland ring, so the camera may follow the
	# king all the way out there instead of stopping at the old settlement window.
	# The limits come from the navigation region itself, so the camera can always
	# reach the last reachable node and never pans past the terrain.
	camera.bounds = KingdomBounds.camera_bounds()
	camera.focus = Vector3(0, 0, 1.2)
	camera.set_home(camera.focus, camera.distance)
	camera.double_tap_recenter = true
	camera.terrain_biome = "kingdom"
	add_child(camera)
	camera.fov = 36.0
	camera.world_tapped.connect(_on_tap)
	SkyWeather.set_weather(SkyWeather.CLEAR)
	var sky_weather := SkyWeather.new()
	sky_weather.name = "SkyWeather"
	add_child(sky_weather)
	if not TutorialDirector.step_changed.is_connected(_on_tutorial_step_changed):
		TutorialDirector.step_changed.connect(_on_tutorial_step_changed)
	_build_hud()
	bridge_system = KingdomBridges.new()
	add_child(bridge_system)
	bridge_system.setup(self)
	if App.pending_tab != "":
		var tab := App.pending_tab
		App.pending_tab = ""
		_on_tab(tab)
	GameState.buildings_changed.connect(_rebuild_buildings)
	GameState.buildings_changed.connect(_spawn_wanderers)
	GameState.army_changed.connect(_spawn_wanderers)
	if not GameState.resources_gained.is_connected(_on_resources_gained):
		GameState.resources_gained.connect(_on_resources_gained)
	if App.last_result.size() > 0:
		_toast("%s  ★%d" % [Loc.t("victory") if bool(App.last_result.get("win", false)) else Loc.t("defeat"), int(App.last_result.get("stars", 0))])
		App.last_result = {}


func _with_ground(point: Vector3) -> Vector3:
	# The navigation grid is flat (y = 0); the visible ground is not.
	return Vector3(point.x, _worker_paths.ground_height(point), point.z)


func _exit_tree() -> void:
	_cancel_king_order()
	if is_instance_valid(camera):
		camera.cancel_gestures()
	GameState.kingdom_sim_active = false
	GameState.settle_worker_stock()
	SaveSystem.save_game()


func _flat_distance(a: Vector3, b: Vector3) -> float:
	# Arrival is a ground-plane question: the king walking uphill must still be
	# counted as arrived even though his feet are three metres higher.
	return Vector2(a.x - b.x, a.z - b.z).length()


func slot_pos(id: String) -> Vector3:
	# SLOTS stays the single source of default positions; a building the player
	# dragged simply overrides its own entry from the save file.
	if SLOTS.has(id):
		return GameState.layout_pos(id, SLOTS[id])
	return GameState.layout_pos(id, Vector3.ZERO)


func _on_resources_gained(deltas: Dictionary, source: String) -> void:
	if world == null:
		return
	var at: Vector3 = slot_pos("warehouse") + Vector3(0, 1.4, 0)
	if source == "gather":
		at = slot_pos("gold_mine") + Vector3(0, 1.4, 0)
	elif source == "manual_gather" and _near_site != "":
		at = slot_pos(_near_site) + Vector3(0, 1.4, 0)
	for k in deltas.keys():
		var amt := int(deltas[k])
		if amt == 0:
			continue
		var col := Color(1, 1, 1, 1)
		if k == "gold":
			col = Color(1.0, 0.86, 0.28, 1)
		elif k == "food":
			col = Color(0.95, 0.55, 0.25, 1)
		MeshFactory.pickup_float(world, at, "+%d" % amt, col)


func _is_starter_mode() -> bool:
	return TutorialDirector.is_active() and GameState.tutorial_step < 4


func _build_environment() -> void:
	if is_instance_valid(environment_root):
		world.remove_child(environment_root)
		environment_root.queue_free()
	environment_root = Node3D.new()
	environment_root.name = "KingdomEnvironment"
	world.add_child(environment_root)
	# Stable scenery through scene returns and the tutorial's environment rebuild.
	var landscape_rng := RandomNumberGenerator.new()
	landscape_rng.seed = hash("malek_kingdom_scenery_v2")
	EnvironmentBuilder.build(environment_root, "kingdom", Vector2(32, 28), GameState.quality(), landscape_rng, starter_visuals_active, GameState.districts_unlocked >= 4)


func _on_tutorial_step_changed() -> void:
	var was_starter := starter_visuals_active
	var now_starter := _is_starter_mode()
	starter_visuals_active = now_starter
	GameState.kingdom_sim_active = not now_starter
	if was_starter != now_starter:
		_build_environment()
		_building_sigs.clear()
	_build_city_frame()
	_rebuild_buildings()
	# Keep Malik and the builders in place between tutorial steps; repopulate only
	# when the kingdom grows out of the starter camp and gains its garrison.
	if was_starter != now_starter:
		_spawn_wanderers()


func _build_city_frame() -> void:
	var signature := "%s|%s|%d|%s|%s" % [starter_visuals_active, GameState.quality(), GameState.districts_unlocked, GameState.tutorial_step >= 1, str(GameState.building_layout)]
	for id in SLOTS:
		signature += "|%s:%d:%s" % [id, GameState.building_level(str(id)), GameState.building_busy(str(id))]
	if signature == _city_frame_sig and is_instance_valid(city_frame_root):
		return
	_city_frame_sig = signature
	if is_instance_valid(city_frame_root):
		world.remove_child(city_frame_root)
		city_frame_root.queue_free()
	_civic_sites.clear()
	city_frame_root = Node3D.new()
	city_frame_root.name = "KingdomCityFrame"
	world.add_child(city_frame_root)
	if not starter_visuals_active:
		KingdomLand.add_boundary(city_frame_root, GameState.districts_unlocked)
	if _is_starter_mode():
		# One well and cart, without walls or decorative guard towers.
		var well := MeshFactory.make_well()
		well.name = "starter_well"
		well.position = Vector3(3.2, 0, 2.8)
		city_frame_root.add_child(well)
		var cart := MeshFactory.make_cart()
		cart.name = "starter_cart"
		cart.position = Vector3(-4.0, 0, 3.4)
		city_frame_root.add_child(cart)
		ModelLibrary.starter_camp_dressing(city_frame_root, GameState.quality())
		if GameState.tutorial_step >= 1 or GameState.building_level("farm") > 0:
			var farm_road := MeshFactory.make_road(8.0, 0.90)
			farm_road.name = "starter_farm_road"
			farm_road.position = Vector3(-4.5, 0.025, -1.5)
			farm_road.rotation.y = atan2(-10.0, -4.0)
			city_frame_root.add_child(farm_road)
		return

	var wall_lv := GameState.building_level("walls")
	var ring := 11.0 + 3.6 * float(GameState.districts_unlocked)
	if wall_lv > 0:
		var posts := 28 if GameState.quality() == "low" else (40 if GameState.quality() == "med" else 52)
		var outer := MeshFactory.make_palisade_ring(ring, ring * 0.88, posts, 1.45 + 0.08 * float(wall_lv))
		outer.name = "kingdom_palisade"
		city_frame_root.add_child(outer)

	# The keep remains the only permanent landmark at the beginning.
	var castle_pen := MeshFactory.make_palisade_ring(6.2, 6.2, 22 if GameState.quality() != "low" else 14, 1.15)
	castle_pen.name = "castle_pen"
	city_frame_root.add_child(castle_pen)

	if GameState.building_level("farm") > 0:
		# 2.4 m keeps the fence inside the farm's 3.0 m plate instead of
		# reaching into the neighbouring lumber yard.
		var farm_pen := MeshFactory.make_palisade_ring(2.4, 2.4, 14, 0.72)
		farm_pen.name = "farm_pen"
		farm_pen.position = slot_pos("farm")
		farm_pen.rotation_degrees.y = float(GameState.building_layout.get("farm", {}).get("yaw", 0.0))
		city_frame_root.add_child(farm_pen)

	var occupied: Array = []
	for id in SLOTS:
		occupied.append(_building_rect(str(id), slot_pos(str(id))))
	_civic_sites = KingdomGrowth.plan(GameState.building_level("castle"), occupied, resource_nodes.nodes if resource_nodes != null else [])
	_refresh_worker_navigation()
	# Omit disconnected derived homes from both rendering and collision.
	_civic_sites = _civic_sites.filter(func(site: Dictionary) -> bool: return not _worker_paths.route(Vector3(0, 0, 8), site.door, 0.4).is_empty())
	# Route streets around real footprints and through the keep gate.
	_refresh_worker_navigation()
	# Build only roads that lead to structures the player has actually built.
	for id in SLOTS.keys():
		if id == "castle" or not GameState.is_district_open(id):
			continue
		if GameState.building_level(str(id)) <= 0 and not GameState.building_busy(str(id)):
			continue
		var door := _building_approach(str(id))
		var route := _worker_paths.route(Vector3(0, 0, 8), door, 1.0)
		if route.size() < 2:
			continue
		var road := TerrainFactory.make_route_path(route, 1.55, GameState.quality())
		road.name = "KingdomRoad_%s" % id
		city_frame_root.add_child(road)
	# The main north/south lane is already blended into the terrain splat.

	if wall_lv > 0 or GameState.districts_unlocked >= 4:
		var marker := MeshFactory.make_knight_head_marker()
		marker.position = Vector3(0, 0, 16.4)
		city_frame_root.add_child(marker)
		for side in [-1.0, 1.0]:
			var torch := MeshFactory.make_torch()
			torch.name = "KingdomGateTorchLeft" if side < 0.0 else "KingdomGateTorchRight"
			torch.position = Vector3(side * 3.4, 0.0, 15.4)
			city_frame_root.add_child(torch)

	if GameState.building_level("watchtower") > 0:
		for side in [-1.0, 1.0]:
			var tower := MeshFactory.make_ladder_watchtower()
			tower.name = "GateWatchtowerLeft" if side < 0.0 else "GateWatchtowerRight"
			tower.position = Vector3(side * 4.6, 0, 15.8)
			city_frame_root.add_child(tower)

	# Resource piles are visual rewards for built production/storage structures.
	for id in ["farm", "lumber", "quarry", "gold_mine", "warehouse"]:
		if GameState.building_level(id) <= 0:
			continue
		var pile_kind := "food"
		if id == "lumber":
			pile_kind = "wood"
		elif id == "gold_mine":
			pile_kind = "gold"
		elif id == "warehouse":
			pile_kind = "cash"
		var pile := MeshFactory.make_resource_pile(pile_kind, 4)
		pile.position = slot_pos(str(id)) + Vector3(1.6, 0, 1.35)
		city_frame_root.add_child(pile)
	KingdomGrowth.build(city_frame_root, _civic_sites, GameState.quality(), _worker_paths)
	# Preserve inspectable road geometry and one complete set of connected rails.
	# Remaining fences, piles, platforms and civic meshes share material batches.
	for road in city_frame_root.find_children("KingdomRoad_*", "MeshInstance3D", true, false):
		road.set_meta("no_batch", true)
	for rail in castle_pen.find_children("palisade_rail_*", "MeshInstance3D", true, false):
		rail.set_meta("no_batch", true)
	city_frame_root.set_meta("meshes_merged", StaticBatcher.batch_static(city_frame_root))
	if is_instance_valid(bridge_system):
		bridge_system._rebuild_approaches()


func _building_approach(id: String) -> Vector3:
	# A centre-to-radius offset can land inside the next plot. Choose an open
	# edge of the measured footprint, preferring the street-facing south edge.
	var at := slot_pos(id)
	var rect := _building_rect(id, at)
	var candidates: Array[Vector3] = []
	if id == "farm":
		var yaw := deg_to_rad(float(GameState.building_layout.get(id, {}).get("yaw", 0.0)))
		candidates.append(at + Vector3(0, 0, 2.6).rotated(Vector3.UP, yaw))
	else:
		var yaw := deg_to_rad(float(GameState.building_layout.get(id, {}).get("yaw", 0.0)))
		candidates.append(at + Vector3(0, 0, 2.5).rotated(Vector3.UP, yaw))
	for offset in [0.5, 0.15, 0.85]:
		candidates.append(Vector3(lerpf(rect.position.x, rect.end.x, offset), 0, rect.end.y + 0.8))
		candidates.append(Vector3(rect.position.x - 0.8, 0, lerpf(rect.position.y, rect.end.y, offset)))
		candidates.append(Vector3(rect.end.x + 0.8, 0, lerpf(rect.position.y, rect.end.y, offset)))
		candidates.append(Vector3(lerpf(rect.position.x, rect.end.x, offset), 0, rect.position.y - 0.8))
	for candidate in candidates:
		var route := _worker_paths.route(Vector3(0, 0, 8), candidate, 0.8)
		if not route.is_empty():
			return route.back()
	return at


func _building_visible(id: String) -> bool:
	# Existing buildings remain visible even in migrated saves with closed districts.
	return id == "castle" or GameState.building_level(id) > 0 or GameState.building_busy(id)

func _place_buildings() -> void:
	for id in SLOTS.keys():
		_spawn_building(id)
	_spawn_locked_plots()


func _spawn_locked_plots() -> void:
	var parts: PackedStringArray = [str(_is_starter_mode()), str(GameState.tutorial_step >= 1), str(GameState.tutorial_step >= 3), str(GameState.districts_unlocked)]
	for id in SLOTS:
		parts.append("%s:%s" % [id, _building_visible(str(id))])
	var signature := ",".join(parts)
	if signature == _plot_sig:
		return
	_plot_sig = signature
	for id in SLOTS.keys():
		var marker_name := "KingdomLocked_%s" % id
		for old_name in [marker_name, "KingdomPlot_%s" % id]:
			var old := world.get_node_or_null(old_name)
			if is_instance_valid(old):
				world.remove_child(old)
				old.free()
		if id == "castle" or _building_visible(id):
			continue
		if _is_starter_mode():
			var is_tutorial_plot: bool = (id == "farm" and GameState.tutorial_step >= 1) or (id == "barracks" and GameState.tutorial_step >= 3)
			if not is_tutorial_plot:
				continue
		var pad := MeshFactory.make_plot()
		pad.name = "KingdomPlot_%s" % id if GameState.is_district_open(id) else marker_name
		pad.set_meta("building_id", id)
		pad.set_meta("district_locked", not GameState.is_district_open(id))
		pad.position = slot_pos(str(id))
		pad.scale = Vector3(0.85, 0.7, 0.85)
		if GameState.is_district_open(id):
			var label := MeshFactory.make_nameplate(Loc.building_name(id))
			label.position = Vector3(0, 1.0, 0)
			pad.add_child(label)
		world.add_child(pad)


func _spawn_building(id: String) -> void:
	if visuals.has(id) and is_instance_valid(visuals[id]):
		visuals[id].queue_free()
	visuals.erase(id)
	if not _building_visible(id):
		return
	var lv := GameState.building_level(id)
	var busy := GameState.building_busy(id)
	# A site that was building a moment ago and is not any more has just finished:
	# the rebuild that lands here is the completion, so it gets the upgrade burst.
	var previous: String = str(_building_sigs.get(id, ""))
	var just_finished := previous.ends_with("_true") and not busy and lv > 0
	var vis := BuildingNode.new()
	vis.name = "KingdomBuilding_%s" % id
	vis.configure(id, lv, busy, starter_visuals_active and id == "castle", just_finished)
	vis.position = slot_pos(id)
	vis.rotation_degrees.y = float(GameState.building_layout.get(id, {}).get("yaw", 0.0))
	world.add_child(vis)
	visuals[id] = vis
	_building_sigs[id] = "%d_%s" % [lv, busy]


func _rebuild_buildings() -> void:
	# Dynamic expansion uses the same owned environment as a loaded settlement.
	# The path root is its idempotency marker; never duplicate hamlets on signals.
	if not starter_visuals_active and GameState.districts_unlocked >= 4 and is_instance_valid(environment_root) and environment_root.find_child("kingdom_hamlet_paths", true, false) == null:
		EnvironmentBuilder.add_kingdom_settlement_dressing(environment_root, GameState.quality(), rng)
	for id in SLOTS.keys():
		var vis_now := _building_visible(id)
		var sig := "%d_%s" % [GameState.building_level(id), GameState.building_busy(id)]
		if vis_now and str(_building_sigs.get(id, "")) == sig and visuals.has(id) and is_instance_valid(visuals[id]):
			continue
		if not vis_now:
			_building_sigs.erase(id)
		# _spawn_building needs the PREVIOUS busy signature to recognize the
		# completion and play its existing upgrade burst exactly once.
		_spawn_building(id)
	_build_city_frame()
	_refresh_worker_navigation()
	_spawn_locked_plots()


func _army_signature() -> String:
	var parts: PackedStringArray = []
	for uid in GameState.army.keys():
		parts.append("%s:%d" % [str(uid), GameState.available_army(str(uid))])
	parts.sort()
	var heroes: PackedStringArray = []
	for hid in GameState.unlocked_hero_ids():
		heroes.append(str(hid))
	heroes.sort()
	return "%s|%s|%s|%d|%d:%d:%d:%d:%d:%d:%d" % [",".join(parts), ",".join(heroes), starter_visuals_active, GameState.building_level("hero_hall"), GameState.building_level("farm"), GameState.building_level("lumber"), GameState.building_level("quarry"), GameState.building_level("iron_mine"), GameState.building_level("gold_mine"), GameState.building_level("walls"), GameState.building_level("barracks")]


func _worker_identity(actor: Dictionary) -> String:
	var kind := _actor_kind(actor)
	if kind == ActorKind.RESOURCE_WORKER:
		return "resource:" + str(actor.get("site", ""))
	if kind == ActorKind.BUILDER:
		return "builder:%d" % int(actor.get("index", 0))
	return ""


func _actor_kind(actor: Dictionary) -> int:
	if actor.has("_kind"):
		return int(actor["_kind"])
	match str(actor.get("kind", "")):
		"resource_worker":
			return ActorKind.RESOURCE_WORKER
		"hero":
			return ActorKind.HERO
		"builder":
			return ActorKind.BUILDER
		"resident":
			return ActorKind.RESIDENT
		"soldier":
			return ActorKind.SOLDIER
	return ActorKind.OTHER


func _spawn_wanderers() -> void:
	var sig := _army_signature() + "|civic:%s" % str(_civic_sites)
	if sig == _army_sig and wanderers.size() > 0:
		return
	_army_sig = sig
	_refresh_worker_navigation()
	# Army changes and new sites rebuild the roster. Keep continuing workers,
	# their cargo and their routes instead of teleporting them back to work.
	var continuing_workers: Dictionary = {}
	for w in wanderers:
		if not w.has("n") or not is_instance_valid(w["n"]):
			continue
		var identity := _worker_identity(w)
		if identity != "" and not continuing_workers.has(identity):
			continuing_workers[identity] = w
		else:
			w["n"].queue_free()
	wanderers.clear()
	var spots := [Vector3(-6.5, 0, 8.2), Vector3(6.5, 0, 8.2), Vector3(-7.5, 0, -1.5), Vector3(7.5, 0, -1.5), Vector3(0, 0, 10.5)]
	var i := 0
	for uid in GameState.army.keys():
		var c := GameState.available_army(str(uid))
		if c <= 0:
			continue
		var vis := str(Catalog.units.get(uid, {}).get("visual", uid))
		var blob := MeshFactory.make_troop_blob(c, 0, vis)
		blob.position = spots[i % spots.size()] + Vector3(float(i / spots.size()) * 1.6, 0, 0)
		world.add_child(blob)
		wanderers.append({"n": blob, "t": blob.position, "bob": rng.randf() * TAU, "still": true, "kind": "troop_group", "_kind": ActorKind.OTHER, "unit_id": str(uid), "count": c})
		i += 1
	# Malik is the first and only hero on the opening screen. He stands beside
	# the keep as the player's ruler; later heroes appear only after the Hero Hall exists.
	var hero_spots: Array = []
	for offset in HERO_SPOT_OFFSETS:
		hero_spots.append(slot_pos("hero_hall") + offset)
	var hero_index := 0
	for hero_id in GameState.unlocked_hero_ids():
		if not GameState.is_active_hero(str(hero_id)):
			continue
		if starter_visuals_active and str(hero_id) != "malik":
			continue
		if not starter_visuals_active and GameState.building_level("hero_hall") <= 0 and str(hero_id) != "malik":
			continue
		var hero_def: Dictionary = Catalog.heroes.get(str(hero_id), {})
		var hero_visual := str(hero_def.get("visual", "hero_%s" % str(hero_id)))
		var hero_model := MeshFactory.make_unit(hero_visual, 0, true)
		var hero_root := Node3D.new()
		hero_root.name = "KingdomHero_%s" % str(hero_id)
		hero_root.add_child(hero_model)
		if str(hero_id) == "malik":
			hero_root.position = Vector3(2.8, 0, 3.2) if starter_visuals_active else _worker_paths.nearest_open(Vector3(2.8, 0, 5.5))
			hero_root.rotation_degrees.y = -35.0
			hero_root.scale = Vector3.ONE * 1.12
		else:
			hero_root.position = hero_spots[hero_index % hero_spots.size()]
			hero_root.scale = Vector3.ONE * 1.05
		var label_text := "الملك مالك" if str(hero_id) == "malik" else str(hero_def.get("name_ar", hero_id))
		var hero_label := MeshFactory.make_nameplate(label_text)
		hero_label.name = "HeroNameplate"
		# The hero model is intentionally enlarged; counter-scale its label so text stays world-sized.
		hero_label.scale = Vector3(1.0 / hero_root.scale.x, 1.0 / hero_root.scale.y, 1.0 / hero_root.scale.z)
		hero_label.position = Vector3(0, 2.35 if hero_visual == "hero_faris" else 1.85, 0)
		hero_root.add_child(hero_label)
		hero_root.add_child(MeshFactory.make_blob_shadow(0.55))
		world.add_child(hero_root)
		var hero_actor := {"n": hero_root, "t": hero_root.position, "bob": rng.randf() * TAU, "still": true, "kind": "hero", "_kind": ActorKind.HERO, "hero_id": str(hero_id)}
		if str(hero_id) == "malik" and not starter_visuals_active:
			hero_actor["still"] = false
			hero_actor["patrol"] = [hero_root.position, Vector3(3.1, 0, 5.7), Vector3(0.8, 0, 6.2), Vector3(1.0, 0, 3.7)]
			hero_actor["patrol_index"] = 0
			hero_actor["patrol_wait"] = 3.0
		wanderers.append(hero_actor)
		hero_index += 1

	# Two builders form the tiny starting crew. When the farm enters construction,
	# they walk from the keep's camp to the farm scaffold instead of roaming the map.
	var worker_spots := [Vector3(-4.8, 0, 4.2), Vector3(-6.2, 0, 5.4)] if starter_visuals_active else [
		slot_pos("warehouse") + Vector3(2.1, 0, -1.9),
		slot_pos("lumber") + Vector3(2.2, 0, 1.9),
		slot_pos("quarry") + Vector3(-2.2, 0, 1.9),
	]
	for worker_index in worker_spots.size():
		var identity := "builder:%d" % worker_index
		if not starter_visuals_active and continuing_workers.has(identity):
			wanderers.append(continuing_workers[identity])
			continuing_workers.erase(identity)
			continue
		var worker := _make_worker(worker_index)
		worker.position = worker_spots[worker_index]
		world.add_child(worker)
		var home := worker.position
		var target := slot_pos("farm") + Vector3(-1.0 if worker_index == 0 else 1.0, 0, 0.8)
		var builder_actor := {"n": worker, "t": home + Vector3(0.7, 0, 0.3), "home": home, "target": target, "worker": true, "site": "farm", "index": worker_index, "bob": rng.randf() * TAU, "still": false, "_kind": ActorKind.OTHER}
		if not starter_visuals_active:
			builder_actor["kind"] = "builder"
			builder_actor["_kind"] = ActorKind.BUILDER
			builder_actor["phase"] = "idle"
			builder_actor["t"] = home
		wanderers.append(builder_actor)
	if not starter_visuals_active:
		var sites: Array = []
		for sid in ["farm", "lumber", "quarry", "iron_mine", "gold_mine"]:
			if GameState.building_level(str(sid)) > 0:
				sites.append(str(sid))
		for si in sites.size():
			var site_id := str(sites[si])
			var identity := "resource:" + site_id
			if continuing_workers.has(identity):
				wanderers.append(continuing_workers[identity])
				continuing_workers.erase(identity)
				continue
			var site_worker := _make_worker(worker_spots.size() + si)
			site_worker.name = "KingdomResourceWorker_%s" % site_id
			# The farm has a 2.4 m palisade ring. The former 2.0/1.1 m
			# offset placed the worker inside the rails, visibly clipping the
			# fence through the character. Spawn outside the fence footprint.
			var work_offset := Vector3(3.4, 0, 2.6) if site_id == "farm" else Vector3(2.0, 0, 1.1)
			site_worker.position = _worker_paths.nearest_open(slot_pos(site_id) + work_offset)
			var cargo := _make_worker_cargo(site_id)
			site_worker.add_child(cargo)
			cargo.visible = false
			world.add_child(site_worker)
			wanderers.append({"n": site_worker, "t": site_worker.position, "home": site_worker.position, "worker": true, "kind": "resource_worker", "_kind": ActorKind.RESOURCE_WORKER, "phase": "work", "phase_time": 1.0 + float(si) * 0.3, "cargo": cargo, "site": site_id, "index": worker_spots.size() + si, "bob": rng.randf() * TAU, "still": false})

	if not starter_visuals_active and GameState.building_level("barracks") > 0:
		var yard := slot_pos("barracks")
		for gi in 3:
			var guard := Node3D.new()
			guard.name = "KingdomYardGuard_%d" % gi
			var model := MeshFactory.make_unit("swordsman" if gi != 1 else "spearman", 0, false)
			guard.add_child(model)
			guard.position = yard + Vector3(-1.4 + float(gi) * 1.35, 0, 2.15)
			guard.rotation_degrees.y = 180.0
			world.add_child(guard)
			wanderers.append({"n": guard, "t": guard.position, "bob": rng.randf() * TAU, "still": true, "kind": "soldier", "_kind": ActorKind.SOLDIER})
	# Entrance guards are part of the established kingdom, not its first minute.
	if not starter_visuals_active and GameState.building_level("walls") > 0:
		for side in [-1.0, 1.0]:
			var guard_root := Node3D.new()
			guard_root.name = "KingdomGateGuardLeft" if side < 0.0 else "KingdomGateGuardRight"
			var guard_model := MeshFactory.make_unit("shield", 0, false)
			guard_model.scale = Vector3.ONE * 0.78
			guard_root.add_child(guard_model)
			guard_root.position = Vector3(side * 2.65, 0, 17.1)
			guard_root.rotation_degrees.y = 180.0
			world.add_child(guard_root)
			wanderers.append({"n": guard_root, "t": guard_root.position, "bob": rng.randf() * TAU, "still": false, "kind": "gate_guard", "_kind": ActorKind.OTHER, "patrol": [guard_root.position, Vector3(side * 4.0, 0, 17.1)], "patrol_index": 0, "patrol_wait": 2.0 + absf(side)})

	# A bounded civilian roster uses the same route follower as working crews.
	# These residents carry no resources and never participate in the economy.
	var doors: Array = []
	for home in city_frame_root.find_children("CivicHome_*", "Node3D", true, false):
		doors.append(home.get_meta("door"))
	if doors.size() >= 2:
		for resident_index in (2 if GameState.building_level("castle") >= 6 else 1):
			var resident := Node3D.new()
			resident.name = "KingdomResident_%d" % resident_index
			resident.add_child(MeshFactory.make_unit("worker", 0, false))
			resident.position = _with_ground(_worker_paths.nearest_open(doors[resident_index]))
			world.add_child(resident)
			wanderers.append({"n": resident, "t": resident.position, "kind": "resident", "_kind": ActorKind.RESIDENT, "still": false, "doors": doors, "visit": resident_index, "rest": 1.0, "bob": 0.0})

	# Removed sites are freed; route versioning sends survivors around new
	# obstacles. Continuing actors avoided allocating replacement models.
	for retired in continuing_workers.values():
		resource_nodes.release("worker:" + str(retired.get("site", "")))
		if int(retired.get("carried", 0)) > 0:
			GameState.deliver_worker_stock(str(WORKER_RESOURCE.get(str(retired.get("site", "")), "")))
		var retired_node: Node = retired.get("n")
		if is_instance_valid(retired_node):
			retired_node.queue_free()

	# Resolve skeleton/animation nodes once, not by recursive tree search every frame.
	for actor in wanderers:
		var actor_node: Node = actor["n"]
		# Yard guards and site crews can be authored under a roof overhang.
		# Start on an open body-sized cell so collision cannot trap a new unit.
		if actor_node is Node3D and not _worker_paths.is_walkable(actor_node.position):
			actor_node.position = _with_ground(_worker_paths.nearest_open(actor_node.position))
			actor["t"] = actor_node.position
		var animation := ModelLibrary.find_anim(actor_node)
		actor["anim"] = animation
		actor["idle_clip"] = ModelLibrary.idle_animation_name(animation)
		actor["walk_clip"] = ModelLibrary.walk_animation_name(animation)
		actor["run_clip"] = ModelLibrary.run_animation_name(animation)
		actor["work_clip"] = ""
		if animation != null and _actor_kind(actor) in [ActorKind.RESOURCE_WORKER, ActorKind.BUILDER, ActorKind.HERO]:
			for animation_name in animation.get_animation_list():
				if ModelLibrary._clip_basename(str(animation_name)) == "attack":
					actor["work_clip"] = str(animation_name)
					break
		if animation == null:
			actor["leg_l"] = actor_node.find_child("leg_l", true, false)
			actor["leg_r"] = actor_node.find_child("leg_r", true, false)


func _refresh_worker_navigation() -> void:
	var signature_parts: PackedStringArray = []
	var obstacles: Array = []
	obstacles.append_array(KingdomGrowth.obstacles(_civic_sites))
	for site in _civic_sites:
		signature_parts.append("civic:%s" % str(site.rect))
	var busy_sites: Array[String] = []
	for id in SLOTS:
		var busy := GameState.building_busy(str(id))
		if busy:
			busy_sites.append(str(id))
		if GameState.building_level(str(id)) <= 0 and not busy:
			continue
		signature_parts.append(str(id))
		# Obstacles grow with the model: a level-10 keep is 1.28x its level-1
		# footprint, so a fixed 1.6 m radius let workers walk through halls.
		var base := 3.0 if id == "castle" else 1.6
		var radius := base * ModelLibrary.building_scale(str(id), GameState.building_level(str(id)))
		signature_parts.append("%d" % int(round(radius * 100.0)))
		var at := slot_pos(str(id))
		# Dragging a building must rebuild the grid, so its position is part of
		# the signature just like its radius.
		signature_parts.append("%d:%d" % [int(round(at.x * 10.0)), int(round(at.z * 10.0))])
		# Hollow courtyards and the farm gate stay usable; stamp their walls
		# separately instead of filling the entire measured placement rectangle.
		if id == "castle" and not starter_visuals_active:
			obstacles.append_array(_castle_obstacles())
		elif id == "farm":
			obstacles.append({"position": at, "radius": radius})
		else:
			signature_parts.append("ground:%d:%s" % [GameState.building_level(str(id)), str(GameState.building_layout.get(id, {}).get("yaw", 0.0))])
			obstacles.append_array(_ground_building_obstacles(str(id), at))
	# Every resource node is solid ground: the king stands beside the trunk, never
	# inside it, and the workers walk around the grove instead of through it.
	# The farm palisade is real geometry, not a circular building footprint.
	# Stamp its timber rail segments as narrow obstacles so workers route around
	# the fence and use the deliberately open south gate instead of clipping it.
	if GameState.building_level("farm") > 0:
		var farm_center: Vector3 = slot_pos("farm")
		var farm_yaw := deg_to_rad(float(GameState.building_layout.get("farm", {}).get("yaw", 0.0)))
		signature_parts.append("farm_yaw:%f" % farm_yaw)
		var fence_rx := 2.4
		var fence_rz := 2.4
		var fence_posts := 14
		for fence_index in fence_posts:
			var angle0 := TAU * float(fence_index) / float(fence_posts)
			var angle1 := TAU * float(fence_index + 1) / float(fence_posts)
			var mid_angle := wrapf((angle0 + angle1) * 0.5, -PI, PI)
			# make_palisade_ring leaves this gate opening clear.
			if absf(wrapf(mid_angle - PI * 0.5, -PI, PI)) < 0.50:
				continue
			var p0 := Vector3(cos(angle0) * fence_rx, 0.0, sin(angle0) * fence_rz)
			var p1 := Vector3(cos(angle1) * fence_rx, 0.0, sin(angle1) * fence_rz)
			var midpoint := farm_center + ((p0 + p1) * 0.5).rotated(Vector3.UP, farm_yaw)
			# Half the rail span plus its thickness keeps adjacent stamps joined.
			obstacles.append({"position": midpoint, "radius": 0.59})
	var trunks: Array = resource_nodes.nodes if resource_nodes != null else []
	for node in trunks:
		var at: Vector3 = node["pos"]
		signature_parts.append("%s:%.2f:%.2f" % [node["id"], at.x, at.z])
	_construction_sites = busy_sites
	for record in GameState.bridges.values():
		signature_parts.append("%s:%s" % [record.id, record.state])
	var signature := ",".join(signature_parts)
	if signature == _worker_path_sig:
		return
	_worker_path_sig = signature
	_worker_paths.configure(obstacles, trunks, GameState.bridges.values())
	_worker_path_version += 1
	GameState.kingdom_sim_active = not starter_visuals_active


func _ground_building_obstacles(id: String, at: Vector3) -> Array:
	var building: Node3D = visuals.get(id)
	var model: Node3D = building.get_node_or_null("vis") if is_instance_valid(building) else null
	var yaw := deg_to_rad(float(GameState.building_layout.get(id, {}).get("yaw", 0.0)))
	var key := "%s:%s:%s" % [str(model.get_instance_id() if is_instance_valid(model) else 0), str(at), str(yaw)]
	var cached: Dictionary = _ground_navigation_cache.get(id, {})
	if str(cached.get("key", "")) == key:
		return cached.obstacles
	var ground_rects: Array = model.get_meta("navigation_rects", []) if is_instance_valid(model) else []
	var result: Array = []
	if ground_rects.is_empty():
		result.append({"rect": _building_rect(id, at)})
	for value in ground_rects:
		var rect: Rect2 = value
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for corner in [rect.position, rect.end, Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y)]:
			var rotated: Vector2 = corner.rotated(-yaw) + Vector2(at.x, at.z)
			lo = lo.min(rotated)
			hi = hi.max(rotated)
		result.append({"rect": Rect2(lo, hi - lo)})
	_ground_navigation_cache[id] = {"key": key, "obstacles": result}
	return result


func _castle_obstacles() -> Array:
	var level := clampi(GameState.building_level("castle"), 1, 10)
	var scale := ModelLibrary.building_scale("castle", level)
	var half := (3.25 + 0.85 * float(level - 1) / 9.0) * scale
	var width := 0.65 * scale
	var blocks: Array = []
	blocks.append({"rect": Rect2(-half - width * 0.5, -half, width, half * 2)})
	blocks.append({"rect": Rect2(half - width * 0.5, -half, width, half * 2)})
	# The south/front curtain is two sections with a real gate opening at x=0.
	blocks.append({"rect": Rect2(-half, half - width * 0.5, half - 1.1, width)})
	blocks.append({"rect": Rect2(1.1, half - width * 0.5, half - 1.1, width)})
	for side in [-1.0, 1.0]:
		blocks.append({"position": Vector3(side * half, 0, half), "radius": 1.1 * scale})
		if level >= 3:
			blocks.append({"position": Vector3(side * half, 0, -half), "radius": 1.1 * scale})
		if level >= 6:
			blocks.append({"position": Vector3(side * half, 0, 0), "radius": 1.1 * scale})
	blocks.append({"rect": Rect2(-half, -half - width * 0.5, half * 2, width)})
	var keep_w := (2.45 + 0.10 * float(level - 1)) * scale
	var keep_d := (2.05 + 0.085 * float(level - 1)) * scale
	blocks.append({"rect": Rect2(-keep_w * 0.5, -0.55 * scale - keep_d * 0.5, keep_w, keep_d)})
	return blocks


func _storage_destination(actor: Dictionary) -> Vector3:
	var lane := float(int(actor.get("index", 0)) % 5)
	if GameState.building_level("warehouse") > 0:
		return slot_pos("warehouse") + Vector3(-3.3, 0, -2.0 + lane * 1.3)
	return slot_pos("castle") + Vector3(-3.0 + lane * 1.5, 0, 9.5)


func _send_worker(actor: Dictionary, destination: Vector3) -> void:
	var worker: Node3D = actor.get("n")
	if not is_instance_valid(worker):
		return
	_refresh_worker_navigation()
	var route: Array[Vector3] = _worker_paths.route(worker.position, destination)
	for i in route.size():
		route[i] = _with_ground(route[i])
	actor["route"] = route
	actor["route_index"] = 0
	actor["route_version"] = _worker_path_version
	actor["route_destination"] = _with_ground(destination)
	actor["route_retry"] = 3.0
	actor["trip_target"] = route.back() if not route.is_empty() else _with_ground(destination)
	# If no path exists, wait rather than walking through a building.
	actor["t"] = route[0] if not route.is_empty() else worker.position


func _advance_worker_route(actor: Dictionary, delta: float) -> void:
	var worker: Node3D = actor.get("n")
	if not is_instance_valid(worker) or not actor.has("route_destination"):
		return
	if int(actor.get("route_version", -1)) != _worker_path_version:
		_send_worker(actor, actor["route_destination"])
	var route: Array = actor.get("route", [])
	if route.is_empty():
		actor["route_retry"] = float(actor.get("route_retry", 3.0)) - delta
		if float(actor["route_retry"]) <= 0.0:
			_send_worker(actor, actor["route_destination"])
		return
	var target: Vector3 = actor.get("trip_target", worker.position)
	# Reaching the destination geometrically does not prove that intervening
	# waypoints were followed: a wall can separate two nearby positions.
	var index := int(actor.get("route_index", 0))
	while index < route.size() and worker.position.distance_to(route[index]) < 0.2:
		index += 1
	actor["route_index"] = index
	actor["t"] = route[index] if index < route.size() else target


func _tick_resident(actor: Dictionary, delta: float) -> void:
	_advance_worker_route(actor, delta)
	var node: Node3D = actor.n
	if actor.has("route_destination") and _flat_distance(node.position, actor.trip_target) > 0.35:
		return
	actor.rest = float(actor.rest) - delta
	if float(actor.rest) > 0.0:
		return
	actor.visit = (int(actor.visit) + 1) % actor.doors.size()
	actor.rest = 3.0
	_send_worker(actor, actor.doors[actor.visit])


func _tick_builder(actor: Dictionary, delta: float, sites: Array) -> void:
	var worker: Node3D = actor.get("n")
	if not is_instance_valid(worker):
		return
	_advance_worker_route(actor, delta)
	var home: Vector3 = actor.get("home", worker.position)
	var job := ""
	if not sites.is_empty():
		job = str(sites[int(actor.get("index", 0)) % sites.size()])
	if job != str(actor.get("job", "")):
		actor["job"] = job
		if job == "":
			actor["phase"] = "return"
			_send_worker(actor, home)
		elif SLOTS.has(job):
			var site: Vector3 = slot_pos(job)
			var offset := Vector3(-2.0 + float(int(actor.get("index", 0)) % 3) * 1.4, 0, 2.5)
			actor["phase"] = "to_build"
			_send_worker(actor, site + offset)
	var phase := str(actor.get("phase", "idle"))
	if phase in ["to_build", "return"]:
		var target: Vector3 = actor.get("trip_target", worker.position)
		if not (actor.get("route", []) as Array).is_empty() and int(actor.get("route_index", 0)) >= (actor.get("route", []) as Array).size() and worker.position.distance_to(target) < 0.2:
			actor["phase"] = "building" if phase == "to_build" else "idle"
			actor["t"] = target


func _tick_patrol(actor: Dictionary, delta: float) -> void:
	var actor_node: Node3D = actor.get("n")
	var route: Array = actor.get("patrol", [])
	if not is_instance_valid(actor_node) or route.size() < 2:
		return
	var destination: Vector3 = actor.get("t", actor_node.position)
	if actor_node.position.distance_to(destination) > 0.2:
		return
	actor["patrol_wait"] = maxf(0.0, float(actor.get("patrol_wait", 0.0)) - delta)
	if float(actor["patrol_wait"]) <= 0.0:
		var next_index := (int(actor.get("patrol_index", 0)) + 1) % route.size()
		actor["patrol_index"] = next_index
		actor["t"] = route[next_index]
		actor["patrol_wait"] = 2.5


func _make_worker_cargo(site: String) -> Node3D:
	var cargo := Node3D.new()
	cargo.name = "WorkerCargo"
	cargo.position = Vector3(0.0, 1.05, 0.28)
	var colors := {"farm": Color(0.73, 0.61, 0.37), "lumber": Color(0.39, 0.24, 0.12), "quarry": Color(0.53, 0.51, 0.46), "iron_mine": Color(0.39, 0.43, 0.47), "gold_mine": Color(0.74, 0.54, 0.20)}
	var bundle := MeshFactory.add_box(cargo, Vector3.ZERO, Vector3(0.48, 0.40, 0.30), colors.get(site, Color(0.6, 0.5, 0.3)))
	bundle.name = "WorkerCargoBundle"
	MeshFactory.add_box(cargo, Vector3(0, 0, 0.16), Vector3(0.10, 0.42, 0.035), Color(0.30, 0.20, 0.12)).name = "WorkerCargoStrap"
	return cargo


func _production_worker_active(site: String, caps: Dictionary = {}) -> bool:
	if not WORKER_RESOURCE.has(site) or GameState.building_level(site) <= 0:
		return false
	var resource := str(WORKER_RESOURCE[site])
	var storage := caps if not caps.is_empty() else GameState.storage_caps()
	return int(GameState.resources.get(resource, 0)) < int(storage.get(resource, 0))


func _tick_resource_worker(actor: Dictionary, delta: float, caps: Dictionary = {}) -> void:
	var site := str(actor.get("site", ""))
	var worker: Node3D = actor.get("n")
	var cargo: Node3D = actor.get("cargo")
	if not is_instance_valid(worker) or not is_instance_valid(cargo):
		return
	if _tick_crop_job(actor, delta):
		return
	if _tick_field_job(actor, delta):
		return
	_advance_worker_route(actor, delta)
	var phase := str(actor.get("phase", "work"))
	var home: Vector3 = actor.get("home", worker.position)
	# Recover already-earned cargo if a layout edit blocks its return route.
	if phase in ["to_store", "to_site"]:
		actor["trip_age"] = float(actor.get("trip_age", 0.0)) + delta
		if float(actor["trip_age"]) >= 75.0:
			if int(actor.get("carried", 0)) > 0:
				GameState.deliver_worker_stock(str(WORKER_RESOURCE.get(site, "food")))
				actor["carried"] = 0
				SaveSystem.save_game()
			actor["trip_age"] = 0.0
			actor["job_blocked"] = true
			actor["phase"] = "to_site"
			cargo.visible = false
			_send_worker(actor, home)
			return
	else:
		actor["trip_age"] = 0.0
	if phase == "parked":
		# Automatic workers were re-enabled: walk back to the site and resume.
		actor["phase"] = "to_site"
		_send_worker(actor, home)
		return
	# Finish an already visible delivery before resting; this never grants stock.
	if not _production_worker_active(site, caps) and phase not in ["to_store", "unload"]:
		if phase != "rest":
			_send_worker(actor, home)
		actor["phase"] = "rest"
		cargo.visible = false
		return
	if phase == "rest":
		actor["phase"] = "to_site"
		_send_worker(actor, home)
		return
	if phase == "to_site":
		var target: Vector3 = actor.get("trip_target", home)
		if not (actor.get("route", []) as Array).is_empty() and int(actor.get("route_index", 0)) >= (actor.get("route", []) as Array).size() and worker.position.distance_to(target) < 0.2:
			actor["home"] = target
			actor["phase"] = "work"
			actor["phase_time"] = 2.0
			actor["t"] = target
	elif phase == "work":
		actor["phase_time"] = maxf(0.0, float(actor.get("phase_time", 0.0)) - delta)
		if float(actor["phase_time"]) <= 0.0:
			if site == "farm" and _assign_crop_job(actor):
				return
			if _assign_field_job(actor):
				return
			var resource := str(WORKER_RESOURCE.get(site, "food"))
			actor["carried"] = GameState.take_worker_stock(resource)
			var destination := _storage_destination(actor)
			_send_worker(actor, destination)
			actor["phase"] = "to_store"
			cargo.visible = int(actor.get("carried", 0)) > 0
	elif phase == "to_store":
		var target: Vector3 = actor.get("trip_target", worker.position)
		if not (actor.get("route", []) as Array).is_empty() and int(actor.get("route_index", 0)) >= (actor.get("route", []) as Array).size() and worker.position.distance_to(target) < 0.2:
			actor["phase"] = "unload"
			var resource := str(WORKER_RESOURCE.get(site, "food"))
			if int(actor.get("carried", 0)) > 0:
				GameState.deliver_worker_stock(resource)
				actor["carried"] = 0
				SaveSystem.save_game()
			actor["phase_time"] = 1.2
			cargo.visible = false
	elif phase == "unload":
		actor["phase_time"] = maxf(0.0, float(actor.get("phase_time", 0.0)) - delta)
		if float(actor["phase_time"]) <= 0.0:
			actor["phase"] = "to_site"
			_send_worker(actor, home)


func _assign_crop_job(actor: Dictionary) -> bool:
	if _farm_phase() != "ready" or GameState.resource_room("food") <= 0 or int(GameState.worker_cargo.get("food", 0)) > 0:
		return false
	var worker: Node3D = actor.get("n")
	var yaw := deg_to_rad(float(GameState.building_layout.get("farm", {}).get("yaw", 0.0)))
	var gate := slot_pos("farm") + Vector3(0, 0, 2.4).rotated(Vector3.UP, yaw)
	var route: Array = _worker_paths.route(worker.position, gate, 1.0)
	if route.is_empty() or _flat_distance(route.back(), slot_pos("farm")) >= GATHER_RANGE:
		actor["job_blocked"] = true
		return false
	actor["crop_stamp"] = float(farm_state.get("planted_at", 0.0))
	actor["crop_timeout"] = 60.0
	actor["phase"] = "to_crop"
	actor["phase_time"] = 2.0
	_send_worker(actor, route.back())
	return true


func _tick_crop_job(actor: Dictionary, delta: float) -> bool:
	if not actor.has("crop_stamp"):
		return false
	var worker: Node3D = actor.get("n")
	actor["crop_timeout"] = float(actor.get("crop_timeout", 0.0)) - delta
	var valid := _farm_phase() == "ready" and float(actor["crop_stamp"]) == float(farm_state.get("planted_at", 0.0)) and GameState.resource_room("food") > 0
	if not valid or float(actor["crop_timeout"]) <= 0.0:
		actor.erase("crop_stamp")
		actor["phase"] = "to_site"
		_send_worker(actor, actor["home"])
		return true
	_advance_worker_route(actor, delta)
	if _flat_distance(worker.position, slot_pos("farm")) >= GATHER_RANGE:
		return true
	actor["phase"] = "field_work"
	actor["phase_time"] = maxf(0.0, float(actor["phase_time"]) - delta)
	if float(actor["phase_time"]) > 0.0:
		return true
	actor.erase("crop_stamp")
	actor["carried"] = _claim_crop_reward(true)
	actor["phase"] = "to_store"
	actor["job_blocked"] = false
	(actor["cargo"] as Node3D).visible = int(actor["carried"]) > 0
	_send_worker(actor, _storage_destination(actor))
	return true


func _make_worker(index: int) -> Node3D:
	var root := Node3D.new()
	root.name = "KingdomWorker_%d" % index
	var body := MeshFactory.make_builder()
	body.scale = Vector3.ONE
	root.add_child(body)
	var plate := MeshFactory.make_nameplate("عامل")
	plate.modulate = Color(0.92, 0.86, 0.70)
	plate.position = Vector3(0, 2.15, 0)
	root.add_child(plate)
	return root


func _assign_field_job(actor: Dictionary) -> bool:
	var site := str(actor.get("site", ""))
	var resource := str(WORKER_RESOURCE.get(site, ""))
	if int(GameState.worker_stock.get(resource, 0)) <= 0 or int(GameState.worker_cargo.get(resource, 0)) > 0:
		return false
	var worker: Node3D = actor.get("n")
	var owner := "worker:" + site
	var candidates: Array = []
	for node in resource_nodes.nodes:
		if str(ResourceNodes.KINDS[str(node["kind"])]["res"]) == resource and resource_nodes.available(str(node["id"]), owner):
			candidates.append(node)
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _flat_distance(worker.position, a["pos"]) < _flat_distance(worker.position, b["pos"]))
	for i in mini(4, candidates.size()):
		var node: Dictionary = candidates[i]
		var at: Vector3 = node["pos"]
		var route: Array = _worker_paths.route(worker.position, _approach_point(at, worker.position), 1.0)
		if route.is_empty() or _flat_distance(route.back(), at) > NODE_ACTION_RANGE:
			continue
		if not resource_nodes.claim(str(node["id"]), owner):
			continue
		actor["field_node"] = str(node["id"])
		actor["phase"] = "to_node"
		actor["job_timeout"] = 75.0
		_send_worker(actor, route.back())
		return true
	actor["job_blocked"] = not candidates.is_empty()
	return false


func _tick_field_job(actor: Dictionary, delta: float) -> bool:
	var id := str(actor.get("field_node", ""))
	if id == "":
		return false
	var owner := "worker:" + str(actor.get("site", ""))
	var worker: Node3D = actor.get("n")
	var node := resource_nodes.node_by_id(id)
	actor["job_timeout"] = float(actor.get("job_timeout", 75.0)) - delta
	if node.is_empty() or not resource_nodes.available(id, owner) or float(actor["job_timeout"]) <= 0.0:
		resource_nodes.release(owner)
		actor.erase("field_node")
		actor["phase"] = "to_site"
		actor["job_blocked"] = true
		_send_worker(actor, actor["home"])
		return true
	_advance_worker_route(actor, delta)
	if str(actor.get("phase", "")) == "to_node":
		var route: Array = actor.get("route", [])
		if not route.is_empty() and int(actor.get("route_index", 0)) >= route.size() and _flat_distance(worker.position, node["pos"]) <= NODE_ACTION_RANGE:
			actor["phase"] = "field_work"
			actor["phase_time"] = float(resource_nodes.spec(id).get("work", 2.0))
			actor["job_blocked"] = false
		return true
	if str(actor.get("phase", "")) != "field_work":
		return true
	if _flat_distance(worker.position, node["pos"]) > NODE_ACTION_RANGE:
		actor["job_timeout"] = 0.0
		return true
	actor["phase_time"] = maxf(0.0, float(actor.get("phase_time", 0.0)) - delta)
	if float(actor["phase_time"]) > 0.0:
		return true
	var resource := str(resource_nodes.spec(id).get("res", "wood"))
	if int(GameState.worker_stock.get(resource, 0)) <= 0:
		resource_nodes.release(owner)
	else:
		var paid := resource_nodes.complete_harvest(id, GameState.now(), owner)
		if not paid.is_empty():
			# Service existing production, never add the manual yield a second time.
			actor["carried"] = GameState.take_worker_stock(resource)
			_save_nodes()
			SaveSystem.save_game()
			_swap_node_visual(id)
	actor.erase("field_node")
	actor["phase"] = "to_store"
	var cargo: Node3D = actor.get("cargo")
	cargo.visible = int(actor.get("carried", 0)) > 0
	var destination := _storage_destination(actor)
	_send_worker(actor, destination)
	return true


func _rotate_building(id: String) -> void:
	if id == "castle" or GameState.building_busy(id) or GameState.building_level(id) <= 0:
		return
	var placed: Dictionary = GameState.building_layout.get(id, {}).duplicate()
	var at := slot_pos(id)
	placed["x"] = at.x
	placed["z"] = at.z
	placed["yaw"] = fposmod(float(placed.get("yaw", 0.0)) + 90.0, 360.0)
	# Turning preserves the same resource, road and entrance clearances as moving.
	if not _layout_allowed(id, at, float(placed["yaw"])):
		_toast(Loc.t("arrange_blocked"))
		return
	GameState.building_layout[id] = placed
	_rebuild_after_layout(id)
	SaveSystem.save_game()
	_show_command_marker(at)
	_clear_modal()


func _task_choice(validate_route := true) -> Dictionary:
	if GameState.building_level("farm") > 0 and _farm_phase() == "ready" and GameState.resource_room("food") > 0:
		return {"kind": "farm", "text": Loc.t("harvest_ready")}
	if GameState.can_expand_district():
		return {"kind": "expand", "text": Loc.t("expansion_ready")}
	var hero: Node3D = _hero_actor("malik").get("n")
	if is_instance_valid(hero):
		var candidates: Array = []
		for node in resource_nodes.nodes:
			var id := str(node["id"])
			var res := str(resource_nodes.spec(id).get("res", "wood"))
			if not resource_nodes.available(id, "king") or GameState.resource_room(res) <= 0:
				continue
			candidates.append(node)
		candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _flat_distance(hero.position, a["pos"]) < _flat_distance(hero.position, b["pos"]))
		# Bound expensive searches even in a developed kingdom.
		for i in mini(4, candidates.size()):
			var node: Dictionary = candidates[i]
			if not validate_route:
				return {"kind": "node", "id": str(node["id"]), "text": Loc.t("next_resource")}
			var route: Array = _worker_paths.route(hero.position, _approach_point(node["pos"], hero.position), 1.0)
			if not route.is_empty() and _flat_distance(route.back(), node["pos"]) <= NODE_ACTION_RANGE:
				return {"kind": "node", "id": str(node["id"]), "text": Loc.t("next_resource")}
	return {"kind": "castle", "text": Loc.t("review_castle")}


func _refresh_kingdom_cues() -> void:
	if not is_instance_valid(_next_task):
		return
	var show := not TutorialDirector.is_active() and modal != null and not modal.visible
	_next_task.visible = show
	_kingdom_cue.visible = show
	if not show:
		return
	# Cues never run A* periodically. A tap validates the live destination.
	_next_task.text = str(_task_choice(false)["text"])
	var blocked := 0
	var active := 0
	for actor in wanderers:
		if bool(actor.get("job_blocked", false)):
			blocked += 1
		elif _actor_kind(actor) == ActorKind.RESOURCE_WORKER and str(actor.get("phase", "")) not in ["rest", "parked"]:
			active += 1
	_kingdom_cue.text = Loc.t("workers_blocked") % blocked if blocked > 0 else (Loc.t("kingdom_working") if active > 0 else Loc.t("workers_idle"))
	var full: PackedStringArray = []
	for key in ["food", "wood", "stone", "iron", "gold"]:
		if GameState.resource_room(key) <= 0:
			full.append(Loc.t(key))
	if not full.is_empty():
		_kingdom_cue.text = Loc.t("storage_full_resources") % "، ".join(full)


func _on_next_task() -> void:
	if TutorialDirector.is_active() or modal.visible:
		return
	var task := _task_choice()
	match str(task["kind"]):
		"expand":
			_open_expand()
		"farm":
			_cancel_node_action()
			var yaw := deg_to_rad(float(GameState.building_layout.get("farm", {}).get("yaw", 0.0)))
			var at := slot_pos("farm") + Vector3(0, 0, 2.4).rotated(Vector3.UP, yaw)
			_command_hero(at)
			camera.set_focus_clamped(at)
		"node":
			var id := str(task["id"])
			_command_hero_to_node(id)
			camera.set_focus_clamped(resource_nodes.node_by_id(id)["pos"])
		_:
			_open_building("castle")


func _move_wanderer(actor: Dictionary, delta: float) -> bool:
	var node: Node3D = actor.get("n")
	if not is_instance_valid(node) or bool(actor.get("still", false)):
		return false
	var destination: Vector3 = actor.get("t", node.position)
	var offset := Vector2(destination.x - node.position.x, destination.z - node.position.z)
	var remaining := offset.length()
	var dt := maxf(delta, 0.0)
	# Commanded heroes ask for a brisker walk than the idle roamers; every other
	# actor keeps the historic 1.55 m/s because the key is optional.
	var cruise := maxf(0.35, float(actor.get("walk_speed", 1.55)))
	var target_speed := cruise if remaining > 0.05 else 0.0
	var speed := move_toward(float(actor.get("speed", 0.0)), target_speed, dt * 3.2)
	actor["speed"] = speed
	if remaining <= 0.001 or dt <= 0.0:
		return false
	var facing := atan2(-offset.x, -offset.y)
	node.rotation.y = lerp_angle(node.rotation.y, facing, clampf(dt * 6.0, 0.0, 1.0))
	# Walk on the ground plane, then follow the same analytic height field the
	# terrain mesh was built from: the king no longer floats over a ridge.
	var step := minf(remaining, speed * dt)
	# Avoid actor overlap using a small, walkable side step at crossing paths.
	var proposed := node.position + Vector3(offset.x / remaining, 0, offset.y / remaining) * step
	for other in wanderers:
		# Grid routes already avoid solid geometry. Personal-space sidesteps
		# must not wedge a routed unit between a stationary peer and a wall.
		if actor.has("route_destination"):
			break
		var peer: Node3D = other.get("n")
		if not is_instance_valid(peer) or peer == node or str(other.get("kind", "")) == "troop_group":
			continue
		var gap := _flat_distance(node.position, peer.position)
		if gap < 0.65 and _flat_distance(proposed, peer.position) < gap - 0.001:
			var side := Vector2(-offset.y, offset.x)
			var candidate := node.position + Vector3(side.x / remaining, 0, side.y / remaining) * step
			if not _worker_paths.is_walkable(candidate) or _flat_distance(candidate, peer.position) <= gap:
				side = -side
				candidate = node.position + Vector3(side.x / remaining, 0, side.y / remaining) * step
			if _worker_paths.is_walkable(candidate) and _flat_distance(candidate, peer.position) > gap:
				offset = side
			else:
				step = 0.0
			break
	var motion := Vector3(offset.x / remaining, 0, offset.y / remaining) * step
	# Route cells include obstacle padding and diagonal corner checks. Probe
	# the centre along each short segment; joystick steering additionally uses
	# the planner's body probes because its direction has no prevalidated path.
	var substeps := maxi(1, ceili(motion.length() / 0.12))
	for part in substeps:
		var next := node.position + motion / float(substeps)
		if _worker_path_version > 0 and not _worker_paths.is_walkable(next):
			break
		node.position = next
	# The keep bowl is level, so the height sample is only paid for actors that are
	# actually out on the slopes. This keeps the settlement's per-frame cost flat
	# on a phone while the king still hugs every ridge he crosses.
	var ground := 0.0
	if absf(node.position.x) > 15.0 or absf(node.position.z) > 15.0:
		ground = _worker_paths.ground_height(node.position)
	node.position.y = lerpf(node.position.y, ground, clampf(dt * 9.0, 0.0, 1.0))
	return Vector2(destination.x - node.position.x, destination.z - node.position.z).length() > 0.18


func _hero_actor(hero_id: String) -> Dictionary:
	for actor in wanderers:
		if _actor_kind(actor) == ActorKind.HERO and str(actor.get("hero_id", "")) == hero_id:
			return actor
	return {}


func _stop_king_motion() -> void:
	_steer_velocity = Vector3.ZERO
	var actor := _hero_actor("malik")
	var hero: Node3D = actor.get("n")
	if not is_instance_valid(hero):
		return
	actor["commanded"] = false
	actor["still"] = true
	actor["route"] = []
	actor["patrol"] = []
	actor["speed"] = 0.0
	actor["t"] = hero.position


func _on_steering(direction: Vector2, held: bool) -> void:
	if held and (modal.visible or _dragging or TutorialDirector.is_active()):
		_joystick.release()
		return
	if held and not _stick_held:
		_cancel_node_action(NodeHarvestJob.REASON_RETARGET)
		_stop_king_motion()
		_press_active = false
		camera.begin_actor_steering()
		if _worker_path_version == 0:
			_refresh_worker_navigation()
	if held and direction != Vector2.ZERO and _node_job.is_running():
		_cancel_node_action(NodeHarvestJob.REASON_LEFT_SITE)
	_stick = direction
	_stick_held = held
	if not held or direction == Vector2.ZERO:
		_stop_king_motion()


func _cancel_king_order() -> void:
	if is_instance_valid(_joystick):
		_joystick.release()
	_cancel_node_action()
	_stop_king_motion()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_press_pointer = -1
		_press_active = false
		if _dragging:
			_finish_drag()
		_cancel_king_order()
		if is_instance_valid(camera):
			camera.cancel_gestures()


func _steer_king(actor: Dictionary, delta: float) -> bool:
	var hero: Node3D = actor.get("n")
	if not is_instance_valid(hero) or _stick == Vector2.ZERO:
		return false
	var dt := clampf(delta, 0.0, 0.05)
	var right := camera.global_basis.x
	var back := camera.global_basis.z
	right.y = 0
	back.y = 0
	var desired := (right.normalized() * _stick.x + back.normalized() * _stick.y) * HERO_WALK_SPEED * 1.35
	_steer_velocity = _steer_velocity.move_toward(desired, dt * 16.0)
	var previous := hero.position
	hero.position = _worker_paths.slide_motion(previous, _steer_velocity * dt)
	hero.position.y = _worker_paths.ground_height(hero.position)
	var moved := _flat_distance(previous, hero.position) > 0.001
	actor["speed"] = _steer_velocity.length() if moved else 0.0
	actor["t"] = hero.position
	actor["still"] = true
	if moved:
		hero.rotation.y = lerp_angle(hero.rotation.y, atan2(-_steer_velocity.x, -_steer_velocity.z), 1.0 - exp(-dt * 14.0))
		camera.follow_actor(hero.position, dt)
	return moved


func _update_king_foliage() -> void:
	# Fade every nearby individual crown so a dense grove cannot leave a second
	# opaque canopy over the king after the nearest few trees have been handled.
	# Shared alternate materials are created once, never on each steering frame.
	var hero: Node3D = _hero_actor("malik").get("n")
	if not is_instance_valid(hero) or not is_instance_valid(camera):
		return
	var crowns := get_tree().get_nodes_in_group("kingdom_foliage_crowns")
	for crown in crowns:
		if not world.is_ancestor_of(crown):
			continue
		var close := camera.distance < 24.0 and _flat_distance(hero.global_position, crown.global_position) < 8.0
		for canopy in crown.get_children():
			if not canopy is MeshInstance3D:
				continue
			if not canopy.has_meta("opaque_foliage"):
				canopy.set_meta("opaque_foliage", canopy.material_override)
			var opaque: StandardMaterial3D = canopy.get_meta("opaque_foliage") as StandardMaterial3D
			if opaque == null:
				continue
			if close:
				var key := opaque.get_rid().get_id()
				if not _foliage_materials.has(key):
					var faded_material := opaque.duplicate() as StandardMaterial3D
					faded_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					faded_material.albedo_color.a = 0.08
					_foliage_materials[key] = faded_material
				canopy.material_override = _foliage_materials[key]
			else:
				canopy.material_override = opaque


func _command_hero(point: Vector3) -> void:
	if is_instance_valid(_joystick):
		_joystick.release()
	# The king is the player's avatar: one tap on open ground is one order.
	var actor := _hero_actor("malik")
	if actor.is_empty():
		return
	var hero: Node3D = actor.get("n")
	if not is_instance_valid(hero):
		return
	if _worker_path_version == 0:
		# A fresh camp has an empty building signature, so the navigation grid
		# was never configured; force the first pass before asking for a route.
		_worker_path_sig = ""
		_refresh_worker_navigation()
	# The planner works in grid space (y = 0); every waypoint is lifted onto the
	# terrain so arrival checks and the marker agree with the visible ground.
	var destination := _with_ground(_worker_paths.nearest_open(Vector3(point.x, 0.0, point.z)))
	actor["commanded"] = true
	actor["still"] = false
	actor["walk_speed"] = HERO_WALK_SPEED
	# Idle patrols would otherwise steal the order back within a few seconds.
	actor["patrol"] = []
	actor["patrol_wait"] = 0.0
	actor["speed"] = maxf(float(actor.get("speed", 0.0)), 0.4)
	_route_hero(actor, destination)
	_show_command_marker(destination)
	AudioManager.play_click()


func _route_hero(actor: Dictionary, destination: Vector3) -> void:
	var hero: Node3D = actor.get("n")
	if not is_instance_valid(hero):
		return
	var route: Array[Vector3] = _worker_paths.route(hero.position, destination)
	for i in route.size():
		route[i] = _with_ground(route[i])
	actor["route"] = route
	actor["route_index"] = 0
	actor["route_version"] = _worker_path_version
	actor["route_destination"] = destination
	# No path means "stay put"; walking straight at the keep would clip through it.
	actor["t"] = route[0] if not route.is_empty() else hero.position


func _show_command_marker(at: Vector3) -> void:
	if is_instance_valid(_hero_command_marker):
		_hero_command_marker.queue_free()
	_hero_command_marker = null
	if not is_instance_valid(world):
		return
	var marker := Node3D.new()
	marker.name = "HeroCommandMarker"
	marker.position = Vector3(at.x, at.y + 0.06, at.z)
	marker.add_child(MeshFactory.make_blob_shadow(0.5))
	marker.scale = Vector3(0.45, 1.0, 0.45)
	world.add_child(marker)
	_hero_command_marker = marker
	# One expanding ground ring, tweened: no dynamic lights and no GPU particles.
	var tween := create_tween()
	tween.tween_property(marker, "scale", Vector3(1.15, 1.0, 1.15), 0.22)
	tween.tween_interval(0.30)
	tween.tween_property(marker, "scale", Vector3(0.05, 1.0, 0.05), 0.28)
	tween.tween_callback(marker.queue_free)


func _tick_commanded_hero(actor: Dictionary, _delta: float) -> void:
	var hero: Node3D = actor.get("n")
	if not is_instance_valid(hero) or not bool(actor.get("commanded", false)):
		return
	if int(actor.get("route_version", -1)) != _worker_path_version:
		# A building finished or moved: replan instead of walking the stale path.
		_route_hero(actor, actor.get("route_destination", hero.position))
	var route: Array = actor.get("route", [])
	if route.is_empty():
		# Nothing walkable: stand down instead of holding a stale order forever.
		if _target_node != "":
			_cancel_node_action(NodeHarvestJob.REASON_LEFT_SITE)
		actor["commanded"] = false
		actor["still"] = true
		actor["t"] = hero.position
		actor["speed"] = 0.0
		return
	var index := int(actor.get("route_index", 0))
	# Consume every waypoint already reached, so the next target is always ahead.
	while index < route.size() and _flat_distance(hero.position, route[index]) < 0.30:
		index += 1
	actor["route_index"] = index
	var destination: Vector3 = actor.get("route_destination", hero.position)
	if index < route.size():
		destination = route[index]
	actor["t"] = destination
	# Reaching an intermediate waypoint is never completion of the order. The
	# former 0.30/0.32 tolerance gap could stop a long trip at its first corner.
	if index < route.size():
		return
	if _flat_distance(hero.position, destination) > 0.32:
		return
	# Arrived: stand on the ordered spot instead of resuming the idle patrol loop.
	actor["commanded"] = false
	actor["still"] = true
	actor["route"] = []
	actor["t"] = hero.position
	actor["speed"] = 0.0
	# The walk is done, so the node job may now accept the harvest press.
	if _target_node != "" and str(actor.get("target_node", "")) == str(_target_node):
		_node_job.arrive(_target_node)


func _nearest_resource_site() -> String:
	# The hero must stand next to a working, unlocked production site.
	var actor := _hero_actor("malik")
	var hero: Node3D = actor.get("n")
	if not is_instance_valid(hero):
		return ""
	var best := ""
	var best_distance := GATHER_RANGE
	for key in WORKER_RESOURCE.keys():
		var site := str(key)
		if GameState.building_level(site) <= 0 or not GameState.is_district_open(site):
			continue
		var at := slot_pos(site)
		var distance := Vector2(at.x - hero.position.x, at.z - hero.position.z).length()
		if distance < best_distance:
			best_distance = distance
			best = site
	return best


func _resource_color(resource: String) -> Color:
	match resource:
		"food":
			return Color(0.95, 0.72, 0.30)
		"wood":
			return Color(0.55, 0.36, 0.18)
		"stone":
			return Color(0.72, 0.72, 0.68)
		"iron":
			return Color(0.62, 0.68, 0.74)
		"gold":
			return Color(1.0, 0.84, 0.28)
	return Color(0.9, 0.9, 0.9)


func _gather_amount(site: String, level: int) -> int:
	# Manual rewards scale with the building level but never with research, so
	# they cannot compound the passive economy.
	var base := float(GATHER_BASE.get(site, 8))
	return int(round(base * (1.0 + 0.12 * float(level))))


func _spawn_manual_cargo(actor: Dictionary, site: String) -> void:
	var hero: Node3D = actor.get("n")
	if not is_instance_valid(hero):
		return
	var previous := hero.get_node_or_null("manual_cargo")
	if is_instance_valid(previous):
		previous.free()
	var cargo := _make_worker_cargo(site)
	cargo.name = "manual_cargo"
	hero.add_child(cargo)
	if get_tree() == null:
		return
	get_tree().create_timer(0.9).timeout.connect(func() -> void:
		if is_instance_valid(cargo):
			cargo.queue_free()
	)


func _hero_gather_feedback(actor: Dictionary, site: String, resource: String, gained: int,
		message_key := "") -> void:
	var hero: Node3D = actor.get("n")
	if not is_instance_valid(hero):
		return
	actor["phase"] = "gather"
	actor["phase_time"] = 0.9
	_start_site_pose(actor, site)
	_spawn_manual_cargo(actor, site)
	if is_instance_valid(world):
		var from := hero.position + Vector3(0, 0.35, 0)
		CombatVfx.melee_hit(world, from, slot_pos(site), _resource_color(resource))
	AudioManager.play_hit()
	if gained > 0:
		var key := message_key if message_key != "" else "manual_gather_done"
		_toast(Loc.t(key) % gained)


func _on_manual_gather() -> void:
	if _gather_cooldown > 0.0:
		return
	var site := _near_site if _near_site != "" else _nearest_resource_site()
	if not _can_work_site(site):
		return
	var actor := _hero_actor("malik")
	if actor.is_empty():
		return
	var resource := str(WORKER_RESOURCE[site])
	if hero_energy < GATHER_COST:
		_toast(Loc.t("manual_gather_tired"))
		return
	if GameState.resource_room(resource) <= 0:
		_toast(Loc.t("storage_full"))
		return
	var level := GameState.building_level(site)
	var amount := _gather_amount(site, level)
	hero_energy = maxf(0.0, hero_energy - GATHER_COST)
	_gather_cooldown = GATHER_COOLDOWN
	# Every manual gain goes through GameState so caps, the resource signal and
	# the quest hooks keep applying exactly as they do for passive income.
	var before := int(GameState.resources.get(resource, 0))
	GameState.add_resources({resource: amount}, "manual_gather")
	var gained := int(GameState.resources.get(resource, 0)) - before
	if gained > 0 and QuestManager != null:
		QuestManager.notify_manual_gather(gained)
	_hero_gather_feedback(actor, site, resource, gained)
	_save_manual_production()


func _farm_phase() -> String:
	var phase := str(farm_state.get("phase", "empty"))
	if phase != "growing":
		return phase
	var elapsed := GameState.now() - float(farm_state.get("planted_at", 0.0))
	if elapsed >= float(farm_state.get("grow_seconds", FARM_GROW_SECONDS)):
		return "ready"
	return "growing"


func _farm_remaining() -> float:
	if _farm_phase() != "growing":
		return 0.0
	var elapsed := GameState.now() - float(farm_state.get("planted_at", 0.0))
	return maxf(0.0, float(farm_state.get("grow_seconds", FARM_GROW_SECONDS)) - elapsed)


func _spend(amount: int, resource: String) -> bool:
	# Same bookkeeping as every other purchase: clamp, then announce the change.
	var cost := EconomyMath.empty_res()
	cost[resource] = amount
	if not EconomyMath.can_afford(GameState.resources, cost):
		return false
	EconomyMath.sub_res(GameState.resources, cost)
	GameState.resources_changed.emit()
	return true


func _action_state() -> Dictionary:
	# One button, four verbs; the text comes from the site the king stands on and
	# from the live node he was sent to.
	var blocked := hero_energy < GATHER_COST or _gather_cooldown > 0.0
	var info := {"text": Loc.t("act_gather"), "disabled": blocked}
	if _node_job.is_running():
		return {"text": "%s %d%%" % [Loc.t(_node_verb(_node_job.kind)), int(_node_job.progress(GameState.now()) * 100)], "disabled": true}
	if _near_site == "":
		if _near_node != "":
			return _node_action_state(_near_node, blocked)
		info["text"] = ""
		info["disabled"] = true
		return info
	if _near_site == "farm":
		var phase := _farm_phase()
		if phase == "growing":
			info["text"] = "%s %d%s" % [Loc.t("act_growing"), ceili(_farm_remaining()), Loc.t("seconds")]
			info["disabled"] = true
			return info
		if phase == "ready":
			info["text"] = "%s %s" % [Loc.t("act_harvest"), Loc.t("food")]
			info["disabled"] = blocked or GameState.resource_room("food") <= 0
			return info
		info["text"] = "%s %s" % [Loc.t("act_plant"), Loc.t("food")]
		var seedless := int(GameState.resources.get("food", 0)) < FARM_SEED_COST
		info["disabled"] = bool(info["disabled"]) or seedless
		return info
	if mine_progress.has(_near_site):
		var share := int(round(float(mine_progress[_near_site]) * 100.0))
		info["text"] = "%s %d%%" % [Loc.t("act_extract"), share]
		return info
	info["text"] = "%s %s" % [Loc.t("act_gather"), Loc.t(str(WORKER_RESOURCE.get(_near_site, "food")))]
	return info


func _on_action() -> void:
	if _stick.length_squared() > 0.01 or (is_instance_valid(modal) and modal.visible):
		return
	# One job at a time: a running node harvest owns the king's energy.
	if _node_job.is_running():
		return
	if _near_site == "":
		if _near_node != "":
			_begin_node_harvest()
		return
	if _near_site == "farm":
		var phase := _farm_phase()
		if phase == "ready":
			_on_harvest()
		elif phase == "empty":
			_on_plant()
		return
	if mine_progress.has(_near_site):
		_on_mine_swing(_near_site)
		return
	_on_manual_gather()


func _on_plant() -> void:
	if _gather_cooldown > 0.0:
		return
	if not _can_work_site("farm"):
		return
	if _farm_phase() != "empty":
		return
	if hero_energy < GATHER_COST:
		_toast(Loc.t("manual_gather_tired"))
		return
	if int(GameState.resources.get("food", 0)) < FARM_SEED_COST:
		_toast(Loc.t("plant_no_seed"))
		return
	# Lock the field before _spend emits resources_changed. A save or another
	# planting request from that signal must already see the paid crop.
	_gather_cooldown = GATHER_COOLDOWN
	farm_state["phase"] = "growing"
	farm_state["planted_at"] = GameState.now()
	farm_state["grow_seconds"] = FARM_GROW_SECONDS
	if not _spend(FARM_SEED_COST, "food"):
		farm_state["phase"] = "empty"
		farm_state["planted_at"] = 0.0
		_gather_cooldown = 0.0
		return
	hero_energy = maxf(0.0, hero_energy - GATHER_COST)
	_save_manual_production()
	var actor := _hero_actor("malik")
	if not actor.is_empty():
		actor["phase"] = "gather"
		actor["phase_time"] = 0.9
		_start_site_pose(actor, "farm")
	AudioManager.play_click()
	if is_instance_valid(world):
		var hero: Node3D = actor.get("n")
		var from := slot_pos("farm")
		if is_instance_valid(hero):
			from = hero.position + Vector3(0, 0.35, 0)
		CombatVfx.melee_hit(world, from, slot_pos("farm"), Color(0.55, 0.78, 0.35))
	_toast(Loc.t("plant_done"))


func _on_harvest() -> void:
	if _gather_cooldown > 0.0:
		return
	if not _can_work_site("farm"):
		return
	if _farm_phase() != "ready":
		return
	if hero_energy < GATHER_COST:
		_toast(Loc.t("manual_gather_tired"))
		return
	if GameState.resource_room("food") <= 0:
		# A ripe crop waits in the field instead of being harvested into a full store.
		_toast(Loc.t("storage_full"))
		return
	hero_energy = maxf(0.0, hero_energy - GATHER_COST)
	_gather_cooldown = GATHER_COOLDOWN
	var gained := _claim_crop_reward()
	if gained > 0 and QuestManager != null:
		QuestManager.notify_manual_gather(gained)
	_save_manual_production()
	var actor := _hero_actor("malik")
	if not actor.is_empty():
		_hero_gather_feedback(actor, "farm", "food", gained, "harvest_done")
	else:
		AudioManager.play_hit()
		_toast(Loc.t("harvest_done") % gained)


func _claim_crop_reward(into_cargo := false) -> int:
	# King and farmer share one consume-before-signal transaction. A late worker
	# arrival cannot collect a crop already harvested or replanted by the king.
	if _farm_phase() != "ready" or GameState.resource_room("food") <= 0:
		return 0
	if into_cargo and int(GameState.worker_cargo.get("food", 0)) > 0:
		return 0
	var level := maxi(1, GameState.building_level("farm"))
	var amount := mini(GameState.resource_room("food"), int(round(FARM_HARVEST_BASE * (1.0 + 0.12 * float(level)))))
	farm_state["phase"] = "empty"
	farm_state["planted_at"] = 0.0
	if into_cargo:
		GameState.worker_cargo["food"] = amount
		GameState.resources_changed.emit()
	else:
		GameState.add_resources({"food": amount}, "manual_gather")
	if QuestManager != null:
		QuestManager.notify_harvest()
	_save_manual_production()
	return amount


func _on_mine_swing(site: String) -> void:
	if _gather_cooldown > 0.0:
		return
	if not mine_progress.has(site) or not _can_work_site(site):
		return
	var actor := _hero_actor("malik")
	if actor.is_empty():
		return
	var resource := str(WORKER_RESOURCE.get(site, "stone"))
	if hero_energy < GATHER_COST:
		_toast(Loc.t("manual_gather_tired"))
		return
	if GameState.resource_room(resource) <= 0:
		_toast(Loc.t("storage_full"))
		return
	hero_energy = maxf(0.0, hero_energy - GATHER_COST)
	_gather_cooldown = GATHER_COOLDOWN
	var progress := float(mine_progress.get(site, 0.0)) + MINE_STEP
	_hero_gather_feedback(actor, site, resource, 0)
	if progress < 0.999:
		mine_progress[site] = progress
		_save_manual_production()
		_update_progress_bar(site)
		return
	# Meter full: pay an amount derived from the building's own hourly rate, so a
	# manual cycle can never outrun a high-level passive economy.
	mine_progress[site] = 0.0
	var level := maxi(1, GameState.building_level(site))
	var passive := float(EconomyMath.production_for(site, level).get(resource, 0.0))
	var base := float(GATHER_BASE.get(site, 8)) * (1.0 + 0.12 * float(level))
	var amount := int(round(base + passive * MINE_PAYOUT_SHARE))
	var before := int(GameState.resources.get(resource, 0))
	GameState.add_resources({resource: amount}, "manual_gather")
	var gained := int(GameState.resources.get(resource, 0)) - before
	_update_progress_bar(site)
	if gained > 0 and QuestManager != null:
		QuestManager.notify_manual_gather(gained)
	if gained > 0:
		_toast("%s %d %s" % [Loc.t("mine_payout_done"), gained, Loc.t(resource)])
	_save_manual_production()


func _can_work_site(site: String) -> bool:
	# The HUD is refreshed once per frame; a click queued before a movement or
	# layout change must recheck the actual site instead of trusting _near_site.
	if _node_job.is_running():
		return false
	var hero: Node3D = _hero_actor("malik").get("n")
	if not is_instance_valid(hero) or not WORKER_RESOURCE.has(site):
		return false
	var at := slot_pos(site)
	if GameState.building_level(site) <= 0 or not GameState.is_district_open(site) or Vector2(hero.position.x - at.x, hero.position.z - at.z).length() >= GATHER_RANGE:
		_toast(Loc.t("manual_gather_far"))
		return false
	return true


func _save_manual_production() -> void:
	# The crop grows faster than the autosave interval. Persist each deliberate
	# action, not each growth frame, with its spend/reward in the same snapshot.
	var saver := get_node_or_null("/root/SaveSystem")
	if saver != null:
		saver.save_game()


func _update_action_row(force := true, elapsed := 0.0) -> void:
	if not force:
		_action_tick = maxf(0.0, _action_tick - elapsed)
		if _action_tick > 0.0:
			return
		_action_tick = 0.12
	if _action_row == null or _gather_btn == null or _energy_lbl == null:
		return
	_near_site = _nearest_resource_site()
	_near_node = _reachable_target_node()
	var controls_open := modal != null and not modal.visible and not _dragging and not TutorialDirector.is_active()
	if _controls_open and not controls_open:
		_cancel_king_order()
		camera.cancel_gestures()
	_controls_open = controls_open
	if is_instance_valid(_joystick):
		_joystick.visible = controls_open
	if is_instance_valid(_cancel_action):
		_cancel_action.visible = controls_open and (_node_job.is_running() or bool(_hero_actor("malik").get("commanded", false)))
	var show := (_near_site != "" or _near_node != "") and controls_open
	if _action_row.visible != show:
		_action_row.visible = show
	if not show:
		return
	var state := _action_state()
	var energy_text := "%s %d%%" % [Loc.t("hero_energy"), int(round(hero_energy))]
	if _energy_lbl.text != energy_text:
		_energy_lbl.text = energy_text
	if _gather_btn.text != str(state["text"]):
		_gather_btn.text = str(state["text"])
	_gather_btn.disabled = bool(state["disabled"]) or _stick.length_squared() > 0.01


func _make_progress_bar(meter: String) -> Node3D:
	# Two boxes: a dark track and a gold fill that grows from the left edge.
	# No textures, no lights, no particles - safe on the GL compatibility path.
	var root := Node3D.new()
	root.name = "Meter_%s" % meter
	# The bar is turned to face the camera, so its local +Z is the side the player
	# sees: the fill must sit in front of the track or it is hidden by it.
	var size := Vector3(PROGRESS_BAR_WIDTH, 0.14, 0.05)
	var track := MeshFactory.add_box(root, Vector3(0, 0, 0.0), size, Color(0.10, 0.10, 0.12))
	track.name = "track"
	var fill_size := Vector3(PROGRESS_BAR_WIDTH, 0.10, 0.05)
	var fill := MeshFactory.add_box(root, Vector3(0, 0, 0.06), fill_size, Color(0.95, 0.78, 0.26))
	fill.name = "fill"
	return root


func _update_progress_bar(meter: String) -> void:
	var bar: Node3D = _site_bars.get(meter)
	if not is_instance_valid(bar):
		return
	var share := 0.0
	if meter == "farm":
		var phase := _farm_phase()
		if phase == "growing":
			var total := maxf(0.1, float(farm_state.get("grow_seconds", FARM_GROW_SECONDS)))
			share = clampf(1.0 - _farm_remaining() / total, 0.0, 1.0)
		elif phase == "ready":
			share = 1.0
	else:
		share = clampf(float(mine_progress.get(meter, 0.0)), 0.0, 1.0)
	_apply_bar_share(bar, share)


func _apply_bar_share(bar: Node3D, share: float) -> void:
	var fill := bar.get_node_or_null("fill") as Node3D
	if is_instance_valid(fill):
		fill.scale.x = maxf(0.02, clampf(share, 0.0, 1.0))
		fill.position.x = -PROGRESS_BAR_WIDTH * (1.0 - fill.scale.x) * 0.5


func _refresh_site_meters() -> void:
	# Meters exist only for built sites; the farm shows the growth clock and each
	# mine shows its swing meter.
	for meter in ["farm", "quarry", "iron_mine", "gold_mine"]:
		var built := GameState.building_level(str(meter)) > 0 and GameState.is_district_open(str(meter))
		var bar: Node3D = _site_bars.get(meter)
		if not built:
			if is_instance_valid(bar):
				bar.queue_free()
			_site_bars.erase(meter)
			continue
		if not is_instance_valid(bar):
			bar = _make_progress_bar(str(meter))
			world.add_child(bar)
			_site_bars[meter] = bar
		bar.position = slot_pos(str(meter)) + Vector3(0, 2.35, 0)
		if camera != null:
			# Billboard: the meter always faces the camera so the fill is readable.
			bar.rotation.y = atan2(camera.position.x - bar.position.x, camera.position.z - bar.position.z)
		_update_progress_bar(str(meter))


func _refresh_crop_patch() -> void:
	# Soil/furrows keep their footprint. Only the two plant batches grow, and
	# grain heads appear late; an empty field must not look like flattened wheat.
	var built := GameState.building_level("farm") > 0 and GameState.is_district_open("farm")
	if not built:
		if is_instance_valid(_crop_patch):
			_crop_patch.queue_free()
		_crop_patch = null
		return
	if not is_instance_valid(_crop_patch):
		var patch_rng := RandomNumberGenerator.new()
		patch_rng.seed = 20240501
		_crop_patch = Node3D.new()
		_crop_patch.name = "FarmCropPatch"
		_crop_patch.add_child(MeshFactory.make_crop_patch(patch_rng))
		world.add_child(_crop_patch)
		_crop_overlay = StandardMaterial3D.new()
		_crop_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_crop_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_crop_overlay.albedo_color = Color(1.0, 0.93, 0.52, 0.0)
		_crop_overlay.cull_mode = BaseMaterial3D.CULL_DISABLED
		for child in _crop_patch.get_children():
			_apply_crop_overlay(child)
	# The field lies in front of the farm house so the two models never intersect.
	var farm_yaw := deg_to_rad(float(GameState.building_layout.get("farm", {}).get("yaw", 0.0)))
	_crop_patch.position = slot_pos("farm") + Vector3(0, 0.03, 1.55).rotated(Vector3.UP, farm_yaw)
	_crop_patch.rotation.y = farm_yaw
	# Fit the complete field between the barn and its fence, including ripe heads.
	_crop_patch.scale = Vector3(0.8, 1.0, 0.65)
	var phase := _farm_phase()
	var share := 0.0
	if phase == "growing":
		var total := maxf(0.1, float(farm_state.get("grow_seconds", FARM_GROW_SECONDS)))
		share = clampf(1.0 - _farm_remaining() / total, 0.0, 1.0)
	elif phase == "ready":
		share = 1.0
	for part in ["crop_stems", "crop_heads"]:
		var plants := _crop_patch.find_child(part, true, false) as Node3D
		if plants != null:
			plants.visible = phase != "empty" and (part == "crop_stems" or share >= 0.65)
			plants.scale.y = 0.18 + 0.82 * share
	if _crop_overlay != null:
		_crop_overlay.albedo_color.a = 0.42 if phase == "ready" else 0.0


func _apply_crop_overlay(node: Node) -> void:
	if node is GeometryInstance3D and str(node.name).begins_with("crop_") and _crop_overlay != null:
		(node as GeometryInstance3D).material_overlay = _crop_overlay
	for child in node.get_children():
		_apply_crop_overlay(child)


# ----------------------------------------------------------------------------
# Live resource nodes (outside the walls)
# ----------------------------------------------------------------------------

func _setup_resource_nodes() -> void:
	# Deterministic world, then the harvested-node ledger from the save. Regrowth
	# is resolved from wall-clock stamps, so time passes while the game is closed.
	_node_rng.seed = 20260116
	resource_nodes.generate()
	# Wall-clock aware: a grove that regrew while the game was closed loads
	# standing, and only the harvests still in progress come back as depleted.
	resource_nodes.from_save(GameState.kingdom_nodes_state, GameState.now())
	resource_nodes.update_regrowth(GameState.now())
	_node_root = Node3D.new()
	_node_root.name = "ResourceNodes"
	world.add_child(_node_root)
	_node_visuals.clear()
	for node in resource_nodes.nodes:
		var visual := _make_node_visual(node)
		_node_root.add_child(visual)
		var entry := {"root": visual, "full": visual.get_node_or_null("full"), "bare": null}
		_node_visuals[str(node["id"])] = entry
		if str(node.get("state", "")) == "depleted":
			_show_bare_visual(str(node["id"]))


func _make_node_visual(node: Dictionary) -> Node3D:
	var kind := str(node.get("kind", "tree"))
	var root := Node3D.new()
	root.name = str(node["id"])
	root.position = node.get("pos", Vector3.ZERO)
	var full := Node3D.new()
	full.name = "full"
	root.add_child(full)
	match kind:
		"tree":
			full.add_child(MeshFactory.make_tree("forest", _node_rng))
		"berry":
			_build_bush(full, true)
		"rock":
			full.add_child(MeshFactory.make_rock(_node_rng))
		_:
			var stone := MeshFactory.make_rock(_node_rng)
			stone.scale = Vector3(1.05, 1.12, 1.05)
			full.add_child(stone)
			_ore_crust(full, kind)
	return root


func _build_bush(parent: Node3D, berries: bool) -> void:
	var leaf := ArtMaterials.grass(Color(0.24, 0.42, 0.22), GameState.quality())
	var blobs := 2 if GameState.quality() == "low" else 3
	for i in range(blobs):
		var angle := TAU * float(i) / 3.0
		var blob := MeshFactory.add_sphere(parent, Vector3(cos(angle) * 0.42, 0.55, sin(angle) * 0.42), 0.62, Color(0.24, 0.42, 0.22))
		blob.material_override = leaf
	if not berries:
		return
	var berry := ArtMaterials.metal(Color(0.62, 0.12, 0.16), GameState.quality())
	var dots := 5 if GameState.quality() == "low" else 7
	for i in range(dots):
		var angle := TAU * float(i) / 7.0
		var tint := Color(0.72, 0.14, 0.18)
		var dot := MeshFactory.add_sphere(parent, Vector3(cos(angle) * 0.58, 0.78 + float(i % 3) * 0.12, sin(angle) * 0.58), 0.085, tint)
		dot.material_override = berry


func _ore_crust(parent: Node3D, kind: String) -> void:
	var tint := Color(0.58, 0.64, 0.70) if kind == "iron_rock" else Color(0.94, 0.78, 0.26)
	var ore := ArtMaterials.metal(tint, GameState.quality())
	var chunks := 2 if GameState.quality() == "low" else 4
	for i in range(chunks):
		var angle := TAU * float(i) / 4.0 + 0.4
		var chunk := MeshFactory.add_sphere(parent, Vector3(cos(angle) * 0.62, 0.5 + float(i % 2) * 0.3, sin(angle) * 0.62), 0.24, tint, 0.5)
		chunk.material_override = ore


func _make_bare_visual(kind: String) -> Node3D:
	var root := Node3D.new()
	match kind:
		"tree":
			# A stump plus the cut trunk: the tree is visibly gone, not despawned.
			var bark := ArtMaterials.wood(Color(0.42, 0.28, 0.16), GameState.quality())
			var stump := MeshFactory.add_cyl(root, Vector3(0, 0.16, 0), 0.34, 0.34, Color(0.42, 0.28, 0.16))
			stump.material_override = bark
			var log := MeshFactory.add_cyl(root, Vector3(0.55, 0.14, 0.2), 0.17, 0.9, Color(0.36, 0.24, 0.14), Vector3(0, 24, 90))
			log.material_override = bark
			MeshFactory.add_cyl(root, Vector3(-0.4, 0.12, -0.25), 0.14, 0.7, Color(0.36, 0.24, 0.14), Vector3(0, -35, 90)).material_override = bark
		"berry":
			_build_bush(root, false)
		_:
			# Broken rubble: the outcrop is worked out until it regrows.
			for i in range(2 if GameState.quality() == "low" else 3):
				var angle := TAU * float(i) / 3.0
				var bit := MeshFactory.make_rock(_node_rng)
				bit.position = Vector3(cos(angle) * 0.45, 0.0, sin(angle) * 0.45)
				bit.scale = Vector3(0.36, 0.30, 0.36)
				root.add_child(bit)
	root.name = "bare"
	return root


func _show_bare_visual(id: String) -> void:
	var entry: Dictionary = _node_visuals.get(id, {})
	if entry.is_empty():
		return
	var bare: Node3D = entry.get("bare")
	if not is_instance_valid(bare):
		var root: Node3D = entry.get("root")
		if not is_instance_valid(root):
			return
		bare = _make_bare_visual(str(resource_nodes.node_by_id(id).get("kind", "tree")))
		root.add_child(bare)
		entry["bare"] = bare
	bare.visible = true
	bare.scale = Vector3.ONE
	var full: Node3D = entry.get("full")
	if is_instance_valid(full):
		full.visible = false
		full.rotation = Vector3.ZERO
		full.position = Vector3.ZERO


func _swap_node_visual(id: String) -> void:
	var entry: Dictionary = _node_visuals.get(id, {})
	if entry.is_empty():
		return
	var full: Node3D = entry.get("full")
	var kind := str(resource_nodes.node_by_id(id).get("kind", "tree"))
	# A felled tree topples before the stump is revealed; the other kinds just
	# swap to their worked-out shape.
	if kind == "tree" and is_instance_valid(full) and is_inside_tree():
		var tween := create_tween()
		tween.tween_property(full, "rotation:z", 1.34, 0.34)
		tween.parallel().tween_property(full, "position:y", -0.28, 0.34)
		tween.tween_callback(_show_bare_visual.bind(id))
		return
	_show_bare_visual(id)


func _restore_node_visual(id: String) -> void:
	var entry: Dictionary = _node_visuals.get(id, {})
	if entry.is_empty():
		return
	var full: Node3D = entry.get("full")
	var bare: Node3D = entry.get("bare")
	if is_instance_valid(bare):
		bare.visible = false
	if not is_instance_valid(full):
		return
	# Sprout back: a short scale ramp reads as growth without a second model.
	full.visible = true
	full.rotation = Vector3.ZERO
	full.position = Vector3.ZERO
	full.scale = Vector3.ONE * 0.22
	if is_inside_tree():
		var tween := create_tween()
		tween.tween_property(full, "scale", Vector3.ONE, 1.1)
	else:
		full.scale = Vector3.ONE


func _node_verb(kind: String) -> String:
	return str(NODE_VERB.get(kind, "act_gather"))


func _node_action_state(id: String, blocked: bool) -> Dictionary:
	var info := {"text": "", "disabled": true}
	var node := resource_nodes.node_by_id(id)
	if node.is_empty():
		return info
	var kind := str(node.get("kind", "tree"))
	if str(node.get("state", "")) != "full":
		info["text"] = "%s %d %s" % [Loc.t("node_regrowing"), ceili(resource_nodes.seconds_left(id, GameState.now())), Loc.t("seconds")]
		return info
	info["text"] = Loc.t(_node_verb(kind))
	info["disabled"] = blocked or _node_job.is_running() or not resource_nodes.available(id, "king") or GameState.resource_room(str(resource_nodes.spec(id).get("res", "wood"))) <= 0
	return info


func _reachable_target_node() -> String:
	# Thumbstick proximity discovers verbs without requiring a prior world tap.
	var hero: Node3D = _hero_actor("malik").get("n")
	if not is_instance_valid(hero):
		return ""
	if _target_node != "" and _king_at_node(_target_node):
		return _target_node
	var best := ""
	var distance := NODE_ACTION_RANGE
	for node in resource_nodes.nodes:
		var id := str(node["id"])
		var gap := _flat_distance(hero.position, node["pos"])
		if gap < distance and resource_nodes.available(id, "king"):
			distance = gap
			best = id
	return best


func _approach_point(at: Vector3, from: Vector3) -> Vector3:
	# Stand beside the node, never inside it, on the side the king is coming from.
	var away := Vector2(from.x - at.x, from.z - at.z)
	if away.length() < 0.05:
		away = Vector2(0.0, 1.0)
	away = away.normalized()
	var point := Vector3(at.x + away.x * NODE_APPROACH, 0.0, at.z + away.y * NODE_APPROACH)
	return _with_ground(point)


func _command_hero_to_node(id: String) -> void:
	# A new order cancels the job in flight first, so the old swing can never
	# finish on the new order's clock.
	_cancel_node_action(NodeHarvestJob.REASON_RETARGET)
	var node := resource_nodes.node_by_id(id)
	if node.is_empty():
		return
	if str(node.get("state", "")) != "full":
		var left := ceili(resource_nodes.seconds_left(id, GameState.now()))
		_toast("%s %d %s" % [Loc.t("node_regrowing"), left, Loc.t("seconds")])
		return
	var actor := _hero_actor("malik")
	var hero: Node3D = actor.get("n")
	if not is_instance_valid(hero):
		return
	var at: Vector3 = node["pos"]
	# Register the trip before the route is built: the state machine knows which
	# node the walk is for, and a newer order bumps the version that payout
	# re-checks at the very end.
	if not resource_nodes.claim(id, "king"):
		_toast(Loc.t("workers_blocked") % 1)
		return
	_node_order_version += 1
	_node_job.order_to(id, _node_order_version)
	_target_node = id
	_command_hero(_approach_point(at, hero.position))
	var route: Array = actor.get("route", [])
	if route.is_empty():
		actor["commanded"] = false
		actor["still"] = true
		_toast(_unreachable_message(_worker_paths.unreachable_reason(hero.position, at)))
		_cancel_node_action(NodeHarvestJob.REASON_LEFT_SITE)
		return
	var last: Vector3 = route.back()
	if Vector2(last.x - at.x, last.z - at.z).length() > NODE_REACH:
		# The grid could only route to a spot across a wall, the river or a cliff:
		# say which one instead of walking the king somewhere useless.
		actor["commanded"] = false
		actor["still"] = true
		actor["route"] = []
		_toast(_unreachable_message(_worker_paths.unreachable_reason(hero.position, at)))
		_cancel_node_action(NodeHarvestJob.REASON_LEFT_SITE)
		return
	actor["target_node"] = id


func _cancel_node_action(reason := NodeHarvestJob.REASON_RETARGET) -> void:
	# Bumping the order version is what makes a late timer harmless: the job's
	# captured version no longer matches, so it can never pay out afterwards.
	_node_order_version += 1
	_node_job.cancel(reason)
	resource_nodes.release("king")
	_target_node = ""
	_near_node = ""
	for id in _node_bars.keys():
		_free_node_bar(str(id))
	var actor := _hero_actor("malik")
	if not actor.is_empty():
		actor["target_node"] = ""
		# The swing pose ends with the job; otherwise the king keeps chopping
		# at thin air after the order was cancelled.
		_stop_harvest_pose(actor)


func _node_cancel_toast(reason: String) -> void:
	match reason:
		NodeHarvestJob.REASON_TIRED:
			_toast(Loc.t("manual_gather_tired"))
		NodeHarvestJob.REASON_STORAGE:
			_toast(Loc.t("storage_full"))
		NodeHarvestJob.REASON_DEPLETED:
			_toast(Loc.t("node_regrowing"))
		NodeHarvestJob.REASON_MISSING, NodeHarvestJob.REASON_NEWER_ORDER, NodeHarvestJob.REASON_LEFT_SITE:
			_toast(Loc.t("node_unreachable"))


func _unreachable_message(reason: String) -> String:
	# The river is a real border and a cliff is a real wall: the toast names the
	# one that stopped the king instead of a generic failure.
	match reason:
		KingdomPathPlanner.STATE_WATER:
			return Loc.t("node_across_river")
		KingdomPathPlanner.STATE_STEEP:
			return Loc.t("node_too_steep")
		KingdomPathPlanner.STATE_OUTSIDE:
			return Loc.t("node_outside_kingdom")
	return Loc.t("node_unreachable")


func _harvest_animator(actor: Dictionary) -> HarvestAnimator:
	# One procedural rig per hero, created the first time he works and reused
	# afterwards. A hero built from the box fallback has no skeleton and simply
	# keeps the shared clip.
	var existing: HarvestAnimator = actor.get("harvest_anim", null)
	if is_instance_valid(existing):
		return existing
	var hero: Node3D = actor.get("n")
	if not is_instance_valid(hero):
		return null
	var animator := HarvestAnimator.new()
	animator.name = "HarvestAnimator"
	hero.add_child(animator)
	if not animator.setup(hero):
		animator.queue_free()
		actor["harvest_anim"] = null
		return null
	actor["harvest_anim"] = animator
	return animator


func _start_harvest_pose(actor: Dictionary) -> void:
	var animator := _harvest_animator(actor)
	if animator != null:
		animator.start(HarvestAnimator.kind_for_node(str(actor.get("harvest_kind", "tree"))))


func _start_site_pose(actor: Dictionary, site: String) -> void:
	_stop_king_motion()
	var hero: Node3D = actor.get("n")
	var at := slot_pos(site)
	if is_instance_valid(hero):
		hero.rotation.y = atan2(hero.position.x - at.x, hero.position.z - at.z)
	var animator := _harvest_animator(actor)
	if animator != null:
		animator.start(HarvestAnimator.KIND_PICK if site == "farm" else (HarvestAnimator.KIND_CHOP if site == "lumber" else HarvestAnimator.KIND_MINE))


func _stop_harvest_pose(actor: Dictionary) -> void:
	var animator: HarvestAnimator = actor.get("harvest_anim", null)
	if is_instance_valid(animator):
		animator.stop()
	if str(actor.get("phase", "")) == "harvest" or str(actor.get("phase", "")) == "gather":
		actor["phase"] = "idle"
		actor["phase_time"] = 0.0
		actor["harvest_kind"] = ""


func _king_at_node(id: String) -> bool:
	# Single definition of "the king is still at the node": the verb, the swing
	# and the payout all use it, so they can never disagree.
	var node := resource_nodes.node_by_id(id)
	if node.is_empty():
		return false
	var hero: Node3D = _hero_actor("malik").get("n")
	if not is_instance_valid(hero):
		return false
	var at: Vector3 = node["pos"]
	return Vector2(at.x - hero.position.x, at.z - hero.position.z).length() <= NODE_ACTION_RANGE


func _begin_node_harvest() -> void:
	# Exactly one job, started from the READY state of the node the king was
	# actually sent to. Repeated presses cannot stack timers or extra energy.
	if _near_node == "" or _node_job.is_running() or _gather_cooldown > 0.0:
		return
	var id := _near_node
	var node := resource_nodes.node_by_id(id)
	if node.is_empty() or str(node.get("state", "")) != "full":
		_toast(Loc.t("node_regrowing"))
		return
	if not _king_at_node(id):
		_toast(Loc.t("node_unreachable"))
		return
	if hero_energy < GATHER_COST:
		_toast(Loc.t("manual_gather_tired"))
		return
	var info := resource_nodes.spec(id)
	if info.is_empty():
		return
	var resource := str(info.get("res", "wood"))
	if GameState.resource_room(resource) <= 0:
		_toast(Loc.t("storage_full"))
		return
	var work := maxf(0.2, float(info.get("work", 1.6)))
	if not resource_nodes.claim(id, "king"):
		return
	_target_node = id
	_stop_king_motion()
	var at: Vector3 = node["pos"]
	# The swing is a job, not a click: the node stays full until the work time
	# elapses, so an interrupted order can never mint resources.
	if not _node_job.make_ready(id, _node_order_version):
		return
	if not _node_job.begin(id, str(node["kind"]), resource, GameState.now(), work, _node_order_version):
		return
	_gather_cooldown = GATHER_COOLDOWN
	var actor := _hero_actor("malik")
	if not actor.is_empty():
		# The job owns a procedural pose: chop, pick or mine, repeating for as
		# long as the work takes, and cleared the moment the job ends.
		actor["phase"] = "harvest"
		actor["phase_time"] = work
		actor["harvest_kind"] = str(node["kind"])
		_start_harvest_pose(actor)
		var hero: Node3D = actor.get("n")
		if is_instance_valid(hero) and is_instance_valid(world):
			hero.rotation.y = atan2(hero.position.x - at.x, hero.position.z - at.z)
			var from := hero.position + Vector3(0, 0.45, 0)
			CombatVfx.melee_hit(world, from, at + Vector3(0, 0.7, 0), _resource_color(resource))
	if str(node["kind"]) in ["tree", "berry"]:
		AudioManager.play_chop()
	else:
		AudioManager.play_mine()
	_make_node_bar(id)


func _finish_node_harvest() -> void:
	if not _node_job.is_running():
		return
	var id := _node_job.node_id
	var now := GameState.now()
	var resource := _node_job.resource
	var node := resource_nodes.node_by_id(id)
	var actor := _hero_actor("malik")
	var route: Array = actor.get("route", []) if not actor.is_empty() else []
	# Every condition the press relied on is re-checked here, at payout time.
	var ctx := {
		"order_version": _node_order_version,
		"node_exists": not node.is_empty(),
		"node_full": str(node.get("state", "")) == "full",
		"adjacent": _king_at_node(id),
		"newer_order": (not actor.is_empty()) and (bool(actor.get("commanded", false)) or not route.is_empty()),
		"energy_ok": hero_energy >= GATHER_COST,
		"storage_ok": GameState.resource_room(resource) > 0,
	}
	# The job validates every condition and leaves HARVESTING before any
	# resource is touched, so the same tick can never pay twice.
	var settlement := _node_job.settle(now, ctx)
	if not bool(settlement.get("ok", false)):
		var reason := str(settlement.get("reason", NodeHarvestJob.REASON_STALE))
		_cancel_node_action(reason)
		_node_cancel_toast(reason)
		return
	var paid := resource_nodes.complete_harvest(id, now, "king")
	_free_node_bar(id)
	if paid.is_empty():
		# Nothing was produced, so nothing is spent: energy is only charged for a
		# harvest that actually pays out.
		return
	hero_energy = maxf(0.0, hero_energy - GATHER_COST)
	_gather_cooldown = GATHER_COOLDOWN
	resource = str(paid.get("res", resource))
	var amount := int(round(float(paid.get("amount", 10)) * (1.0 + NODE_LEVEL_BONUS * float(GameState.building_level("castle")))))
	var before := int(GameState.resources.get(resource, 0))
	# Resource signals may save immediately: publish depletion before payout.
	_save_nodes()
	GameState.add_resources({resource: amount}, "manual_gather")
	var gained := int(GameState.resources.get(resource, 0)) - before
	if gained > 0 and QuestManager != null:
		QuestManager.notify_manual_gather(gained)
	_swap_node_visual(id)
	var at: Vector3 = node["pos"]
	if is_instance_valid(world):
		var color := _resource_color(resource)
		CombatVfx.skill_burst(world, at + Vector3(0, 0.6, 0), color, "heal")
		if gained > 0:
			MeshFactory.pickup_float(world, at + Vector3(0, 1.2, 0), "+%d" % gained, color)
	AudioManager.play_gather()
	if gained > 0:
		_toast(Loc.t("node_harvest_done") % [gained, Loc.t(resource)])
	else:
		_toast(Loc.t("storage_full"))
	_save_nodes()
	SaveSystem.save_game()


func _make_node_bar(id: String) -> void:
	_free_node_bar(id)
	var node := resource_nodes.node_by_id(id)
	if node.is_empty() or not is_instance_valid(world):
		return
	var bar := _make_progress_bar("node")
	bar.name = "NodeMeter_%s" % id
	world.add_child(bar)
	_node_bars[id] = bar
	_place_node_bar(id)


func _place_node_bar(id: String) -> void:
	var bar: Node3D = _node_bars.get(id)
	var node := resource_nodes.node_by_id(id)
	if not is_instance_valid(bar) or node.is_empty():
		return
	var at: Vector3 = node["pos"]
	bar.position = at + Vector3(0, 2.1, 0)
	if camera != null:
		bar.rotation.y = atan2(camera.position.x - bar.position.x, camera.position.z - bar.position.z)
	if not _node_job.is_running() or str(_node_job.node_id) != id:
		_apply_bar_share(bar, 0.0)
		return
	_apply_bar_share(bar, _node_job.progress(GameState.now()))


func _free_node_bar(id: String) -> void:
	var bar: Node3D = _node_bars.get(id)
	if is_instance_valid(bar):
		bar.queue_free()
	_node_bars.erase(id)


func _tick_node_world(delta: float) -> void:
	if _node_root == null or not is_instance_valid(_node_root):
		return
	if _node_job.is_running():
		var id := _node_job.node_id
		if not _king_at_node(id):
			# The king is no longer at the swing: the job dies unpaid instead of
			# minting resources for a harvest he already walked away from.
			_cancel_node_action(NodeHarvestJob.REASON_LEFT_SITE)
		else:
			_place_node_bar(id)
			if _node_job.is_due(GameState.now()):
				_finish_node_harvest()
	_regrow_tick = maxf(0.0, _regrow_tick - delta)
	if _regrow_tick <= 0.0:
		# Throttled: regrowth is not frame-critical and this keeps the cost flat.
		_regrow_tick = NODE_REGROW_TICK
		if resource_nodes.update_regrowth(GameState.now()):
			for id in resource_nodes.last_regrown:
				var obstacles: Array = []
				for key in SLOTS:
					obstacles.append({"position": slot_pos(str(key)), "radius": KingdomLand.radius(str(key), GameState.building_level(str(key)))})
				var occupants: Array = []
				for actor in wanderers:
					var actor_node: Node3D = actor.get("n")
					if is_instance_valid(actor_node):
						occupants.append(actor_node.position)
				if resource_nodes.relocate_regrown(str(id), obstacles, occupants, _worker_paths):
					var node_root: Node3D = _node_visuals.get(str(id), {}).get("root")
					if is_instance_valid(node_root):
						node_root.position = resource_nodes.node_by_id(str(id))["pos"]
					_refresh_worker_navigation()
				_restore_node_visual(str(id))
			_save_nodes()
	_node_lod_tick = maxf(0.0, _node_lod_tick - delta)
	if _node_lod_tick <= 0.0:
		_node_lod_tick = NODE_LOD_TICK
		_update_node_lod()
	_node_save_tick = maxf(0.0, _node_save_tick - delta)
	if _node_save_dirty and _node_save_tick <= 0.0:
		_node_save_dirty = false
		_node_save_tick = NODE_SAVE_INTERVAL
		var saver := get_node_or_null("/root/SaveSystem")
		if saver != null:
			saver.save_game()


func _update_node_lod() -> void:
	# Distant nodes only need their presence: hide the model, keep the data.
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	var focus := cam.global_position
	for node in resource_nodes.nodes:
		var id := str(node["id"])
		if id == _target_node:
			continue
		var entry: Dictionary = _node_visuals.get(id, {})
		var root: Node3D = entry.get("root")
		if not is_instance_valid(root):
			continue
		var at: Vector3 = node["pos"]
		var near := Vector2(at.x - focus.x, at.z - focus.z).length() <= NODE_LOD_FAR
		if root.visible != near and _node_bars.get(id) == null:
			root.visible = near


func _save_nodes() -> void:
	GameState.kingdom_nodes_state = resource_nodes.to_save(GameState.now())
	_node_save_dirty = true
	# Flush on the next frame instead of waiting out the interval: a harvest the
	# player just watched must survive a kill or a crash.
	_node_save_tick = 0.0


func _tick_hero_action(actor: Dictionary, delta: float) -> void:
	var phase := str(actor.get("phase", ""))
	if phase != "gather" and phase != "harvest":
		return
	actor["phase_time"] = maxf(0.0, float(actor.get("phase_time", 0.0)) - delta)
	if float(actor["phase_time"]) <= 0.0:
		# Both the one-shot site gather and the repeating node swing end here; the
		# procedural rig must hand its bones back to the idle clip either way.
		_stop_harvest_pose(actor)


func _park_auto_worker(actor: Dictionary) -> void:
	# Automatic workers switched off: the crew walks home once and waits for a
	# manual order. Hourly production in GameState is untouched either way.
	var cargo: Node3D = actor.get("cargo")
	resource_nodes.release("worker:" + str(actor.get("site", "")))
	actor.erase("field_node")
	actor.erase("crop_stamp")
	if int(actor.get("carried", 0)) > 0:
		GameState.deliver_worker_stock(str(WORKER_RESOURCE.get(str(actor.get("site", "")), "food")))
		actor["carried"] = 0
		SaveSystem.save_game()
	if is_instance_valid(cargo):
		cargo.visible = false
	if str(actor.get("phase", "work")) == "parked":
		return
	var worker: Node3D = actor.get("n")
	actor["phase"] = "parked"
	actor["t"] = actor.get("home", worker.position if is_instance_valid(worker) else Vector3.ZERO)
	actor["route"] = []


func _screen_to_ground(screen: Vector2) -> Vector3:
	# Flat kingdom floor: every building sits on y = 0, so the drop plane matches
	# the slot grid exactly and a dragged model lands where it is drawn.
	if camera == null:
		return Vector3.ZERO
	var origin := camera.project_ray_origin(screen)
	var direction := camera.project_ray_normal(screen)
	if absf(direction.y) < 0.0001:
		return Vector3(origin.x, 0.0, origin.z)
	var distance := -origin.y / direction.y
	if distance <= 0.0:
		return Vector3(origin.x, 0.0, origin.z)
	var hit := origin + direction * distance
	return Vector3(hit.x, 0.0, hit.z)


func _draggable_at_screen(screen: Vector2) -> String:
	if is_instance_valid(_joystick) and _joystick.owns_screen_point(screen):
		return ""
	if modal == null or modal.visible:
		return ""
	var view := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	# Keep clear of the resource bar, the navigation bar and the control column.
	if screen.y > view.size.y - 96.0 or screen.y < 64.0 or screen.x > view.size.x - 80.0:
		return ""
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered != null and hovered.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return ""
	var ground := _screen_to_ground(screen)
	var best := ""
	var best_distance := DRAG_HIT_RADIUS
	for key in SLOTS.keys():
		var id := str(key)
		if id == "castle" or not GameState.is_district_open(id):
			continue
		if GameState.building_level(id) <= 0 or not _building_visible(id) or GameState.building_busy(id):
			continue
		var at := slot_pos(id)
		var distance := Vector2(at.x - ground.x, at.z - ground.z).length()
		if distance < best_distance:
			best_distance = distance
			best = id
	return best


func _drag_material() -> StandardMaterial3D:
	if _drag_overlay != null:
		return _drag_overlay
	_drag_overlay = StandardMaterial3D.new()
	_drag_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_drag_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_drag_overlay.cull_mode = BaseMaterial3D.CULL_DISABLED
	_drag_overlay.albedo_color = Color(0.98, 0.82, 0.30, 0.32)
	return _drag_overlay


func _apply_drag_overlay(node: Node) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_overlay = _drag_material()
	for child in node.get_children():
		_apply_drag_overlay(child)


func _make_drag_ghost(id: String) -> Node3D:
	if is_instance_valid(_drag_ghost):
		_drag_ghost.queue_free()
	_drag_ghost = null
	var ghost := Node3D.new()
	ghost.name = "BuildingDragGhost"
	var pad := MeshFactory.make_plot()
	pad.scale = Vector3(1.05, 0.55, 1.05)
	ghost.add_child(pad)
	var label := MeshFactory.make_nameplate(Loc.building_name(id))
	label.position = Vector3(0, 1.1, 0)
	ghost.add_child(label)
	_apply_drag_overlay(ghost)
	ghost.position = slot_pos(id)
	world.add_child(ghost)
	return ghost


func _begin_drag() -> void:
	_press_active = false
	if _press_id == "" or not SLOTS.has(_press_id) or _press_id == "castle":
		return
	_dragging = true
	_drag_id = _press_id
	_drag_pos = slot_pos(_drag_id)
	_drag_taps_backup = camera.consume_taps if camera != null else true
	# The camera must not turn the release into a world tap or pan the view.
	if camera != null:
		camera.consume_taps = false
	_drag_ghost = _make_drag_ghost(_drag_id)
	AudioManager.play_click()


func _cancel_press_if_moved(screen: Vector2) -> void:
	if not _press_active:
		return
	if screen.distance_to(_press_pos) > DRAG_CANCEL_PX:
		_press_active = false
		_press_id = ""


func _snap_grid(point: Vector3) -> Vector3:
	# Whole-metre grid so a dropped building lines up with its neighbours.
	return Vector3(snappedf(point.x, DRAG_SNAP), 0.0, snappedf(point.z, DRAG_SNAP))


func _update_drag(screen: Vector2) -> void:
	if not _dragging or not is_instance_valid(_drag_ghost):
		return
	_drag_pos = _snap_grid(_screen_to_ground(screen))
	_drag_ghost.position = _drag_pos
	var allowed := _layout_allowed(_drag_id, _drag_pos)
	var tint := Color(0.98, 0.82, 0.30, 0.32) if allowed else Color(0.92, 0.26, 0.20, 0.32)
	if _drag_overlay != null and _drag_overlay.albedo_color != tint:
		_drag_overlay.albedo_color = tint


func _building_rect(id: String, at: Vector3, yaw := INF) -> Rect2:
	# Cache measured, scaled model bounds; quarter turns use the same geometry
	# for placement and navigation, including roof overhangs and the farm fence.
	var key := "%s:%d:%s" % [id, GameState.building_level(id), starter_visuals_active]
	if not _footprint_cache.has(key):
		var half := KingdomLand.radius(id, GameState.building_level(id))
		var bounds := Rect2(-half, -half, half * 2, half * 2)
		var building: Node3D = visuals.get(id)
		if is_instance_valid(building):
			var model: Node3D = building.get_node_or_null("vis")
			if is_instance_valid(model):
				var lo := Vector2(INF, INF)
				var hi := Vector2(-INF, -INF)
				for mesh_node in model.find_children("*", "MeshInstance3D", true, false):
					var mi := mesh_node as MeshInstance3D
					if mi.mesh == null:
						continue
					var box := ModelLibrary._mesh_local_bounds(mi.mesh)
					var xf := mi.transform
					var ancestor := mi.get_parent()
					while ancestor != building and ancestor is Node3D:
						xf = ancestor.transform * xf
						ancestor = ancestor.get_parent()
					for corner in 8:
						var p: Vector3 = xf * (box.position + box.size * Vector3(corner & 1, (corner >> 1) & 1, (corner >> 2) & 1))
						lo = lo.min(Vector2(p.x, p.z))
						hi = hi.max(Vector2(p.x, p.z))
				if lo.is_finite() and hi.is_finite():
					bounds = Rect2(lo, hi - lo)
			if id == "farm":
				bounds = bounds.merge(Rect2(-2.55, -2.55, 5.1, 5.1))
			_footprint_cache[key] = bounds
		else:
			return Rect2(bounds.position + Vector2(at.x, at.z), bounds.size)
	var local: Rect2 = _footprint_cache[key]
	if is_inf(yaw):
		yaw = float(GameState.building_layout.get(id, {}).get("yaw", 0.0))
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for corner in [local.position, local.end, Vector2(local.position.x, local.end.y), Vector2(local.end.x, local.position.y)]:
		var rotated: Vector2 = corner.rotated(-deg_to_rad(yaw))
		lo = lo.min(rotated)
		hi = hi.max(rotated)
	return Rect2(lo + Vector2(at.x, at.z), hi - lo)


func _layout_allowed(id: String, target: Vector3, proposed_yaw := INF) -> bool:
	# Bounded by the navigation region, clear of every other plot (a wider ring
	# around the keep, which is 15.2 m across at level 10) and never on a locked
	# district pad.
	var nav_region: Rect2i = KingdomPathPlannerScript.REGION
	var region := Rect2(Vector2(nav_region.position), Vector2(nav_region.size))
	if not region.grow(-2.0).has_point(Vector2(target.x, target.z)):
		return false
	if id == "castle" or not SLOTS.has(id) or not GameState.is_district_open(id):
		return false
	var extent := KingdomLand.radius(id, GameState.building_level(id))
	var footprint := _building_rect(id, target, proposed_yaw)
	for record in GameState.bridges.values():
		var a := BridgeRules.endpoint(record, -1)
		var b := BridgeRules.endpoint(record, 1)
		for step in range(ceili(float(record.length)) + 1):
			var p := a.lerp(b, minf(1.0, float(step) / float(record.length)))
			if footprint.grow(BridgeRules.WIDTH * 0.5 + 0.5).has_point(Vector2(p.x, p.z)):
				return false
	var center := Vector2(target.x, target.z)
	for corner in [footprint.position, footprint.end, Vector2(footprint.position.x, footprint.end.y), Vector2(footprint.end.x, footprint.position.y)]:
		var offset: Vector2 = corner - center
		extent = maxf(extent, maxf(absf(offset.x), absf(offset.y)))
	if not KingdomLand.owns(target, GameState.districts_unlocked, extent) or not KingdomLand.suitable(target, extent):
		return false
	# Keep the north/south public road usable and reserve standing wild nodes.
	if absf(target.x) < extent + 2.0:
		return false
	for node in resource_nodes.nodes:
		if _flat_distance(target, node["pos"]) < extent + ResourceNodes.TRUNK_RADIUS + 0.8:
			return false
	for key in SLOTS.keys():
		var other := str(key)
		if other == id:
			continue
		var need := 3.0
		if _building_visible(other) and GameState.building_level(other) > 0:
			need = DRAG_SPACING
		if other == "castle":
			var keep_level := maxi(1, GameState.building_level("castle"))
			var keep_scale := ModelLibrary.building_scale("castle", keep_level)
			need = DRAG_SPACING + 3.0 * keep_scale
		var at := slot_pos(other)
		if GameState.building_level(other) > 0 and footprint.grow(0.3).intersects(_building_rect(other, at)):
			return false
		if _building_visible(other) and GameState.building_level(other) > 0:
			need = maxf(need, extent + KingdomLand.radius(other, GameState.building_level(other)) + 0.35)
		if Vector2(at.x - target.x, at.z - target.z).length() < need:
			return false
		# Each built site's road runs from the keep to its plot. Preserve the
		# visible access corridor when placing a different building across it.
		if other != "castle" and GameState.building_level(other) > 0:
			var closest := Geometry2D.get_closest_point_to_segment(Vector2(target.x, target.z), Vector2.ZERO, Vector2(at.x, at.z))
			if closest.distance_to(Vector2(target.x, target.z)) < extent + 0.65:
				return false
	# Doorstep must remain connected to the keep, including after adding the
	# proposed footprint. Reject a placement that seals another entrance.
	var obstacles: Array = []
	for key in SLOTS:
		if key == id or GameState.building_level(str(key)) <= 0:
			continue
		obstacles.append({"position": slot_pos(str(key)), "rect": _building_rect(str(key), slot_pos(str(key)))})
	obstacles.append({"position": target, "rect": footprint})
	var probe := KingdomPathPlannerScript.new()
	var reserved: Array = []
	for obstacle in obstacles:
		reserved.append(obstacle.rect)
	var proposed_civic := KingdomGrowth.plan(GameState.building_level("castle"), reserved, resource_nodes.nodes)
	obstacles.append_array(KingdomGrowth.obstacles(proposed_civic))
	probe.configure(obstacles, resource_nodes.nodes, GameState.bridges.values())
	var yaw := deg_to_rad(float(GameState.building_layout.get(id, {}).get("yaw", 0.0)) if is_inf(proposed_yaw) else proposed_yaw)
	var doorstep := target + Vector3(0, 0, extent + 1.0).rotated(Vector3.UP, yaw)
	if probe.route(Vector3(0, 0, 8), doorstep, 1.0).is_empty():
		return false
	for key in SLOTS:
		if key == id or key == "castle" or GameState.building_level(str(key)) <= 0:
			continue
		var entry_yaw := deg_to_rad(float(GameState.building_layout.get(key, {}).get("yaw", 0.0)))
		var entry := slot_pos(str(key)) + Vector3(0, 0, KingdomLand.radius(str(key), GameState.building_level(str(key))) + 1.0).rotated(Vector3.UP, entry_yaw)
		if probe.route(Vector3(0, 0, 8), entry, 1.0).is_empty():
			return false
	return true


func _drop_building() -> void:
	var id := _drag_id
	if id == "" or not SLOTS.has(id):
		return
	if slot_pos(id).distance_to(_drag_pos) < 0.2:
		# A long press that never moved is not an arrangement; stay silent.
		return
	if not _layout_allowed(id, _drag_pos):
		_toast(Loc.t("arrange_blocked"))
		AudioManager.play_click()
		return
	GameState.set_building_layout(id, _drag_pos)
	_rebuild_after_layout(id)
	AudioManager.play_click()
	if is_instance_valid(world):
		var at := slot_pos(id) + Vector3(0, 0.45, 0)
		CombatVfx.skill_burst(world, at, Color(0.95, 0.80, 0.35), "heal")
	if QuestManager != null:
		QuestManager.notify_build_move()
	_toast(Loc.t("arrange_done"))


func _rebuild_after_layout(_moved_id: String) -> void:
	# Every derived position (roads, fences, resource piles, obstacle grid,
	# worker homes, builder sites, hero spots) hangs off slot_pos(), so forcing
	# each cache to miss is the whole update.
	_city_frame_sig = ""
	_plot_sig = ""
	_worker_path_sig = ""
	_building_sigs.clear()
	_army_sig = ""
	_rebuild_buildings()
	_spawn_wanderers()
	_refresh_worker_navigation()
	for actor in wanderers:
		var node: Node3D = actor.get("n")
		if not is_instance_valid(node):
			continue
		if _actor_kind(actor) == ActorKind.RESOURCE_WORKER:
			var site := str(actor.get("site", ""))
			if site == "" or not SLOTS.has(site):
				continue
			var home := _worker_paths.nearest_open(slot_pos(site) + Vector3(2.0, 0, 1.1))
			actor["home"] = home
			actor.erase("crop_stamp")
			if str(actor.get("field_node", "")) == "":
				if int(actor.get("carried", 0)) > 0:
					actor["phase"] = "to_store"
					_send_worker(actor, _storage_destination(actor))
				else:
					actor["phase"] = "to_site"
					_send_worker(actor, home)
		elif _actor_kind(actor) == ActorKind.BUILDER:
			# Clearing the cached job makes the builder re-derive its build point.
			actor["job"] = ""
			actor["phase"] = "idle"


func _finish_drag() -> void:
	if is_instance_valid(_drag_ghost):
		_drag_ghost.queue_free()
	_drag_ghost = null
	_dragging = false
	_drag_id = ""
	_press_id = ""
	_press_active = false
	_press_timer = 0.0
	if camera != null:
		camera.consume_taps = _drag_taps_backup


func _input(event: InputEvent) -> void:
	# Long-press a built, unlocked building to drag it on the ground grid. Presses
	# are only observed here; the drag itself consumes input once it starts so
	# the camera neither pans nor emits a world tap on release.
	var screen := Vector2.ZERO
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		screen = touch.position
		if is_instance_valid(_joystick) and (touch.index == _joystick.pointer or (touch.pressed and _joystick.owns_screen_point(screen))):
			return
		if not touch.pressed or touch.canceled:
			if touch.index == _press_pointer:
				if touch.canceled and _dragging:
					_finish_drag()
				else:
					_release_drag()
				_press_pointer = -1
			return
		if _press_pointer >= 0:
			return
		_press_pointer = touch.index
		_begin_press(screen)
		return
	if event is InputEventScreenDrag:
		if event.index != _press_pointer:
			return
		if _dragging:
			_update_drag((event as InputEventScreenDrag).position)
			get_viewport().set_input_as_handled()
		else:
			_cancel_press_if_moved((event as InputEventScreenDrag).position)
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		# The emulated mouse copy of a touch must not start a second drag.
		if mouse.device == InputEvent.DEVICE_ID_EMULATION or mouse.button_index != MOUSE_BUTTON_LEFT:
			return
		if not mouse.pressed:
			_release_drag()
			return
		_begin_press(mouse.position, true)
		return
	if event is InputEventMouseMotion:
		if _dragging:
			_update_drag((event as InputEventMouseMotion).position)
			get_viewport().set_input_as_handled()
		elif _press_active:
			_cancel_press_if_moved((event as InputEventMouseMotion).position)


func _begin_press(screen: Vector2, from_mouse := false) -> void:
	if _dragging:
		return
	_press_pos = screen
	_press_timer = 0.0
	_press_id = _draggable_at_screen(screen)
	_press_active = _press_id != ""
	_drag_from_mouse = from_mouse


func _release_drag() -> void:
	_press_active = false
	_press_timer = 0.0
	if not _dragging:
		return
	_drop_building()
	_finish_drag()
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	# Single wind ticker for the whole settlement (see scripts/mesh/WindSway.gd).
	WindSway.advance(delta)
	hero_energy = minf(ENERGY_MAX, hero_energy + ENERGY_REGEN * delta)
	_gather_cooldown = maxf(0.0, _gather_cooldown - delta)
	_update_action_row(false, delta)
	_meter_tick = maxf(0.0, _meter_tick - delta)
	if _meter_tick <= 0.0:
		_meter_tick = 0.12
		_update_king_foliage()
		_refresh_site_meters()
		_refresh_crop_patch()
	_tick_node_world(delta)
	_intelligence_tick -= delta
	if _intelligence_tick <= 0.0:
		_intelligence_tick = 0.75
		_refresh_kingdom_cues()
	if _press_active and not _dragging:
		_press_timer += delta
		if _press_timer >= DRAG_HOLD:
			_begin_drag()
	# Safety net for a missed mouse release (window unfocused mid-drag): never
	# leave the building lifted or the camera taps disabled.
	if _dragging and _drag_from_mouse and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_drop_building()
		_finish_drag()
	var worker_caps: Dictionary = {}
	if not bool(GameState.settings.get("auto_workers", true)) and (not GameState.worker_stock.is_empty() or not GameState.worker_cargo.is_empty()):
		GameState.settle_worker_stock()
		GameState.resources_changed.emit()
		SaveSystem.save_game()
	for w in wanderers:
		var n: Node3D = w["n"]
		if not is_instance_valid(n):
			continue
		var kind_id := _actor_kind(w)
		if kind_id == ActorKind.RESOURCE_WORKER:
			if bool(GameState.settings.get("auto_workers", true)):
				if worker_caps.is_empty():
					worker_caps = GameState.storage_caps()
				_tick_resource_worker(w, delta, worker_caps)
			else:
				_park_auto_worker(w)
		elif kind_id == ActorKind.HERO:
			if not (_stick_held and str(w.get("hero_id", "")) == "malik"):
				_tick_commanded_hero(w, delta)
			_tick_hero_action(w, delta)
		elif kind_id == ActorKind.BUILDER:
			_tick_builder(w, delta, _construction_sites)
		elif kind_id == ActorKind.RESIDENT:
			_tick_resident(w, delta)
		elif kind_id == ActorKind.SOLDIER and w.has("route_destination"):
			_advance_worker_route(w, delta)
		elif w.has("patrol"):
			_tick_patrol(w, delta)
		var dest: Vector3 = w["t"]
		var direct := _stick_held and str(w.get("hero_id", "")) == "malik"
		var moving := _steer_king(w, delta) if direct else _move_wanderer(w, delta)
		w["bob"] = float(w.get("bob", 0.0)) + delta * 9.0
		var animation: AnimationPlayer = w.get("anim")
		if kind_id in [ActorKind.RESOURCE_WORKER, ActorKind.BUILDER]:
			var phase := str(w.get("phase", ""))
			var work_kind := ""
			if not moving and phase in ["field_work", "crop_work", "work", "building"]:
				var node := resource_nodes.node_by_id(str(w.get("field_node", "")))
				work_kind = HarvestAnimator.KIND_BUILD if phase == "building" else (HarvestAnimator.kind_for_node(str(node.get("kind", "berry"))) if not node.is_empty() else (HarvestAnimator.KIND_PICK if str(w.get("site", "")) == "farm" else HarvestAnimator.KIND_MINE))
			var work_animator: HarvestAnimator = w.get("harvest_anim")
			if work_kind != "":
				work_animator = _harvest_animator(w)
				if work_animator != null and (not work_animator.active or work_animator.kind != work_kind):
					work_animator.start(work_kind)
			elif is_instance_valid(work_animator) and work_animator.active:
				work_animator.stop()
		if is_instance_valid(animation):
			var clip := str(w.get("walk_clip", "")) if moving else str(w.get("idle_clip", ""))
			if moving and float(w.get("speed", 0)) > 2.55:
				clip = str(w.get("run_clip", clip))
			if not moving and str(w.get("phase", "")) in ["work", "building", "gather", "field_work"] and kind_id in [ActorKind.RESOURCE_WORKER, ActorKind.BUILDER, ActorKind.HERO] and str(w.get("work_clip", "")) != "":
				clip = str(w["work_clip"])
			if clip == "":
				clip = str(w.get("idle_clip", ""))
			if clip != "" and (animation.current_animation != clip or not animation.is_playing()):
				animation.play(clip, 0.14)
		else:
			var leg_l: Node = w.get("leg_l")
			var leg_r: Node = w.get("leg_r")
			if is_instance_valid(leg_l) and leg_l is Node3D:
				(leg_l as Node3D).rotation_degrees.x = sin(float(w["bob"])) * (28.0 if moving else 6.0)
			if is_instance_valid(leg_r) and leg_r is Node3D:
				(leg_r as Node3D).rotation_degrees.x = -sin(float(w["bob"])) * (28.0 if moving else 6.0)
		if kind_id in [ActorKind.RESOURCE_WORKER, ActorKind.BUILDER, ActorKind.RESIDENT] or w.has("patrol"):
			continue
		if bool(w.get("still", false)):
			continue
		# A commanded hero owns his target until he reaches it.
		if bool(w.get("commanded", false)):
			continue
		if n.position.distance_to(dest) < 0.2:
			if bool(w.get("worker", false)):
				var site := str(w.get("site", "farm"))
				if SLOTS.has(site) and (GameState.building_busy(site) or GameState.building_level(site) > 0):
					w["t"] = slot_pos(site) + Vector3(rng.randf_range(-1.5, 1.5), 0, rng.randf_range(-1.1, 1.1))
				else:
					var home: Vector3 = w.get("home", n.position)
					w["t"] = home + Vector3(rng.randf_range(-1.1, 1.1), 0, rng.randf_range(-0.8, 0.8))
			else:
				w["t"] = Vector3(rng.randf_range(-9, 9), 0, rng.randf_range(-7, 7))


func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.layer = 20
	add_child(hud)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.apply(root)
	hud.add_child(root)
	resource_bar = ResourceBar.new()
	root.add_child(resource_bar)
	nav = NavBar.new()
	nav.tab_selected.connect(_on_tab)
	root.add_child(nav)
	_joystick = KingdomJoystick.new()
	_joystick.name = "KingdomMovementJoystick"
	_joystick.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_joystick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_joystick.offset_left = 24
	_joystick.offset_right = 208
	_joystick.offset_top = -300
	_joystick.offset_bottom = -116
	_joystick.steering_changed.connect(_on_steering)
	root.add_child(_joystick)
	# One contextual action button: it only appears while the king stands next
	# to a working production site, above the navigation bar, and never blocks
	# the world when hidden.
	_action_row = UIKit.vbox(4)
	_action_row.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_action_row.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_action_row.offset_left = -244
	_action_row.offset_right = -24
	_action_row.offset_top = -212
	_action_row.offset_bottom = -116
	_action_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_action_row)
	_energy_lbl = UIKit.label("", 13, UIKit.CREAM)
	_action_row.add_child(_energy_lbl)
	_gather_btn = UIKit.gold_button(Loc.t("act_gather"), 150)
	_gather_btn.custom_minimum_size = Vector2(150, 56)
	_gather_btn.pressed.connect(_on_action)
	_action_row.add_child(_gather_btn)
	_gather_btn.add_theme_color_override("font_disabled_color", UIKit.CREAM)
	_gather_btn.add_theme_stylebox_override("disabled", UIKit.theme().get_stylebox("normal", "Button"))
	_action_row.visible = false
	_cancel_action = UIKit.gold_button(Loc.t("cancel"), 104)
	_cancel_action.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_cancel_action.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_cancel_action.offset_left = -364
	_cancel_action.offset_right = -252
	_cancel_action.offset_top = -172
	_cancel_action.offset_bottom = -116
	_cancel_action.pressed.connect(_cancel_king_order)
	root.add_child(_cancel_action)
	_cancel_action.visible = false
	# Keep the four stacked kingdom controls at a true 56px touch target.
	var gear := UIKit.gold_button("⚙", 56)
	gear.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	gear.offset_left = -72
	gear.offset_top = 68
	gear.offset_right = -12
	gear.offset_bottom = 124
	gear.pressed.connect(_open_settings)
	root.add_child(gear)
	var rot := UIKit.gold_button("⟳", 56)
	rot.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	rot.offset_left = -72
	rot.offset_top = 124
	rot.offset_right = -12
	rot.offset_bottom = 180
	rot.pressed.connect(func() -> void:
		AudioManager.play_click()
		if camera:
			camera.rotate_by(25)
	)
	root.add_child(rot)
	var quests_b := UIKit.gold_button("!", 56)
	quests_b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	quests_b.offset_left = -72
	quests_b.offset_top = 184
	quests_b.offset_right = -12
	quests_b.offset_bottom = 240
	quests_b.pressed.connect(_open_quests)
	root.add_child(quests_b)
	var home := UIKit.gold_button("⌂", 56)
	home.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	home.offset_left = -72
	home.offset_top = 244
	home.offset_right = -12
	home.offset_bottom = 300
	home.pressed.connect(func() -> void:
		AudioManager.play_click()
		if camera:
			camera.recenter()
	)
	root.add_child(home)
	_next_task = UIKit.gold_button(Loc.t("next_task"), 156)
	_next_task.name = "KingdomNextTask"
	_next_task.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_next_task.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_next_task.offset_left = -244
	_next_task.offset_right = -24
	_next_task.offset_top = -284
	_next_task.offset_bottom = -228
	_next_task.pressed.connect(_on_next_task)
	root.add_child(_next_task)
	_kingdom_cue = UIKit.label("", 14, UIKit.CREAM)
	_kingdom_cue.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_kingdom_cue.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_kingdom_cue.offset_left = -380
	_kingdom_cue.offset_right = -24
	_kingdom_cue.offset_top = -320
	_kingdom_cue.offset_bottom = -288
	_kingdom_cue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_kingdom_cue)
	modal = Control.new()
	modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal.visible = false
	root.add_child(modal)
	TutorialDirector.attach_kingdom(self, hud)


func _on_tab(id: String) -> void:
	if TutorialDirector and TutorialDirector.is_active() and not TutorialDirector.allow_tab(id):
		_toast(Loc.t(str(TutorialDirector.current().get("text_key", "locked_feature"))))
		return
	if id != "kingdom" and UnlockManager and not UnlockManager.is_open(id):
		_toast(UnlockManager.reason(id))
		return
	if TutorialDirector:
		TutorialDirector.notify_tab(id)
	match id:
		"kingdom":
			pass
		"world":
			App.go_world()
		"campaign":
			App.go_campaign()
		"army":
			_open_army()
		"heroes":
			_open_heroes()
		"research":
			_open_research()


func _on_tap(point: Vector3) -> void:
	if _stick_held:
		return
	if modal.visible:
		return
	if is_instance_valid(bridge_system) and bridge_system.placing:
		bridge_system.select(point)
		return
	if not _selected_soldier.is_empty():
		_selected_soldier["still"] = false
		_send_worker(_selected_soldier, point)
		_selected_soldier = {}
		return
	for actor in wanderers:
		var soldier: Node3D = actor.get("n")
		if _actor_kind(actor) == ActorKind.SOLDIER and is_instance_valid(soldier) and _flat_distance(point, soldier.position) < 1.0:
			_selected_soldier = actor
			_toast("اختر وجهة الجندي")
			return
	# A tap on a standing node is an order for the king, not a ground move. Only
	# full nodes intercept the tap, so picking a hero who stands beside a stump
	# still opens his card.
	var tapped_node := resource_nodes.nearest_node(point, NODE_TAP_RANGE, true)
	if tapped_node != "" and (not TutorialDirector.is_active() or TutorialDirector.allow_free_move()):
		_command_hero_to_node(tapped_node)
		return
	var picked_actor: Dictionary = {}
	var actor_dist := 1.35
	for actor in wanderers:
		if not actor.has("kind"):
			continue
		var actor_node: Node3D = actor.get("n")
		if not is_instance_valid(actor_node):
			continue
		var d_actor := Vector2(actor_node.position.x, actor_node.position.z).distance_to(Vector2(point.x, point.z))
		if d_actor < actor_dist:
			actor_dist = d_actor
			picked_actor = actor
	if not picked_actor.is_empty():
		AudioManager.play_click()
		if _actor_kind(picked_actor) == ActorKind.HERO:
			_open_hero_details(str(picked_actor.get("hero_id", "malik")))
		else:
			_open_unit_details(str(picked_actor.get("unit_id", "")), int(picked_actor.get("count", 0)))
		return
	var best_id := ""
	var best := 2.6
	for id in SLOTS.keys():
		var p: Vector3 = slot_pos(str(id))
		var d := Vector2(p.x, p.z).distance_to(Vector2(point.x, point.z))
		if d < best:
			best = d
			best_id = id
	if best_id != "":
		if TutorialDirector.is_active() and not TutorialDirector.allow_building(best_id):
			_toast(Loc.t("tut_tap_castle") if TutorialDirector.current().get("target", "") == "castle" else Loc.t("tut_build_farm"))
			return
		AudioManager.play_click()
		if not GameState.is_district_open(best_id):
			_open_expand()
			return
		_open_building(best_id)
		TutorialDirector.notify_opened(best_id)
		return
	# Nothing was picked: the tap was open ground, so it becomes a king order.
	if best_id == "" and picked_actor.is_empty():
		if not TutorialDirector.is_active() or TutorialDirector.allow_free_move():
			var reason := ""
			var hero: Node3D = _hero_actor("malik").get("n")
			if is_instance_valid(hero):
				reason = _worker_paths.unreachable_reason(hero.position, point)
			_cancel_node_action()
			_command_hero(point)
			if reason != "":
				# Water and cliffs are not "no path found": the player gets told.
				_toast(_unreachable_message(reason))
		return


func _clear_modal(restore_bar := true) -> void:
	for c in modal.get_children():
		c.queue_free()
	modal.visible = false
	modal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if restore_bar and resource_bar:
		resource_bar.visible = true


func _open_shell(title: String) -> VBoxContainer:
	_clear_modal(false)
	modal.visible = true
	modal.mouse_filter = Control.MOUSE_FILTER_STOP
	if resource_bar:
		resource_bar.visible = false
	var dim := UIKit.dimmer()
	dim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed:
			_clear_modal()
	)
	modal.add_child(dim)
	var panel := UIKit.panel()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var sheet_h := minf(300.0, maxf(200.0, viewport_size.y * 0.46))
	panel.offset_left = 12
	panel.offset_right = -12
	panel.offset_top = -sheet_h - 96.0
	panel.offset_bottom = -96.0
	modal.add_child(panel)
	var layout := UIKit.vbox(8)
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(layout)
	var head := UIKit.hbox(8)
	head.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var title_l := UIKit.title(title)
	title_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title_l)
	var close := UIKit.gold_button(Loc.t("close"), 110)
	close.custom_minimum_size = Vector2(110, 56)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(_clear_modal)
	head.add_child(close)
	layout.add_child(head)
	# All modal content remains reachable by touch/scroll, even on short screens.
	var body_scroll := ScrollContainer.new()
	body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_scroll.custom_minimum_size = Vector2(0, maxf(100.0, sheet_h - 80.0))
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	layout.add_child(body_scroll)
	var v := UIKit.vbox(8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_scroll.add_child(v)
	return v


func _open_expand() -> void:
	var v := _open_shell(Loc.t("expand_land"))
	v.add_child(UIKit.label("%s — %s" % [Loc.t("district_%d" % GameState.districts_unlocked), Loc.t("land_locked")], 15))
	if GameState.building_level("castle") < GameState.districts_unlocked:
		v.add_child(UIKit.label(Loc.t("expand_need_castle"), 15, UIKit.GOLD))
	var cost := GameState.expand_cost()
	if not cost.is_empty():
		v.add_child(UIKit.label("%s: %s" % [Loc.t("cost"), _cost_text(cost)], 14))
	var go := UIKit.gold_button(Loc.t("expand_land"))
	go.pressed.connect(_on_expand)
	v.add_child(go)


func _on_expand() -> void:
	AudioManager.play_click()
	if GameState.expand_district():
		_build_city_frame()
		_rebuild_buildings()
		if resource_bar:
			resource_bar.refresh()
		_toast(Loc.t("expand_done"))
		var land: Rect2 = KingdomLand.SHELVES[clampi(GameState.districts_unlocked - 1, 0, 3)]
		var new_land := _with_ground(Vector3(land.position.x + 3.0, 0, 0))
		_show_command_marker(new_land)
		camera.set_focus_clamped(new_land)
		_clear_modal()
	elif GameState.building_level("castle") < GameState.districts_unlocked:
		_toast(Loc.t("expand_need_castle"))
	else:
		_toast(Loc.t("not_enough"))


func _open_building(id: String) -> void:
	var def: Dictionary = Catalog.buildings.get(id, {})
	var lv := GameState.building_level(id)
	var v := _open_shell("%s  %s %d" % [Loc.building_name(id), Loc.t("level"), lv])
	v.add_child(UIKit.label(str(def.get("desc_ar", "")), 16, UIKit.CREAM, true))
	_add_building_status(v, id, lv)
	if lv > 0 and id != "castle" and not GameState.building_busy(id):
		var turn := UIKit.gold_button(Loc.t("rotate_building"))
		turn.pressed.connect(_rotate_building.bind(id))
		v.add_child(turn)
	if id == "alliance" and lv > 0:
		_add_ai_diplomacy(v)
	var hint_key := "hint_%s" % id
	var hint := Loc.t(hint_key)
	if hint == hint_key:
		hint = Loc.t("hint_generic")
	v.add_child(UIKit.label(hint, 15, UIKit.GOLD, true))
	if id == "castle" and GameState.districts_unlocked < 4:
		var land := UIKit.gold_button(Loc.t("expand_land"))
		land.pressed.connect(_open_expand)
		v.add_child(land)
	var missing := GameState.requirement_missing(id)
	if missing != "":
		v.add_child(UIKit.label("%s: %s" % [Loc.t("need_building"), Loc.building_name(missing)], 15, UIKit.GOLD))
	if GameState.building_busy(id):
		var left := int(float(GameState.buildings[id]["busy_until"]) - GameState.now())
		v.add_child(UIKit.label("%s: %ds" % [Loc.t("in_progress"), maxi(0, left)], 16, UIKit.GOLD))
	var max_level := int(def.get("max_level", 10))
	if lv >= max_level:
		v.add_child(UIKit.label("بلغ المبنى المستوى الأقصى.", 15, UIKit.GOLD))
	else:
		var cost := GameState.upgrade_cost(id)
		var seconds := EconomyMath.build_seconds(lv + 1, 0.05 * float(GameState.research_level("build_spd")))
		v.add_child(UIKit.label("%s: %s — المدة: %d ث" % [Loc.t("cost"), _cost_text(cost), seconds], 16))
		if id != "castle" and lv > 0 and lv >= GameState.castle_cap():
			v.add_child(UIKit.label("يتطلب قلعة بالمستوى %d." % (lv + 1), 14, UIKit.GOLD))
		if not EconomyMath.can_afford(GameState.resources, cost):
			v.add_child(UIKit.label(Loc.t("not_enough"), 14, UIKit.GOLD))
		var up := UIKit.gold_button(Loc.t("build") if lv <= 0 else Loc.t("upgrade"), 220)
		up.custom_minimum_size = Vector2(220, 64)
		up.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		up.disabled = not GameState.can_upgrade(id)
		up.pressed.connect(_on_upgrade_building.bind(id))
		v.add_child(up)
	match id:
		"barracks", "training_grounds":
			var tr := UIKit.gold_button(Loc.t("train"))
			tr.pressed.connect(_open_army)
			v.add_child(tr)
		"academy":
			var rs := UIKit.gold_button(Loc.t("research"))
			rs.pressed.connect(_open_research)
			v.add_child(rs)
		"hero_hall":
			var hh := UIKit.gold_button(Loc.t("heroes"))
			hh.pressed.connect(_open_heroes)
			v.add_child(hh)
		"hospital":
			_fill_hospital(v)
		"workshop":
			_fill_workshop(v)
		"farm", "lumber", "quarry", "iron_mine", "gold_mine":
			var prod := GameState.building_production_per_hour(id)
			v.add_child(UIKit.label("%s: %s" % [Loc.t("prod_hour"), _production_text(prod)], 14))


func _open_unit_details(unit_id: String, count: int) -> void:
	var def: Dictionary = Catalog.units.get(unit_id, {})
	if def.is_empty():
		return
	var v := _open_shell("%s — تفاصيل الجنود" % Loc.unit_name(unit_id))
	v.add_child(UIKit.label("العدد الموجود: %d" % count, 16, UIKit.GOLD))
	v.add_child(UIKit.label("الفئة: %s" % Loc.t(str(def.get("role", ""))), 14))
	v.add_child(UIKit.label("الصحة: %d   الهجوم: %d   الدفاع: %d" % [int(def.get("hp", 0)), int(def.get("atk", 0)), int(def.get("def", 0))], 14))
	v.add_child(UIKit.label("السرعة: %.1f   المدى: %.1f" % [float(def.get("speed", 0.0)), float(def.get("range", 0.0))], 14))
	v.add_child(UIKit.label("تكلفة تدريب 5: %s" % _cost_text(GameState.train_cost(unit_id, 5)), 14))
	v.add_child(UIKit.label("زمن تدريب الوحدة: %.1f ثانية" % float(def.get("train_time", 0.0)), 14))
	var trainable := float(def.get("train_time", 0.0)) > 0.0 and str(def.get("role", "")) != "monster"
	var train := UIKit.gold_button("تدريب 5", 150)
	train.disabled = not trainable or GameState.building_level("barracks") <= 0 or (str(def.get("role", "")) == "siege" and GameState.building_level("workshop") <= 0)
	train.pressed.connect(_on_train.bind(unit_id))
	v.add_child(train)


func _open_hero_details(hero_id: String) -> void:
	var def: Dictionary = Catalog.heroes.get(hero_id, {})
	var state: Dictionary = GameState.heroes_state.get(hero_id, {})
	if def.is_empty() or not bool(state.get("unlocked", false)):
		return
	var hero := Hero.new()
	hero.from_state(hero_id, state)
	var stats: Dictionary = hero.battle_stats()
	var v := _open_shell("%s — معلومات البطل" % Loc.hero_name(hero_id))
	v.add_child(UIKit.label(str(def.get("lore_ar", "")), 14, UIKit.CREAM, true))
	v.add_child(UIKit.label("المستوى: %d   الخبرة: %d" % [int(state.get("level", 1)), int(state.get("xp", 0))], 15, UIKit.GOLD))
	v.add_child(UIKit.label("الصحة: %d   الهجوم: %d   الدفاع: %d" % [int(stats.get("hp", 0)), int(stats.get("atk", 0)), int(stats.get("def", 0))], 14))
	var skill_def: Dictionary = def.get("skill", {})
	v.add_child(UIKit.label("المهارة: %s — المستوى %d / 5" % [str(skill_def.get("name_ar", "مهارة البطل")), GameState.hero_skill_level(hero_id)], 14))
	var gear := UIKit.gold_button(Loc.t("gear"), 150)
	gear.pressed.connect(_open_hero_gear.bind(hero_id))
	v.add_child(gear)
	var skill := UIKit.gold_button("ترقية المهارة", 160)
	skill.disabled = GameState.hero_skill_level(hero_id) >= 5
	skill.pressed.connect(_on_upgrade_skill.bind(hero_id))
	v.add_child(skill)


func _add_ai_diplomacy(v: VBoxContainer) -> void:
	v.add_child(UIKit.label("إمارات يديرها الحاسوب — لا يوجد لاعبون آخرون أو اتصال شبكي.", 14, UIKit.GOLD, true))
	var partner_id := str(GameState.ai_diplomacy.get("partner", ""))
	if not GameState.AI_PARTNERS.has(partner_id):
		v.add_child(UIKit.label("اختر حليفاً واحداً. تكلفة الاتفاق 50 ذهباً.", 14, UIKit.CREAM, true))
		for id in GameState.AI_PARTNERS:
			var partner: Dictionary = GameState.AI_PARTNERS[id]
			var button := UIKit.gold_button("اتفاق مع %s — الثقة %d/6" % [str(partner["name_ar"]), GameState.ai_partner_trust(str(id))])
			button.pressed.connect(_on_ai_pact.bind(str(id)))
			v.add_child(button)
		return
	var partner: Dictionary = GameState.AI_PARTNERS[partner_id]
	v.add_child(UIKit.label("الحليف: %s" % str(partner["name_ar"]), 15, UIKit.GOLD))
	v.add_child(UIKit.label("الثقة %d/6: ترتفع بالتجارة والدفاع وعقود الحليف، وتنخفض عند الهزيمة أو إنهاء الاتفاق." % GameState.ai_partner_trust(partner_id), 14, UIKit.GOLD, true))
	var target: Dictionary = GameState.world_node(str(partner.get("target", "")))
	v.add_child(UIKit.label("عقد الحليف: اهزم %s عند توفر غنيمتها لتحصل على %d ذهب إضافي ونقطة ثقة. يعود الذهب مع المسيرة." % [str(target.get("name_ar", "")), int(partner.get("contract_gold", 0))], 14, UIKit.CREAM, true))
	v.add_child(UIKit.label("يرسل الحليف %d جنود مؤقتين للدفاع؛ لا ينضمون إلى جيشك. تزيد المساندة مع الثقة." % GameState.ai_support_size(partner_id), 14, UIKit.CREAM, true))
	v.add_child(UIKit.label("تبادل 100 %s مقابل %d %s كل 6 ساعات. يزيد العائد مع الثقة، ويلزم توفر مساحة كاملة." % [Loc.t(str(partner["give"])), GameState.ai_trade_yield(partner_id), Loc.t(str(partner["receive"]))], 14, UIKit.CREAM, true))
	var remaining := maxi(0, ceili(float(GameState.ai_diplomacy.get("next_trade", 0.0)) - GameState.now()))
	if remaining > 0:
		v.add_child(UIKit.label("التبادل التالي بعد %d ث" % remaining, 14))
	var trade := UIKit.gold_button("تبادل الموارد")
	trade.disabled = remaining > 0
	trade.pressed.connect(_on_ai_trade)
	v.add_child(trade)
	var end := UIKit.gold_button("إنهاء الاتفاق")
	end.pressed.connect(_on_ai_end_pact)
	v.add_child(end)


func _on_ai_pact(id: String) -> void:
	_toast("تم الاتفاق" if GameState.establish_ai_pact(id) else "تعذر الاتفاق: تحقق من الذهب أو الاتفاق الحالي")
	_open_building("alliance")


func _on_ai_trade() -> void:
	_toast("اكتمل التبادل" if GameState.trade_with_ai_pact() else "تعذر التبادل: تحقق من الموارد والمساحة والوقت")
	_open_building("alliance")


func _on_ai_end_pact() -> void:
	GameState.end_ai_pact()
	_open_building("alliance")


func _add_building_status(v: VBoxContainer, id: String, level: int) -> void:
	v.add_child(UIKit.label("معلومات المبنى", 15, UIKit.GOLD))
	match id:
		"castle":
			v.add_child(UIKit.label("مستوى القلعة: %d / 10" % level, 14))
			v.add_child(UIKit.label("الحد الأعلى لمستوى المباني: %d" % GameState.castle_cap(), 14))
			v.add_child(UIKit.label("المناطق المفتوحة: %d / 4" % GameState.districts_unlocked, 14))
			v.add_child(UIKit.label("إجمالي الجنود: %d" % GameState.total_army(), 14))
		"walls", "watchtower":
			v.add_child(UIKit.label("مستوى التحصين: %d" % level, 14))
		"farm", "lumber", "quarry", "iron_mine", "gold_mine":
			v.add_child(UIKit.label("الإنتاج في الساعة: %s" % _production_text(GameState.building_production_per_hour(id)), 14))
			v.add_child(UIKit.label("الموارد المتاحة: %s" % _cost_text(GameState.resources), 13))
		"barracks":
			v.add_child(UIKit.label("إجمالي الجيش: %d" % GameState.total_army(), 14))
			var active_training := not GameState.training.is_empty() and float(GameState.training.get("finish_at", 0)) > GameState.now()
			v.add_child(UIKit.label("حالة التدريب: %s" % ("جارٍ التدريب" if active_training else "لا يوجد تدريب"), 14))
		"hospital":
			v.add_child(UIKit.label("الجنود الجرحى: %d" % GameState.wounded_total(), 14))
		"academy":
			v.add_child(UIKit.label("الأبحاث المسجلة: %d" % GameState.research_lv.size(), 14))
		"hero_hall":
			v.add_child(UIKit.label("الأبطال المفتوحون: %d" % GameState.unlocked_hero_ids().size(), 14))
			v.add_child(UIKit.label("مكافأة الخبرة المكتسبة: +%d%%" % (level * 5), 14))
		"workshop":
			v.add_child(UIKit.label("المعدات في المخزون: %d" % GameState.inventory.size(), 14))


func _fill_hospital(v: VBoxContainer) -> void:
	var n := GameState.wounded_total()
	if n <= 0:
		v.add_child(UIKit.label(Loc.t("no_wounded"), 15))
		return
	for uid in GameState.wounded.keys():
		v.add_child(UIKit.label("%s  ×%d" % [Loc.unit_name(str(uid)), int(GameState.wounded[uid])], 14))
	v.add_child(UIKit.label("%s: %s" % [Loc.t("cost"), _cost_text(GameState.heal_cost_now())], 14))
	var hb := UIKit.gold_button(Loc.t("heal_now"))
	hb.pressed.connect(_on_heal_now)
	v.add_child(hb)


func _fill_workshop(v: VBoxContainer) -> void:
	v.add_child(UIKit.label(Loc.t("inventory"), 16, UIKit.GOLD))
	if GameState.inventory.is_empty():
		v.add_child(UIKit.label(Loc.t("none"), 14))
	for it in GameState.inventory:
		var def: Dictionary = Catalog.equipment.get(str(it.get("def_id", it.get("id", ""))), {})
		var nm := str(def.get("name_ar", it.get("def_id", "")))
		var own := str(it.get("equipped_hero", ""))
		var extra := Loc.hero_name(own) if own != "" else Loc.t("available")
		v.add_child(UIKit.label("%s  (%s) — %s" % [nm, Loc.rarity_name(str(def.get("rarity", "common"))), extra], 14))
	v.add_child(UIKit.label(Loc.t("craft"), 16, UIKit.GOLD))
	for eid in Catalog.equipment.keys():
		var ed: Dictionary = Catalog.equipment[eid]
		var row := UIKit.hbox(8)
		var lab := UIKit.label("%s  (%s)\n%s" % [str(ed.get("name_ar", eid)), Loc.rarity_name(str(ed.get("rarity", "common"))), _cost_text(ed.get("craft", {}))], 13)
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lab)
		var b := UIKit.gold_button(Loc.t("craft"), 90)
		b.pressed.connect(_on_craft.bind(str(eid)))
		row.add_child(b)
		v.add_child(row)


func _open_army() -> void:
	var v := _open_shell(Loc.t("army"))
	if not GameState.training.is_empty() and float(GameState.training.get("finish_at", 0)) > GameState.now():
		var left := int(float(GameState.training["finish_at"]) - GameState.now())
		v.add_child(UIKit.label("%s %s x%d — %ds" % [Loc.t("in_progress"), Loc.unit_name(str(GameState.training.get("unit", ""))), int(GameState.training.get("count", 0)), left], 15))
	v.add_child(UIKit.label(Loc.t("hint_barracks"), 14, UIKit.GOLD))
	var list := UIKit.vbox(6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(list)
	for id in ["swordsman", "spearman", "shieldguard", "archer", "crossbow", "rider", "knight", "catapult", "ballista", "ram", "trebuchet", "mage"]:
		var def: Dictionary = Catalog.units[id]
		var row := UIKit.hbox(8)
		var role_ar := Loc.t(str(def["role"]))
		var per_unit_cost := _cost_text(GameState.train_cost(id, 1))
		var train_time := EconomyMath.train_seconds(float(def.get("train_time", 0.0)), 1, 0.05 * float(GameState.research_level("train_spd")))
		var needs := GameState.training_missing_requirements(id)
		var requirement_text: Array[String] = []
		for building_id in needs:
			requirement_text.append("%s %d" % [Loc.building_name(str(building_id)), int(needs[building_id])])
		var locked_text := "\nيتطلب: " + "، ".join(requirement_text) if not requirement_text.is_empty() else ""
		var info := UIKit.label("%s  ×%d — الدرجة %d\n%s %s  %s %s  %s\nتكلفة الواحد: %s — %d ث%s" % [Loc.unit_name(id), GameState.army_count(id), int(def.get("tier", 1)), Loc.t("hp"), str(def["hp"]), Loc.t("atk"), str(def["atk"]), role_ar, per_unit_cost, train_time, locked_text], 14)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var details := UIKit.gold_button("التفاصيل", 88)
		details.pressed.connect(_open_unit_details.bind(id, GameState.army_count(id)))
		row.add_child(details)
		var b1 := UIKit.gold_button("+1", 70)
		b1.disabled = not needs.is_empty()
		b1.pressed.connect(_on_train.bind(id, 1))
		row.add_child(b1)
		var b5 := UIKit.gold_button("+5", 70)
		b5.disabled = not needs.is_empty()
		b5.pressed.connect(_on_train.bind(id))
		row.add_child(b5)
		list.add_child(row)


func _open_heroes() -> void:
	var v := _open_shell(Loc.t("heroes"))
	v.add_child(UIKit.label(Loc.t("max_heroes"), 13, UIKit.GOLD))
	for hid_v in Catalog.heroes.keys():
		var hid := str(hid_v)
		var hs: Dictionary = GameState.heroes_state.get(hid, {})
		var unlocked := bool(hs.get("unlocked", false))
		var h: Dictionary = Catalog.heroes[hid]
		var row := UIKit.hbox(8)
		var txt := "%s\n%s" % [Loc.hero_name(hid), str(h.get("lore_ar", ""))]
		if unlocked:
			txt = "%s  %s %d  %s %d\n%s" % [Loc.hero_name(hid), Loc.t("level"), int(hs.get("level", 1)), Loc.t("xp"), int(hs.get("xp", 0)), str(h.get("lore_ar", ""))]
		else:
			txt += "\n%s" % Loc.t("locked")
		var lab := UIKit.label(txt, 14)
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lab)
		if unlocked:
			var details := UIKit.gold_button("التفاصيل", 88)
			details.pressed.connect(_open_hero_details.bind(hid))
			row.add_child(details)
		if unlocked and GameState.is_active_hero(hid):
			var is_sel: bool = GameState.selected_heroes.has(hid)
			var b := UIKit.gold_button(Loc.t("selected") if is_sel else Loc.t("choose"), 90)
			b.pressed.connect(_on_toggle_hero.bind(hid))
			row.add_child(b)
			var g := UIKit.gold_button(Loc.t("gear"), 80)
			g.pressed.connect(_open_hero_gear.bind(hid))
			row.add_child(g)
			var sk := UIKit.gold_button("%s %d" % [Loc.t("skill_lv"), GameState.hero_skill_level(hid)], 110)
			sk.pressed.connect(_on_upgrade_skill.bind(hid))
			row.add_child(sk)
		v.add_child(row)


func _open_research() -> void:
	if GameState.building_level("academy") <= 0:
		var v0 := _open_shell(Loc.t("research"))
		v0.add_child(UIKit.label(Loc.t("locked"), 16))
		return
	var v := _open_shell(Loc.t("research"))
	if not GameState.researching.is_empty():
		var left := int(float(GameState.researching.get("finish_at", 0)) - GameState.now())
		v.add_child(UIKit.label("%s %s — %ds" % [Loc.t("in_progress"), GameState.researching.get("id", ""), maxi(0, left)], 15, UIKit.GOLD))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(540, 430)
	v.add_child(scroll)
	var list := UIKit.vbox(6)
	scroll.add_child(list)
	for id in Catalog.research.keys():
		var def: Dictionary = Catalog.research[id]
		var lv := GameState.research_level(id)
		var row := UIKit.hbox(8)
		var max_level := int(def.get("max_level", 10))
		var description := "%s  %s %d/%d" % [str(def.get("name_ar", id)), Loc.t("level"), lv, max_level]
		var cost := EconomyMath.empty_res()
		if lv < max_level:
			cost = EconomyMath.scale_cost(def.get("base_cost", {}), lv + 1, 1.5)
			var seconds := EconomyMath.research_seconds(lv + 1, 0.04 * float(GameState.research_level("build_spd")))
			description += "\n%s: %s — المدة: %d ث" % [Loc.t("cost"), _cost_text(cost), seconds]
		var lab := UIKit.label(description, 14, UIKit.CREAM, true)
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lab)
		var b := UIKit.gold_button("+", 56)
		b.disabled = lv >= max_level or (not GameState.researching.is_empty() and float(GameState.researching.get("finish_at", 0)) > GameState.now()) or not EconomyMath.can_afford(GameState.resources, cost)
		b.pressed.connect(_on_research.bind(str(id)))
		row.add_child(b)
		list.add_child(row)


func _open_settings() -> void:
	AudioManager.play_click()
	var v := _open_shell(Loc.t("settings"))
	var qn := Loc.t("quality_%s" % GameState.quality()) if GameState.quality() in ["low", "med", "high"] else GameState.quality()
	if GameState.quality() == "med":
		qn = Loc.t("quality_med")
	var q := UIKit.gold_button("%s: %s" % [Loc.t("quality"), qn])
	q.pressed.connect(_cycle_quality)
	v.add_child(q)
	var sfx_on: bool = bool(GameState.settings.get("sfx", true))
	var sfx := UIKit.gold_button("%s: %s" % [Loc.t("sfx"), Loc.t("on") if sfx_on else Loc.t("off")])
	sfx.pressed.connect(_toggle_sfx)
	v.add_child(sfx)
	var auto_on: bool = bool(GameState.settings.get("auto_workers", true))
	var auto_b := UIKit.gold_button("%s: %s" % [Loc.t("auto_workers"), Loc.t("on") if auto_on else Loc.t("off")])
	auto_b.pressed.connect(_toggle_auto_workers)
	v.add_child(auto_b)
	var fps_on: bool = bool(GameState.settings.get("show_fps", true))
	var fps := UIKit.gold_button("%s: %s" % [Loc.t("show_fps"), Loc.t("on") if fps_on else Loc.t("off")])
	fps.pressed.connect(_toggle_fps)
	v.add_child(fps)
	var rec := UIKit.gold_button(Loc.t("recenter"))
	rec.pressed.connect(func() -> void:
		AudioManager.play_click()
		if camera:
			camera.recenter()
		modal.visible = false
	)
	v.add_child(rec)


func _on_upgrade_building(id: String) -> void:
	AudioManager.play_click()
	var cost := GameState.upgrade_cost(id)
	if GameState.start_upgrade(id):
		_rebuild_buildings()
		resource_bar.refresh()
		UnlockManager.refresh()
		_open_building(id)
	else:
		_toast(Loc.t("not_enough") if not EconomyMath.can_afford(GameState.resources, cost) else Loc.t("busy"))


func _on_train(unit_id: String, count: int = 5) -> void:
	AudioManager.play_click()
	var missing := GameState.training_missing_requirements(unit_id)
	if not missing.is_empty():
		var names: Array[String] = []
		for building_id in missing:
			names.append("%s %d" % [Loc.building_name(str(building_id)), int(missing[building_id])])
		_toast("يتطلب: " + "، ".join(names))
		return
	if GameState.start_training(unit_id, count):
		if TutorialDirector:
			TutorialDirector.notify_trained(unit_id)
		_open_army()
	else:
		_toast(Loc.t("not_enough") if not EconomyMath.can_afford(GameState.resources, GameState.train_cost(unit_id, count)) else Loc.t("busy"))


func _on_toggle_hero(hid: String) -> void:
	AudioManager.play_click()
	if not GameState.is_active_hero(hid) or not bool(GameState.heroes_state.get(hid, {}).get("unlocked", false)):
		return
	if GameState.selected_heroes.has(hid):
		GameState.selected_heroes.erase(hid)
	else:
		if GameState.active_selected_heroes().size() >= 3:
			_toast(Loc.t("max_heroes"))
			return
		GameState.selected_heroes.append(hid)
	if GameState.selected_heroes.is_empty():
		GameState.selected_heroes = ["malik"]
	SaveSystem.save_game()
	_open_heroes()


func _on_research(rid: String) -> void:
	AudioManager.play_click()
	if GameState.start_research(rid):
		if TutorialDirector:
			TutorialDirector.notify_research()
		_open_research()
	else:
		_toast(Loc.t("not_enough"))


func _on_craft(def_id: String) -> void:
	AudioManager.play_click()
	if GameState.craft_item(def_id):
		_toast(Loc.t("craft_ok"))
		_open_building("workshop")
	else:
		_toast(Loc.t("not_enough") if GameState.building_level("workshop") > 0 else Loc.t("locked"))


func _on_heal_now() -> void:
	AudioManager.play_click()
	if GameState.heal_all_now():
		_open_building("hospital")
	else:
		_toast(Loc.t("not_enough") if GameState.wounded_total() > 0 else Loc.t("no_wounded"))


func _cycle_quality() -> void:
	var cur := GameState.quality()
	var nxt := "med"
	if cur == "low":
		nxt = "med"
	elif cur == "med":
		nxt = "high"
	else:
		nxt = "low"
	GameState.settings["quality"] = nxt
	SaveSystem.request_save()
	App.go_kingdom()


func _toggle_sfx() -> void:
	GameState.settings["sfx"] = not bool(GameState.settings.get("sfx", true))
	SaveSystem.save_game()
	_open_settings()


func _toggle_auto_workers() -> void:
	AudioManager.play_click()
	GameState.settings["auto_workers"] = not bool(GameState.settings.get("auto_workers", true))
	SaveSystem.save_game()
	_open_settings()


func _toggle_fps() -> void:
	GameState.settings["show_fps"] = not bool(GameState.settings.get("show_fps", true))
	SaveSystem.save_game()
	_open_settings()


func _open_hero_gear(hid: String) -> void:
	AudioManager.play_click()
	var hero := Hero.new()
	hero.from_state(hid, GameState.heroes_state.get(hid, {}))
	var stats: Dictionary = hero.battle_stats()
	var v := _open_shell("%s — %s" % [Loc.hero_name(hid), Loc.t("gear")])
	v.add_child(UIKit.label("%s %s   %s %s   %s %s" % [Loc.t("hp"), str(int(stats.get("hp", 0))), Loc.t("atk"), str(int(stats.get("atk", 0))), Loc.t("def"), str(int(stats.get("def", 0)))], 15, UIKit.GOLD))
	var slots := ["weapon", "armor", "helm", "boots", "acc"]
	for slot in slots:
		var gear: Dictionary = GameState.heroes_state.get(hid, {}).get("gear", {})
		var uid := str(gear.get(slot, ""))
		var it := GameState.find_item(uid)
		var def: Dictionary = Catalog.equipment.get(str(it.get("def_id", "")), {})
		var nm := Loc.t("empty_slot")
		if not def.is_empty():
			nm = str(def.get("name_ar", ""))
		var row := UIKit.hbox(8)
		row.add_child(UIKit.label("%s: %s" % [Loc.t("slot_%s" % slot), nm], 14))
		if uid != "":
			var uq := UIKit.gold_button(Loc.t("unequip"), 90)
			uq.pressed.connect(_on_unequip.bind(hid, slot))
			row.add_child(uq)
		v.add_child(row)
	v.add_child(UIKit.label(Loc.t("inventory"), 16, UIKit.GOLD))
	for it2 in GameState.inventory:
		var d2: Dictionary = Catalog.equipment.get(str(it2.get("def_id", "")), {})
		if d2.is_empty():
			continue
		var owner := str(it2.get("equipped_hero", ""))
		if owner != "" and owner != hid:
			continue
		var row2 := UIKit.hbox(8)
		row2.add_child(UIKit.label("%s (%s)" % [str(d2.get("name_ar", "")), Loc.rarity_name(str(d2.get("rarity", "common")))], 14))
		var eb := UIKit.gold_button(Loc.t("equip"), 90)
		eb.pressed.connect(_on_equip.bind(hid, str(it2.get("uid", "")), str(d2.get("slot", "weapon"))))
		row2.add_child(eb)
		v.add_child(row2)


func _on_unequip(hid: String, slot: String) -> void:
	GameState.unequip_slot(hid, slot)
	SaveSystem.save_game()
	_open_hero_gear(hid)


func _on_equip(hid: String, uid: String, slot: String) -> void:
	if GameState.equip_item(hid, uid, slot):
		if TutorialDirector:
			TutorialDirector.notify_equip()
		_open_hero_gear(hid)
	else:
		_toast(Loc.t("busy"))


func _production_text(production: Dictionary) -> String:
	var parts: Array[String] = []
	for k in EconomyMath.RES_KEYS:
		var amount := float(production.get(k, 0.0))
		if amount > 0.0:
			parts.append("%s %s" % [Loc.t(str(k)), String.num(amount, 3)])
	return "  ".join(parts)


func _cost_text(cost: Dictionary) -> String:
	var parts: Array = []
	for k in cost.keys():
		if int(cost[k]) > 0:
			parts.append("%s %d" % [Loc.t(str(k)), int(cost[k])])
	var s := ""
	for i in parts.size():
		if i > 0:
			s += "  "
		s += str(parts[i])
	return s


func _on_upgrade_skill(hid: String) -> void:
	AudioManager.play_click()
	if GameState.upgrade_hero_skill(hid):
		_open_heroes()
	else:
		_toast(Loc.t("not_enough"))


func _open_quests() -> void:
	AudioManager.play_click()
	var v := _open_shell(Loc.t("quests"))
	for q in ProgressRules.QUESTS:
		var qid := str(q.get("id", ""))
		var mark := Loc.t("claimed") if QuestManager.is_claimed(qid) else Loc.t("idle")
		var qtext := "%s%s — %s" % [Loc.t(str(q.get("text_key", qid))), _quest_progress(q), mark]
		v.add_child(UIKit.label(qtext, 14))
	v.add_child(UIKit.label(Loc.t("rewards"), 16, UIKit.GOLD))
	for q2 in ProgressRules.DAILY:
		var did := str(q2.get("id", ""))
		var mark2 := Loc.t("claimed") if QuestManager.is_daily_claimed(did) else Loc.t("idle")
		var dtext := "%s%s — %s" % [Loc.t(str(q2.get("text_key", did))), _quest_progress(q2), mark2]
		v.add_child(UIKit.label(dtext, 14))


func _quest_progress(quest: Dictionary) -> String:
	# Only the counted active-play quests show a denominator; every other quest
	# keeps its original single-line label.
	var need := int(quest.get("need", 0))
	if need <= 0 or QuestManager == null:
		return ""
	return " (%d/%d)" % [mini(need, QuestManager.progress_of(str(quest.get("event", "")))), need]


func _toast(msg: String) -> void:
	if not is_instance_valid(_toast_label):
		_toast_label = UIKit.label(msg, 16, UIKit.GOLD, true)
		_toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_toast_label.offset_left = -300
		_toast_label.offset_right = 300
		_toast_label.offset_top = 104
		_toast_label.offset_bottom = 156
		_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.add_child(_toast_label)
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_label.text = msg
	_toast_label.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.6)
	_toast_tween.tween_property(_toast_label, "modulate:a", 0.0, 0.4)
