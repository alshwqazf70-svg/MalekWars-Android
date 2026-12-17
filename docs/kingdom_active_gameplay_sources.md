# المملكة النشطة — النصوص النهائية الكاملة للملفات المعدّلة والجديدة

هذا الملف مكمّل لـ`kingdom_active_gameplay.md`: الأول يشرح المراحل والقرارات والفروقات،
وهذا يعرض **المحتوى النهائي الكامل** لكل ملف كتبناه أو عدّلناه، بعد آخر التزام
(`f6fd619`)، ليسهل نسخه أو مراجعته دون فتح المستودع.

خريطة المراحل لكل ملف:

| الملف | المراحل التي لمسته |
|-------|--------------------|
| `scripts/kingdom/KingdomController.gd` | A, B, C, D, E |
| `scripts/autoload/GameState.gd` | B, D |
| `scripts/autoload/QuestManager.gd` | E |
| `scripts/autoload/SaveSystem.gd` | D |
| `scripts/autoload/TutorialDirector.gd` | A |
| `scripts/autoload/Loc.gd` | B, C, D, E |
| `scripts/progress/ProgressRules.gd` | E |
| `tests/test_active_kingdom.gd` | D, E (ملف جديد) |
| `tests/runtime_tests.gd` | D (ثلاثة أسطر تأكيد فقط — الملف ضخم وسابق للمهمة) |
| `tests/test_world_gather.gd` | D (سطر واحد) |
| `.github/workflows/android.yml` | D (خطوة CI جديدة) |

**قاعدة العرض:** كل ملف مليء بالكامل أدناه، ما عدا ثلاثة ملفات كبيرة سابقة للمهمة لم يتغيّر
منها إلا أسطر قليلة (`runtime_tests.gd` 2300 سطر، `test_world_gather.gd` 160 سطرًا،
`android.yml` 384 سطرًا): تُعرض فيها الأسطر المتغيّرة حرفيًا في نهاية الملف، ونسختها
الكاملة في المستودع نفسه.

---

## `scripts/kingdom/KingdomController.gd` — المراحل: A, B, C, D, E

```gdscript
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
const FARM_GROW_SECONDS := 20.0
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

# Visual workers do not own resources. GameState remains the sole producer.
const WORKER_RESOURCE := {"farm": "food", "lumber": "wood", "quarry": "stone", "iron_mine": "iron", "gold_mine": "gold"}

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
var farm_state: Dictionary = {
	"phase": "empty",
	"planted_at": 0.0,
	"grow_seconds": FARM_GROW_SECONDS,
}
var mine_progress: Dictionary = {"quarry": 0.0, "iron_mine": 0.0, "gold_mine": 0.0}
var _building_sigs: Dictionary = {}
var _army_sig := ""
var _city_frame_sig := ""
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
var _press_active := false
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


func _ready() -> void:
	rng.randomize()
	MeshFactory.set_quality(GameState.quality())
	starter_visuals_active = _is_starter_mode()
	world = Node3D.new()
	world.name = "KingdomWorld"
	add_child(world)
	_build_environment()
	_build_city_frame()
	_place_buildings()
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
	camera.bounds = Rect2(-18, -16, 36, 32)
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
	EnvironmentBuilder.build(environment_root, "kingdom", Vector2(32, 28), GameState.quality(), rng, starter_visuals_active, GameState.districts_unlocked >= 4)


func _on_tutorial_step_changed() -> void:
	var was_starter := starter_visuals_active
	var now_starter := _is_starter_mode()
	starter_visuals_active = now_starter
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
	var signature := "%s|%s|%d|%s|%d|%d|%d|%d|%d|%d|%d" % [starter_visuals_active, GameState.quality(), GameState.districts_unlocked, GameState.tutorial_step >= 1, GameState.building_level("walls"), GameState.building_level("watchtower"), GameState.building_level("farm"), GameState.building_level("lumber"), GameState.building_level("quarry"), GameState.building_level("gold_mine"), GameState.building_level("warehouse")]
	if signature == _city_frame_sig and is_instance_valid(city_frame_root):
		return
	_city_frame_sig = signature
	if is_instance_valid(city_frame_root):
		city_frame_root.queue_free()
	city_frame_root = Node3D.new()
	city_frame_root.name = "KingdomCityFrame"
	world.add_child(city_frame_root)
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
		var farm_pen := MeshFactory.make_palisade_ring(2.4, 2.4, 14, 1.05)
		farm_pen.name = "farm_pen"
		farm_pen.position = slot_pos("farm")
		city_frame_root.add_child(farm_pen)

	# Build only roads that lead to structures the player has actually built.
	var has_roads := false
	for id in SLOTS.keys():
		if id == "castle" or not GameState.is_district_open(id):
			continue
		var dest: Vector3 = slot_pos(str(id))
		var mid := dest * 0.5
		var road := MeshFactory.make_road(dest.length() + 0.5, 1.15)
		road.name = "KingdomRoad_%s" % id
		road.position = Vector3(mid.x, 0.025, mid.z)
		road.rotation.y = atan2(dest.x, dest.z)
		city_frame_root.add_child(road)
		has_roads = true
	if has_roads:
		var lane := MeshFactory.make_curved_lane(30.0, 1.45)
		lane.position = Vector3(0, 0.02, 0)
		city_frame_root.add_child(lane)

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
	world.add_child(vis)
	visuals[id] = vis
	_building_sigs[id] = "%d_%s" % [lv, busy]


func _rebuild_buildings() -> void:
	_build_city_frame()
	_refresh_worker_navigation()
	# Dynamic expansion uses the same owned environment as a loaded settlement.
	# The path root is its idempotency marker; never duplicate hamlets on signals.
	if not starter_visuals_active and GameState.districts_unlocked >= 4 and is_instance_valid(environment_root) and environment_root.find_child("kingdom_hamlet_paths", true, false) == null:
		EnvironmentBuilder.add_kingdom_settlement_dressing(environment_root, GameState.quality(), rng)
	for id in SLOTS.keys():
		var vis_now := _building_visible(id)
		var sig := "%d_%s" % [GameState.building_level(id), GameState.building_busy(id)]
		if vis_now and str(_building_sigs.get(id, "")) == sig and visuals.has(id) and is_instance_valid(visuals[id]):
			continue
		if vis_now:
			_building_sigs[id] = sig
		else:
			_building_sigs.erase(id)
		_spawn_building(id)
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
	var kind := str(actor.get("kind", ""))
	if kind == "resource_worker":
		return "resource:" + str(actor.get("site", ""))
	if kind == "builder":
		return "builder:%d" % int(actor.get("index", 0))
	return ""


func _spawn_wanderers() -> void:
	var sig := _army_signature()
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
		wanderers.append({"n": blob, "t": blob.position, "bob": rng.randf() * TAU, "still": true, "kind": "troop_group", "unit_id": str(uid), "count": c})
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
			hero_root.position = Vector3(2.8, 0, 3.2)
			hero_root.rotation_degrees.y = -35.0
			hero_root.scale = Vector3(1.72, 1.72, 1.72) if starter_visuals_active else Vector3(1.55, 1.55, 1.55)
		else:
			hero_root.position = hero_spots[hero_index % hero_spots.size()]
			hero_root.scale = Vector3(1.42, 1.42, 1.42)
		var label_text := "الملك مالك" if str(hero_id) == "malik" else str(hero_def.get("name_ar", hero_id))
		var hero_label := MeshFactory.make_nameplate(label_text)
		hero_label.name = "HeroNameplate"
		# The hero model is intentionally enlarged; counter-scale its label so text stays world-sized.
		hero_label.scale = Vector3(1.0 / hero_root.scale.x, 1.0 / hero_root.scale.y, 1.0 / hero_root.scale.z)
		hero_label.position = Vector3(0, 2.35 if hero_visual == "hero_faris" else 1.85, 0)
		hero_root.add_child(hero_label)
		hero_root.add_child(MeshFactory.make_blob_shadow(0.55))
		world.add_child(hero_root)
		var hero_actor := {"n": hero_root, "t": hero_root.position, "bob": rng.randf() * TAU, "still": true, "kind": "hero", "hero_id": str(hero_id)}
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
		var builder_actor := {"n": worker, "t": home + Vector3(0.7, 0, 0.3), "home": home, "target": target, "worker": true, "site": "farm", "index": worker_index, "bob": rng.randf() * TAU, "still": false}
		if not starter_visuals_active:
			builder_actor["kind"] = "builder"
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
			site_worker.position = _worker_paths.nearest_open(slot_pos(site_id) + Vector3(2.0, 0, 1.1))
			var cargo := _make_worker_cargo(site_id)
			site_worker.add_child(cargo)
			cargo.visible = false
			world.add_child(site_worker)
			wanderers.append({"n": site_worker, "t": site_worker.position, "home": site_worker.position, "worker": true, "kind": "resource_worker", "phase": "work", "phase_time": 1.0 + float(si) * 0.3, "cargo": cargo, "site": site_id, "index": worker_spots.size() + si, "bob": rng.randf() * TAU, "still": false})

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
			wanderers.append({"n": guard, "t": guard.position, "bob": rng.randf() * TAU, "still": true})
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
			wanderers.append({"n": guard_root, "t": guard_root.position, "bob": rng.randf() * TAU, "still": false, "kind": "gate_guard", "patrol": [guard_root.position, Vector3(side * 4.0, 0, 17.1)], "patrol_index": 0, "patrol_wait": 2.0 + absf(side)})

	# Removed sites are freed; route versioning sends survivors around new
	# obstacles. Continuing actors avoided allocating replacement models.
	for retired in continuing_workers.values():
		var retired_node: Node = retired.get("n")
		if is_instance_valid(retired_node):
			retired_node.queue_free()

	# Resolve skeleton/animation nodes once, not by recursive tree search every frame.
	for actor in wanderers:
		var actor_node: Node = actor["n"]
		var animation := ModelLibrary.find_anim(actor_node)
		actor["anim"] = animation
		actor["idle_clip"] = ModelLibrary.idle_animation_name(animation)
		actor["walk_clip"] = ModelLibrary.walk_animation_name(animation)
		actor["work_clip"] = ""
		if animation != null and str(actor.get("kind", "")) in ["resource_worker", "builder", "hero"]:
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
		obstacles.append({"position": at, "radius": radius})
	_construction_sites = busy_sites
	var signature := ",".join(signature_parts)
	if signature == _worker_path_sig:
		return
	_worker_path_sig = signature
	_worker_paths.configure(obstacles)
	_worker_path_version += 1


func _send_worker(actor: Dictionary, destination: Vector3) -> void:
	var worker: Node3D = actor.get("n")
	if not is_instance_valid(worker):
		return
	_refresh_worker_navigation()
	var route: Array[Vector3] = _worker_paths.route(worker.position, destination)
	actor["route"] = route
	actor["route_index"] = 0
	actor["route_version"] = _worker_path_version
	actor["route_destination"] = destination
	actor["route_retry"] = 3.0
	actor["trip_target"] = route.back() if not route.is_empty() else destination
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
	_advance_worker_route(actor, delta)
	var phase := str(actor.get("phase", "work"))
	var home: Vector3 = actor.get("home", worker.position)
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
			var destination := slot_pos("castle") + Vector3(3.7, 0, -1.5)
			if GameState.building_level("warehouse") > 0:
				destination = slot_pos("warehouse") + Vector3(-2.3, 0, 1.6)
			_send_worker(actor, destination)
			actor["phase"] = "to_store"
			cargo.visible = true
	elif phase == "to_store":
		var target: Vector3 = actor.get("trip_target", worker.position)
		if not (actor.get("route", []) as Array).is_empty() and int(actor.get("route_index", 0)) >= (actor.get("route", []) as Array).size() and worker.position.distance_to(target) < 0.2:
			actor["phase"] = "unload"
			actor["phase_time"] = 1.2
			cargo.visible = false
	elif phase == "unload":
		actor["phase_time"] = maxf(0.0, float(actor.get("phase_time", 0.0)) - delta)
		if float(actor["phase_time"]) <= 0.0:
			actor["phase"] = "to_site"
			_send_worker(actor, home)


func _make_worker(index: int) -> Node3D:
	var root := Node3D.new()
	root.name = "KingdomWorker_%d" % index
	var body := MeshFactory.make_builder()
	body.scale = Vector3(1.38, 1.38, 1.38)
	root.add_child(body)
	var plate := MeshFactory.make_nameplate("عامل")
	plate.modulate = Color(0.92, 0.86, 0.70)
	plate.position = Vector3(0, 2.15, 0)
	root.add_child(plate)
	return root


func _move_wanderer(actor: Dictionary, delta: float) -> bool:
	var node: Node3D = actor.get("n")
	if not is_instance_valid(node) or bool(actor.get("still", false)):
		return false
	var destination: Vector3 = actor.get("t", node.position)
	var direction := destination - node.position
	direction.y = 0.0
	var remaining := direction.length()
	var dt := maxf(delta, 0.0)
	# Commanded heroes ask for a brisker walk than the idle roamers; every other
	# actor keeps the historic 1.55 m/s because the key is optional.
	var cruise := maxf(0.35, float(actor.get("walk_speed", 1.55)))
	var target_speed := cruise if remaining > 0.05 else 0.0
	var speed := move_toward(float(actor.get("speed", 0.0)), target_speed, dt * 3.2)
	actor["speed"] = speed
	if remaining <= 0.001 or dt <= 0.0:
		return false
	var facing := atan2(-direction.x, -direction.z)
	node.rotation.y = lerp_angle(node.rotation.y, facing, clampf(dt * 6.0, 0.0, 1.0))
	node.position = node.position.move_toward(destination, minf(remaining, speed * dt))
	return node.position.distance_to(destination) > 0.18


func _hero_actor(hero_id: String) -> Dictionary:
	for actor in wanderers:
		if str(actor.get("kind", "")) == "hero" and str(actor.get("hero_id", "")) == hero_id:
			return actor
	return {}


func _command_hero(point: Vector3) -> void:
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
	var destination := _worker_paths.nearest_open(Vector3(point.x, 0.0, point.z))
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
	var index := int(actor.get("route_index", 0))
	# Consume every waypoint already reached, so the next target is always ahead.
	while index < route.size() and hero.position.distance_to(route[index]) < 0.30:
		index += 1
	actor["route_index"] = index
	var destination: Vector3 = actor.get("route_destination", hero.position)
	if index < route.size():
		destination = route[index]
	actor["t"] = destination
	if hero.position.distance_to(destination) > 0.32:
		return
	# Arrived: stand on the ordered spot instead of resuming the idle patrol loop.
	actor["commanded"] = false
	actor["still"] = true
	actor["route"] = []
	actor["t"] = hero.position
	actor["speed"] = 0.0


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
	if site == "" or not WORKER_RESOURCE.has(site):
		_toast(Loc.t("manual_gather_far"))
		return
	var actor := _hero_actor("malik")
	if actor.is_empty():
		return
	var resource := str(WORKER_RESOURCE[site])
	if hero_energy < GATHER_COST:
		_toast(Loc.t("manual_gather_tired"))
		return
	if int(GameState.resources.get(resource, 0)) >= int(GameState.storage_caps().get(resource, 0)):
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
	# One button, four verbs; the text comes from the site the king stands on.
	var blocked := hero_energy < GATHER_COST or _gather_cooldown > 0.0
	var info := {"text": Loc.t("act_gather"), "disabled": blocked}
	if _near_site == "":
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
	if _near_site == "":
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
	if _farm_phase() != "empty":
		return
	if hero_energy < GATHER_COST:
		_toast(Loc.t("manual_gather_tired"))
		return
	if int(GameState.resources.get("food", 0)) < FARM_SEED_COST:
		_toast(Loc.t("plant_no_seed"))
		return
	_spend(FARM_SEED_COST, "food")
	hero_energy = maxf(0.0, hero_energy - GATHER_COST)
	_gather_cooldown = GATHER_COOLDOWN
	farm_state["phase"] = "growing"
	farm_state["planted_at"] = GameState.now()
	farm_state["grow_seconds"] = FARM_GROW_SECONDS
	var actor := _hero_actor("malik")
	if not actor.is_empty():
		actor["phase"] = "gather"
		actor["phase_time"] = 0.9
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
	if _farm_phase() != "ready":
		return
	if hero_energy < GATHER_COST:
		_toast(Loc.t("manual_gather_tired"))
		return
	if int(GameState.resources.get("food", 0)) >= int(GameState.storage_caps().get("food", 0)):
		# A ripe crop waits in the field instead of being harvested into a full store.
		_toast(Loc.t("storage_full"))
		return
	var level := maxi(1, GameState.building_level("farm"))
	var amount := int(round(FARM_HARVEST_BASE * (1.0 + 0.12 * float(level))))
	hero_energy = maxf(0.0, hero_energy - GATHER_COST)
	_gather_cooldown = GATHER_COOLDOWN
	var before := int(GameState.resources.get("food", 0))
	# The harvest is a manual gain like any other: caps and signals apply.
	GameState.add_resources({"food": amount}, "manual_gather")
	var gained := int(GameState.resources.get("food", 0)) - before
	farm_state["phase"] = "empty"
	farm_state["planted_at"] = 0.0
	if gained > 0 and QuestManager != null:
		QuestManager.notify_manual_gather(gained)
	if QuestManager != null:
		QuestManager.notify_harvest()
	var actor := _hero_actor("malik")
	if not actor.is_empty():
		_hero_gather_feedback(actor, "farm", "food", gained, "harvest_done")
	else:
		AudioManager.play_hit()
		_toast(Loc.t("harvest_done") % gained)


func _on_mine_swing(site: String) -> void:
	if _gather_cooldown > 0.0:
		return
	var actor := _hero_actor("malik")
	if actor.is_empty():
		return
	var resource := str(WORKER_RESOURCE.get(site, "stone"))
	if hero_energy < GATHER_COST:
		_toast(Loc.t("manual_gather_tired"))
		return
	if int(GameState.resources.get(resource, 0)) >= int(GameState.storage_caps().get(resource, 0)):
		_toast(Loc.t("storage_full"))
		return
	hero_energy = maxf(0.0, hero_energy - GATHER_COST)
	_gather_cooldown = GATHER_COOLDOWN
	var progress := float(mine_progress.get(site, 0.0)) + MINE_STEP
	_hero_gather_feedback(actor, site, resource, 0)
	if progress < 0.999:
		mine_progress[site] = progress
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


func _update_action_row() -> void:
	if _action_row == null or _gather_btn == null or _energy_lbl == null:
		return
	_near_site = _nearest_resource_site()
	var show := _near_site != "" and modal != null and not modal.visible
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
	if _gather_btn.disabled != bool(state["disabled"]):
		_gather_btn.disabled = bool(state["disabled"])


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
	var fill := bar.get_node_or_null("fill") as Node3D
	if is_instance_valid(fill):
		fill.scale.x = maxf(0.02, share)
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
	# The plot grows with the crop: a scale ramp while growing, a golden overlay
	# when ready, nothing when the field is empty.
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
	_crop_patch.position = slot_pos("farm") + Vector3(0, 0.03, 1.55)
	var phase := _farm_phase()
	var share := 0.0
	if phase == "growing":
		var total := maxf(0.1, float(farm_state.get("grow_seconds", FARM_GROW_SECONDS)))
		share = clampf(1.0 - _farm_remaining() / total, 0.0, 1.0)
	elif phase == "ready":
		share = 1.0
	var target := Vector3(0.28, 0.06, 0.28)
	if phase != "empty":
		target = Vector3(0.35 + 0.65 * share, 0.25 + 0.75 * share, 0.35 + 0.65 * share)
	var grown := _crop_patch.scale.lerp(target, 0.12)
	_crop_patch.scale = grown
	if _crop_overlay != null:
		_crop_overlay.albedo_color.a = 0.42 if phase == "ready" else 0.0


func _apply_crop_overlay(node: Node) -> void:
	if node is MeshInstance3D and _crop_overlay != null:
		(node as MeshInstance3D).material_overlay = _crop_overlay
	for child in node.get_children():
		_apply_crop_overlay(child)


func _tick_hero_action(actor: Dictionary, delta: float) -> void:
	if str(actor.get("phase", "")) != "gather":
		return
	actor["phase_time"] = maxf(0.0, float(actor.get("phase_time", 0.0)) - delta)
	if float(actor["phase_time"]) <= 0.0:
		actor["phase"] = "idle"


func _park_auto_worker(actor: Dictionary) -> void:
	# Automatic workers switched off: the crew walks home once and waits for a
	# manual order. Hourly production in GameState is untouched either way.
	var cargo: Node3D = actor.get("cargo")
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


func _layout_allowed(id: String, target: Vector3) -> bool:
	# Bounded by the navigation region, clear of every other plot (a wider ring
	# around the keep, which is 15.2 m across at level 10) and never on a locked
	# district pad.
	var nav_region: Rect2i = KingdomPathPlannerScript.REGION
	var region := Rect2(Vector2(nav_region.position), Vector2(nav_region.size))
	if not region.grow(-2.0).has_point(Vector2(target.x, target.z)):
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
		if Vector2(at.x - target.x, at.z - target.z).length() < need:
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
		if str(actor.get("kind", "")) == "resource_worker":
			var site := str(actor.get("site", ""))
			if site == "" or not SLOTS.has(site):
				continue
			var home := _worker_paths.nearest_open(slot_pos(site) + Vector3(2.0, 0, 1.1))
			actor["home"] = home
			actor["phase"] = "to_site"
			_send_worker(actor, home)
		elif str(actor.get("kind", "")) == "builder":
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
		if not touch.pressed:
			_release_drag()
			return
		_begin_press(screen)
		return
	if event is InputEventScreenDrag:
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
	_update_action_row()
	_meter_tick = maxf(0.0, _meter_tick - delta)
	if _meter_tick <= 0.0:
		_meter_tick = 0.12
		_refresh_site_meters()
		_refresh_crop_patch()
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
	for w in wanderers:
		var n: Node3D = w["n"]
		if not is_instance_valid(n):
			continue
		if str(w.get("kind", "")) == "resource_worker":
			if bool(GameState.settings.get("auto_workers", true)):
				if worker_caps.is_empty():
					worker_caps = GameState.storage_caps()
				_tick_resource_worker(w, delta, worker_caps)
			else:
				_park_auto_worker(w)
		elif str(w.get("kind", "")) == "hero":
			_tick_commanded_hero(w, delta)
			_tick_hero_action(w, delta)
		elif str(w.get("kind", "")) == "builder":
			_tick_builder(w, delta, _construction_sites)
		elif w.has("patrol"):
			_tick_patrol(w, delta)
		var dest: Vector3 = w["t"]
		var moving := _move_wanderer(w, delta)
		w["bob"] = float(w.get("bob", 0.0)) + delta * 9.0
		var animation: AnimationPlayer = w.get("anim")
		if is_instance_valid(animation):
			var clip := str(w.get("walk_clip", "")) if moving else str(w.get("idle_clip", ""))
			if not moving and str(w.get("phase", "")) in ["work", "building", "gather"] and str(w.get("kind", "")) in ["resource_worker", "builder", "hero"] and str(w.get("work_clip", "")) != "":
				clip = str(w["work_clip"])
			if clip == "":
				clip = str(w.get("idle_clip", ""))
			if clip != "" and (animation.current_animation != clip or not animation.is_playing()):
				animation.play(clip)
		else:
			var leg_l: Node = w.get("leg_l")
			var leg_r: Node = w.get("leg_r")
			if is_instance_valid(leg_l) and leg_l is Node3D:
				(leg_l as Node3D).rotation_degrees.x = sin(float(w["bob"])) * (28.0 if moving else 6.0)
			if is_instance_valid(leg_r) and leg_r is Node3D:
				(leg_r as Node3D).rotation_degrees.x = -sin(float(w["bob"])) * (28.0 if moving else 6.0)
		if str(w.get("kind", "")) in ["resource_worker", "builder"] or w.has("patrol"):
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
	# One contextual action button: it only appears while the king stands next
	# to a working production site, above the navigation bar, and never blocks
	# the world when hidden.
	_action_row = UIKit.hbox(8)
	_action_row.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_action_row.offset_left = -160
	_action_row.offset_right = 160
	_action_row.offset_top = -168
	_action_row.offset_bottom = -104
	_action_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_action_row)
	_energy_lbl = UIKit.label("", 13, UIKit.CREAM)
	_action_row.add_child(_energy_lbl)
	_gather_btn = UIKit.gold_button(Loc.t("act_gather"), 150)
	_gather_btn.custom_minimum_size = Vector2(150, 56)
	_gather_btn.pressed.connect(_on_action)
	_action_row.add_child(_gather_btn)
	_action_row.visible = false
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
	if modal.visible:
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
		if str(picked_actor.get("kind", "")) == "hero":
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
			_command_hero(point)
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
	var mus_on: bool = bool(GameState.settings.get("music", true))
	var mus := UIKit.gold_button("%s: %s" % [Loc.t("music"), Loc.t("on") if mus_on else Loc.t("off")])
	mus.pressed.connect(_toggle_music)
	v.add_child(mus)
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
	SaveSystem.save_game()
	App._apply_quality()
	App.go_kingdom()


func _toggle_sfx() -> void:
	GameState.settings["sfx"] = not bool(GameState.settings.get("sfx", true))
	SaveSystem.save_game()
	_open_settings()


func _toggle_music() -> void:
	GameState.settings["music"] = not bool(GameState.settings.get("music", true))
	SaveSystem.save_game()
	AudioManager.apply_music()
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
	var l := UIKit.label(msg, 16, UIKit.GOLD)
	l.set_anchors_preset(Control.PRESET_CENTER_TOP)
	l.offset_top = 70
	hud.add_child(l)
	var tw := create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(l, "modulate:a", 0.0, 0.4)
	tw.tween_callback(l.queue_free)

```

---

## `scripts/autoload/GameState.gd` — المراحل: B, D

```gdscript
extends Node

const SAVE_VERSION := 6
const _WorldRaidRules := preload("res://scripts/world/WorldRaidRules.gd")
# Computer-controlled partners only; no network or simulated player presence.
const AI_PARTNERS := {
	"cedar": {"name_ar": "إمارة الأرز", "give": "food", "receive": "wood", "target": "moonpack", "contract_gold": 30},
	"quarry": {"name_ar": "اتحاد المحاجر", "give": "wood", "receive": "stone", "target": "ancient_giant", "contract_gold": 50},
	"forge": {"name_ar": "حلف الحدادين", "give": "food", "receive": "iron", "target": "ember_camp", "contract_gold": 40},
}
const AI_PACT_COST := 50
const AI_TRADE_COST := 100
const AI_TRADE_YIELD := 120
const AI_TRADE_COOLDOWN := 21600.0
const OFFLINE_CAP_SECONDS := 8.0 * 3600.0
const DISTRICT_OF := {
	"castle": 1, "farm": 1, "barracks": 1, "walls": 1,
	"lumber": 2, "warehouse": 2, "quarry": 2, "gold_mine": 2,
	"iron_mine": 3, "hospital": 3, "training_grounds": 3, "watchtower": 3,
	"academy": 4, "hero_hall": 4, "workshop": 4, "alliance": 4,
}

var resources: Dictionary = {}
var buildings: Dictionary = {}
# Drag-and-drop layout: building id -> {"x": float, "z": float}. Missing ids
# fall back to the KingdomController.SLOTS default, so save v5 and older keep
# their exact settlement and only moved buildings are stored.
var building_layout: Dictionary = {}
var army: Dictionary = {}
var wounded: Dictionary = {}
var training: Dictionary = {}
var heroes_state: Dictionary = {}
var selected_heroes: Array = []
var research_lv: Dictionary = {}
var researching: Dictionary = {}
var inventory: Array = []
var campaign_stars: Dictionary = {}
var unlocked_stage: String = "c1s1"
var occupied: Dictionary = {}
var marches: Array = []
var army_away: Dictionary = {}
var world_resource_stock: Dictionary = {}
var world_bounty_next_at: Dictionary = {}
var ai_diplomacy: Dictionary = {}
var world_raid: Dictionary = {}
var world_raid_next_at := 0.0
var world_raid_sequence := 0
var item_seq: int = 1
var settings: Dictionary = {}
signal marches_changed
var last_tick_unix: float = 0.0
var _offline_processing := false
var player_name: String = "المالك"
var tutorial_done: bool = false
var tutorial_step: int = 0
var intro_seen: bool = false
var kingdom_named: bool = false
var districts_unlocked: int = 1
var prod_frac: Dictionary = {"food": 0.0, "wood": 0.0, "stone": 0.0, "iron": 0.0, "gold": 0.0}
var heal_frac: float = 0.0
var quest_claimed: Dictionary = {}
var daily_day: String = ""
var daily_claimed: Dictionary = {}
var _drop_rng := RandomNumberGenerator.new()

signal resources_changed
signal resources_gained(deltas: Dictionary, source: String)
signal buildings_changed
signal army_changed
signal campaign_changed


func _ready() -> void:
	# SaveSystem loads after autoloads are ready.
	_drop_rng.randomize()


func reset_new_game() -> void:
	resources = {"food": 800, "wood": 900, "stone": 400, "iron": 200, "gold": 350, "gems": 10}
	buildings = {
		"castle": {"level": 1, "busy_until": 0, "pending_level": 0},
	}
	building_layout = {}
	army = {}
	wounded = {}
	training = {}
	heroes_state = {
		"malik": {"unlocked": true, "level": 1, "xp": 0, "gear": {}, "skill_lv": 1},
	}
	selected_heroes = ["malik"]
	research_lv = {}
	researching = {}
	inventory = []
	item_seq = 1
	_add_item("iron_sword", 1)
	_add_item("scale_mail", 1)
	campaign_stars = {}
	unlocked_stage = "c1s1"
	occupied = {"home": true}
	marches = []
	army_away = {}
	world_resource_stock = {}
	world_bounty_next_at = {}
	ai_diplomacy = {"partner": "", "next_trade": 0.0, "trust": {}}
	world_raid = {}
	world_raid_next_at = 0.0
	world_raid_sequence = 0
	settings = {"lang": "ar", "quality": "med", "music": true, "sfx": true, "show_fps": false, "music_volume": 65.0, "sfx_volume": 75.0, "show_input_debug": false, "auto_workers": true}
	prod_frac = {"food": 0.0, "wood": 0.0, "stone": 0.0, "iron": 0.0, "gold": 0.0}
	heal_frac = 0.0
	last_tick_unix = Time.get_unix_time_from_system()
	tutorial_done = false
	tutorial_step = 0
	intro_seen = false
	kingdom_named = false
	districts_unlocked = 1
	quest_claimed = {}
	daily_day = ""
	daily_claimed = {}
	Loc.lang = "ar"


func to_save() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"resources": resources,
		"buildings": buildings,
		"building_layout": building_layout,
		"army": army,
		"wounded": wounded,
		"training": training,
		"heroes_state": heroes_state,
		"selected_heroes": selected_heroes,
		"research_lv": research_lv,
		"researching": researching,
		"inventory": inventory,
		"campaign_stars": campaign_stars,
		"unlocked_stage": unlocked_stage,
		"occupied": occupied,
		"marches": marches,
		"army_away": army_away,
		"world_resource_stock": world_resource_stock,
		"world_bounty_next_at": world_bounty_next_at,
		"ai_diplomacy": ai_diplomacy,
		"world_raid": world_raid,
		"world_raid_next_at": world_raid_next_at,
		"world_raid_sequence": world_raid_sequence,
		"item_seq": item_seq,
		"settings": settings,
		"last_tick_unix": last_tick_unix,
		"prod_frac": prod_frac,
		"heal_frac": heal_frac,
		"player_name": player_name,
		"tutorial_done": tutorial_done,
		"tutorial_step": tutorial_step,
		"intro_seen": intro_seen,
		"kingdom_named": kingdom_named,
		"districts_unlocked": districts_unlocked,
		"quest_claimed": quest_claimed,
		"daily_day": daily_day,
		"daily_claimed": daily_claimed,
	}


func apply_save(data: Dictionary) -> void:
	reset_new_game()
	if int(data.get("version", 1)) > SAVE_VERSION:
		push_warning("Save is newer than this build; loading compatible fields only.")
	resources = _merge_dict(resources, data.get("resources", {}))
	buildings = data.get("buildings", buildings)
	# Version six stores only moved buildings; a version-five record has no key
	# at all and therefore keeps every default slot untouched.
	building_layout = _clean_layout(data.get("building_layout", {}))
	army = _to_int_dict(data.get("army", army))
	wounded = _to_int_dict(data.get("wounded", {}))
	training = data.get("training", {})
	heroes_state = data.get("heroes_state", heroes_state)
	selected_heroes = data.get("selected_heroes", selected_heroes)
	research_lv = _to_int_dict(data.get("research_lv", {}))
	researching = data.get("researching", {})
	inventory = data.get("inventory", inventory)
	campaign_stars = _to_int_dict(data.get("campaign_stars", {}))
	unlocked_stage = str(data.get("unlocked_stage", "c1s1"))
	occupied = data.get("occupied", occupied)
	marches = data.get("marches", [])
	army_away = _to_int_dict(data.get("army_away", {}))
	world_resource_stock = data.get("world_resource_stock", {})
	world_bounty_next_at = data.get("world_bounty_next_at", {})
	ai_diplomacy = _merge_dict(ai_diplomacy, data.get("ai_diplomacy", {}))
	world_raid = data.get("world_raid", {})
	world_raid_next_at = float(data.get("world_raid_next_at", 0.0))
	world_raid_sequence = maxi(0, int(data.get("world_raid_sequence", 0)))
	# An interrupted defense can be started again, as with world marches.
	if str(world_raid.get("status", "")) == "in_battle":
		world_raid["status"] = "ready"
	item_seq = int(data.get("item_seq", 1))
	settings = _merge_dict(settings, data.get("settings", {}))
	settings["lang"] = "ar"
	# This is a developer diagnostic, not player HUD; keep it hidden in old saves too.
	settings["show_fps"] = false
	last_tick_unix = float(data.get("last_tick_unix", Time.get_unix_time_from_system()))
	prod_frac = _merge_dict(prod_frac, data.get("prod_frac", {}))
	heal_frac = clampf(float(data.get("heal_frac", 0.0)), 0.0, 0.999999)
	player_name = str(data.get("player_name", player_name))
	tutorial_done = bool(data.get("tutorial_done", false))
	tutorial_step = int(data.get("tutorial_step", 0))
	intro_seen = bool(data.get("intro_seen", false))
	kingdom_named = bool(data.get("kingdom_named", false))
	districts_unlocked = int(data.get("districts_unlocked", 0))
	var ver := int(data.get("version", 1))
	if ver < 2:
		# Old saves already had a kingdom; do not force intro/tutorial again.
		intro_seen = true
		kingdom_named = true
		tutorial_done = true
		tutorial_step = ProgressRules.step_count()
		if player_name.strip_edges() == "":
			player_name = "المالك"
	elif not kingdom_named:
		kingdom_named = player_name != "" and player_name != "المالك"
	if districts_unlocked < 1:
		if tutorial_done or building_level("farm") > 0 or building_level("barracks") > 0:
			districts_unlocked = 4
		else:
			districts_unlocked = 1
	districts_unlocked = clampi(districts_unlocked, 1, 4)
	# Version 3 stored numeric tutorial indices before the army and expansion
	# steps were inserted. Preserve completed progress and route unfinished
	# first battles through training without replaying already won stages.
	if ver >= 2 and ver < 4 and not tutorial_done:
		var old_step := tutorial_step
		if old_step >= 4:
			tutorial_step = old_step + 1
		if old_step >= 9:
			tutorial_step += 1
		if old_step in [4, 5] and int(campaign_stars.get("c1s1", 0)) < 1 and army_count("swordsman") < 6:
			tutorial_step = ProgressRules.step_index("train_first_army")
		elif old_step == 9 and districts_unlocked < 4 and building_level("academy") <= 0:
			tutorial_step = ProgressRules.step_index("expand_academy_district")
	quest_claimed = data.get("quest_claimed", {})
	daily_day = str(data.get("daily_day", ""))
	daily_claimed = data.get("daily_claimed", {})
	Loc.lang = "ar"
	_normalize_inventory()
	_normalize_heroes()


func _merge_dict(base: Dictionary, over: Dictionary) -> Dictionary:
	var out := base.duplicate()
	for k in over.keys():
		out[k] = over[k]
	return out


func _to_int_dict(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d.keys():
		out[str(k)] = int(d[k])
	return out


func now() -> float:
	# Wall-clock timers are accepted for this single-player build.
	return Time.get_unix_time_from_system()


func apply_offline_progress() -> void:
	# SaveSystem commits after this method returns; intermediate tutorial and
	# quest signals must not persist a half-applied offline window.
	_offline_processing = true
	var t := now()
	var dt: float = clampf(t - last_tick_unix, 0.0, OFFLINE_CAP_SECONDS)
	_advance_economy_window(t - dt, t)
	_update_world_raid(t)
	last_tick_unix = t
	resources_changed.emit()
	buildings_changed.emit()
	army_changed.emit()
	_offline_processing = false


func _advance_economy_window(start: float, end: float) -> void:
	# Production, healing and upkeep use the state active in each interval.
	# This applies equally to offline progress and a long foreground frame.
	var events: Array[float] = []
	for id in buildings:
		var completion := float((buildings[id] as Dictionary).get("busy_until", 0.0))
		if completion > start and completion <= end:
			events.append(completion)
	for timer in [training, researching]:
		var completion := float(timer.get("finish_at", 0.0))
		if completion > start and completion <= end:
			events.append(completion)
	for march in marches:
		var status := str(march.get("status", ""))
		var deadlines: Array = []
		if status == "marching":
			deadlines = [march.get("arrive", 0.0)]
		elif status == "gathering":
			deadlines = [march.get("gather_finish", 0.0), march.get("return_arrive", 0.0)]
		elif status == "returning":
			deadlines = [march.get("return_arrive", 0.0)]
		for deadline in deadlines:
			var completion := float(deadline)
			if completion > start and completion <= end:
				events.append(completion)
	events.sort()
	_resolve_timers(start)
	_tick_marches(start)
	var cursor := start
	for completion in events:
		var elapsed := maxf(0.0, completion - cursor)
		_produce(elapsed)
		_heal_wounded(elapsed)
		_resolve_timers(completion)
		_tick_marches(completion)
		cursor = completion
	_produce(maxf(0.0, end - cursor))
	_heal_wounded(maxf(0.0, end - cursor))
	_resolve_timers(end)
	_tick_marches(end)


func _has_due_timed_event(t: float) -> bool:
	for id in buildings:
		var completion := float((buildings[id] as Dictionary).get("busy_until", 0.0))
		if completion > 0.0 and completion <= t:
			return true
	for timer in [training, researching]:
		if timer.has("finish_at") and float(timer["finish_at"]) <= t:
			return true
	for march in marches:
		var status := str(march.get("status", ""))
		var deadline := 0.0
		if status == "marching":
			deadline = float(march.get("arrive", 0.0))
		elif status == "gathering":
			deadline = float(march.get("gather_finish", 0.0))
		elif status == "returning":
			deadline = float(march.get("return_arrive", 0.0))
		if deadline > 0.0 and deadline <= t:
			return true
	return false


func tick(delta: float) -> void:
	var t := now()
	var due := _has_due_timed_event(t)
	if not due:
		_produce(delta)
		_heal_wounded(delta)
		last_tick_unix = t
		_update_world_raid(t)
		return
	# Tutorial, quest and march callbacks can save synchronously. Defer those
	# saves until the entire frame is applied, exactly as for offline progress.
	var was_processing := _offline_processing
	_offline_processing = true
	_advance_economy_window(t - maxf(0.0, delta), t)
	_update_world_raid(t)
	last_tick_unix = t
	_offline_processing = was_processing
	if due and not _offline_processing:
		SaveSystem.save_game()


func _produce(seconds: float) -> void:
	if seconds <= 0.0:
		return
	var per_hour := production_per_hour()
	var cap := storage_caps()
	var hours := seconds / 3600.0
	var changed := false
	var upkeep := float(total_army() + wounded_total()) * 0.12 * hours
	for k in prod_frac.keys():
		var net := float(per_hour.get(k, 0)) * hours
		if k == "food":
			net -= upkeep
		prod_frac[k] = float(prod_frac[k]) + net
		# int() truncates toward zero, so signed fractions accumulate until a
		# whole unit is earned or consumed. Never create debt below zero food.
		var whole := int(prod_frac[k])
		if whole != 0:
			var old_amount := int(resources.get(k, 0))
			resources[k] = clampi(old_amount + whole, 0, int(cap.get(k, 999999)))
			prod_frac[k] = float(prod_frac[k]) - float(whole)
			changed = changed or int(resources[k]) != old_amount
		if k == "food" and int(resources.get(k, 0)) == 0 and float(prod_frac[k]) < 0.0:
			prod_frac[k] = 0.0
	if changed:
		EconomyMath.clamp_res(resources, cap)
		resources_changed.emit()


func building_production_per_hour(id: String) -> Dictionary:
	var prod := EconomyMath.production_for(id, building_level(id))
	for k in ["food", "wood", "stone", "gold"]:
		prod[k] = float(prod[k]) * (1.0 + 0.06 * research_level(k + "_prod"))
	return prod


func production_per_hour() -> Dictionary:
	var per_hour := EconomyMath.empty_res()
	for id in buildings.keys():
		var prod := building_production_per_hour(str(id))
		for k in EconomyMath.RES_KEYS:
			per_hour[k] = float(per_hour[k]) + float(prod.get(k, 0))
	return per_hour


func storage_caps() -> Dictionary:
	var cap := EconomyMath.storage_cap(building_level("castle"), building_level("warehouse"))
	cap["food"] = int(cap["food"] * (1.0 + 0.08 * research_level("storage")))
	return cap


func layout_pos(id: String, fallback: Vector3) -> Vector3:
	# KingdomController.slot_pos() is the only reader: unmoved buildings keep the
	# canonical slot grid, moved ones use their saved x/z on the ground plane.
	var entry: Dictionary = building_layout.get(id, {})
	if entry.is_empty():
		return fallback
	return Vector3(float(entry.get("x", fallback.x)), 0.0, float(entry.get("z", fallback.z)))


func set_building_layout(id: String, pos: Vector3) -> void:
	if id == "" or id == "castle":
		return
	building_layout[id] = {"x": snappedf(pos.x, 0.01), "z": snappedf(pos.z, 0.01)}
	# Layout edits are committed immediately: a crash mid-drag must not lose the
	# settlement the player just arranged.
	var saver := get_node_or_null("/root/SaveSystem")
	if saver != null:
		saver.save_game()


func clear_building_layout(id: String) -> void:
	if building_layout.erase(id):
		var saver := get_node_or_null("/root/SaveSystem")
		if saver != null:
			saver.save_game()


func _clean_layout(raw: Variant) -> Dictionary:
	# Untrusted save data: keep only finite, in-bounds x/z pairs.
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for key in (raw as Dictionary).keys():
		var entry: Variant = (raw as Dictionary)[key]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var pos: Dictionary = entry
		if typeof(pos.get("x")) not in [TYPE_INT, TYPE_FLOAT] or typeof(pos.get("z")) not in [TYPE_INT, TYPE_FLOAT]:
			continue
		var x := float(pos["x"])
		var z := float(pos["z"])
		if not is_finite(x) or not is_finite(z):
			continue
		if absf(x) > 20.0 or absf(z) > 20.0:
			continue
		out[str(key)] = {"x": x, "z": z}
	return out


func add_resources(deltas: Dictionary, source: String) -> void:
	# Single entry point for player-driven gains (manual gathering, harvests,
	# mine pay-outs). Storage caps stay authoritative and the amount actually
	# credited is published so the caller can report the real number.
	var caps := storage_caps()
	var gained := {}
	for key in deltas.keys():
		var resource := str(key)
		if not resources.has(resource):
			continue
		var cap := int(caps.get(resource, 999999))
		var add := mini(maxi(0, int(deltas[key])), maxi(0, cap - int(resources[resource])))
		if add <= 0:
			continue
		resources[resource] = int(resources[resource]) + add
		gained[resource] = add
	if gained.is_empty():
		return
	resources_changed.emit()
	resources_gained.emit(gained, source)


func grant_resources(reward: Dictionary) -> void:
	var gained := {}
	for k in reward.keys():
		if k == "xp" or k == "hero":
			continue
		if resources.has(k):
			var add := int(reward[k])
			if add != 0:
				gained[k] = add
			resources[k] = int(resources[k]) + add
	EconomyMath.clamp_res(resources, storage_caps())
	resources_changed.emit()
	if not gained.is_empty():
		resources_gained.emit(gained, "grant")


func _heal_wounded(seconds: float) -> void:
	var hosp := building_level("hospital")
	if hosp <= 0:
		return
	var heal_per_sec := 0.15 * float(hosp)
	var budget := heal_per_sec * maxf(0.0, seconds) + heal_frac
	var whole_budget := int(floor(budget))
	heal_frac = budget - float(whole_budget)
	var changed := false
	for id in wounded.keys().duplicate():
		if whole_budget <= 0:
			break
		var n := int(wounded[id])
		var healed := mini(n, whole_budget)
		if healed <= 0:
			continue
		wounded[id] = n - healed
		army[id] = int(army.get(id, 0)) + healed
		whole_budget -= healed
		changed = true
		if int(wounded[id]) <= 0:
			wounded.erase(id)
	if wounded.is_empty():
		heal_frac = 0.0
	if changed:
		army_changed.emit()


func _resolve_timers(t: float) -> void:
	var changed := false
	var army_updated := false
	for id in buildings.keys():
		var b: Dictionary = buildings[id]
		if float(b.get("busy_until", 0)) > 0.0 and t >= float(b["busy_until"]):
			var pending := int(b.get("pending_level", 0))
			if pending > 0:
				b["level"] = pending
				b["pending_level"] = 0
			b["busy_until"] = 0
			changed = true
	if training.has("finish_at") and t >= float(training["finish_at"]):
		var uid := str(training.get("unit", ""))
		var count := int(training.get("count", 0))
		army[uid] = int(army.get(uid, 0)) + count
		training = {}
		army_updated = true
		changed = true
	if researching.has("finish_at") and t >= float(researching["finish_at"]):
		var rid := str(researching.get("id", ""))
		research_lv[rid] = research_level(rid) + 1
		researching = {}
		changed = true
	# Signals may synchronously save; publish only after every due timer has
	# been applied so a save cannot capture half of a simultaneous completion.
	if army_updated:
		army_changed.emit()
	if changed:
		buildings_changed.emit()


func building_level(id: String) -> int:
	return int(buildings.get(id, {}).get("level", 0))


func building_busy(id: String) -> bool:
	return float(buildings.get(id, {}).get("busy_until", 0)) > now()


func research_level(id: String) -> int:
	return int(research_lv.get(id, 0))


func castle_cap() -> int:
	return building_level("castle")


func requirement_missing(id: String) -> String:
	var def: Dictionary = Catalog.buildings.get(id, {})
	var req: Dictionary = def.get("requires", {})
	for k in req.keys():
		if building_level(str(k)) < int(req[k]):
			return str(k)
	return ""


func can_upgrade(id: String) -> bool:
	var lv := building_level(id)
	var def: Dictionary = Catalog.buildings.get(id, {})
	if def.is_empty() or not is_district_open(id):
		return false
	if lv >= int(def.get("max_level", 10)):
		return false
	if id != "castle" and lv > 0 and lv >= castle_cap():
		return false
	if building_busy(id):
		return false
	if requirement_missing(id) != "":
		return false
	var cost := upgrade_cost(id)
	return EconomyMath.can_afford(resources, cost)


func upgrade_cost(id: String) -> Dictionary:
	var def: Dictionary = Catalog.buildings.get(id, {})
	var next_lv := building_level(id) + 1
	return EconomyMath.scale_cost(def.get("base_cost", {}), next_lv)


func start_upgrade(id: String) -> bool:
	# Never overwrite a completed job that has not yet been processed by tick.
	_resolve_timers(now())
	if not can_upgrade(id):
		return false
	var cost := upgrade_cost(id)
	EconomyMath.sub_res(resources, cost)
	if not buildings.has(id):
		buildings[id] = {"level": 0, "busy_until": 0, "pending_level": 0}
	var next_lv := building_level(id) + 1
	var bonus := 0.05 * float(research_level("build_spd"))
	var secs := EconomyMath.build_seconds(next_lv, bonus)
	buildings[id]["pending_level"] = next_lv
	buildings[id]["busy_until"] = now() + float(secs)
	resources_changed.emit()
	buildings_changed.emit()
	SaveSystem.save_game()
	return true


func district_for(id: String) -> int:
	return int(DISTRICT_OF.get(id, 1))


func is_district_open(id: String) -> bool:
	return district_for(id) <= districts_unlocked


func expand_cost() -> Dictionary:
	match districts_unlocked:
		1:
			return {"wood": 120, "stone": 60, "gold": 40}
		2:
			return {"wood": 220, "stone": 160, "gold": 80}
		3:
			return {"stone": 280, "iron": 80, "gold": 120}
		_:
			return {}


func can_expand_district() -> bool:
	if districts_unlocked >= 4:
		return false
	if building_level("castle") < districts_unlocked:
		return false
	return EconomyMath.can_afford(resources, expand_cost())


func expand_district() -> bool:
	if not can_expand_district():
		return false
	EconomyMath.sub_res(resources, expand_cost())
	districts_unlocked += 1
	resources_changed.emit()
	buildings_changed.emit()
	SaveSystem.save_game()
	return true


func train_cost(unit_id: String, count: int) -> Dictionary:
	var def: Dictionary = Catalog.units.get(unit_id, {})
	var base: Dictionary = def.get("cost", {})
	var out := EconomyMath.empty_res()
	for k in base.keys():
		out[k] = int(base[k]) * count
	return out


func training_missing_requirements(unit_id: String) -> Dictionary:
	var missing := {}
	var definition: Dictionary = Catalog.units.get(unit_id, {})
	var requirements: Dictionary = definition.get("training_requires", {})
	for building_id in requirements:
		var required := int(requirements[building_id])
		if building_level(str(building_id)) < required:
			missing[building_id] = required
	return missing


func start_training(unit_id: String, count: int) -> bool:
	# Never overwrite a completed job that has not yet been processed by tick.
	_resolve_timers(now())
	if count <= 0:
		return false
	if building_level("barracks") <= 0:
		return false
	if not training.is_empty() and float(training.get("finish_at", 0)) > now():
		return false
	if not Catalog.units.has(unit_id):
		return false
	var udef: Dictionary = Catalog.units[unit_id]
	if str(udef.get("role", "")) == "monster":
		return false
	if float(udef.get("train_time", 0.0)) <= 0.0 or (udef.get("cost", {}) as Dictionary).is_empty():
		return false
	if not training_missing_requirements(unit_id).is_empty():
		return false
	var cost := train_cost(unit_id, count)
	if not EconomyMath.can_afford(resources, cost):
		return false
	EconomyMath.sub_res(resources, cost)
	var bonus := 0.05 * float(research_level("train_spd"))
	var secs := EconomyMath.train_seconds(float(Catalog.units[unit_id]["train_time"]), count, bonus)
	training = {"unit": unit_id, "count": count, "finish_at": now() + float(secs)}
	resources_changed.emit()
	army_changed.emit()
	SaveSystem.save_game()
	return true


func start_research(id: String) -> bool:
	# Never overwrite a completed job that has not yet been processed by tick.
	_resolve_timers(now())
	if not Catalog.research.has(id):
		return false
	if building_level("academy") <= 0:
		return false
	if not researching.is_empty() and float(researching.get("finish_at", 0)) > now():
		return false
	var def: Dictionary = Catalog.research.get(id, {})
	var lv := research_level(id)
	if lv >= int(def.get("max_level", 10)):
		return false
	var cost := EconomyMath.scale_cost(def.get("base_cost", {}), lv + 1, 1.5)
	if not EconomyMath.can_afford(resources, cost):
		return false
	EconomyMath.sub_res(resources, cost)
	var secs := EconomyMath.research_seconds(lv + 1, 0.04 * float(research_level("build_spd")))
	researching = {"id": id, "finish_at": now() + float(secs)}
	resources_changed.emit()
	SaveSystem.save_game()
	return true


func army_count(id: String) -> int:
	return int(army.get(id, 0))


func total_army() -> int:
	var n := 0
	for k in army.keys():
		n += int(army[k])
	return n


func unit_stat_bonus(role: String, stat: String) -> float:
	var mul := 1.0
	if stat == "atk":
		if role == "infantry":
			mul += 0.05 * research_level("inf_atk")
		elif role == "archer":
			mul += 0.05 * research_level("arch_atk")
		elif role == "cavalry":
			mul += 0.05 * research_level("cav_atk")
		elif role == "siege":
			mul += 0.05 * research_level("siege_atk")
		mul += 0.02 * building_level("training_grounds")
	elif stat == "hp":
		if role == "infantry":
			mul += 0.04 * research_level("inf_hp")
		elif role == "siege":
			mul += 0.04 * research_level("siege_hp")
		mul += 0.04 * research_level("hp_all")
	elif stat == "def":
		mul += 0.04 * research_level("def_all")
		mul += 0.03 * building_level("walls")
	return mul


func apply_battle_outcome(win: bool, player_losses: Dictionary, stage_id: String, stars: int) -> Dictionary:
	# Compatibility for existing callers. New battle scenes identify their own
	# context explicitly, so an unrelated in-flight march cannot be consumed.
	for m in marches:
		if str(m.get("status", "")) == "in_battle":
			return _apply_battle_outcome(win, player_losses, stage_id, stars, str(m.get("id", "")))
	return _apply_battle_outcome(win, player_losses, stage_id, stars, "")


func apply_campaign_battle_outcome(win: bool, player_losses: Dictionary, stage_id: String, stars: int) -> Dictionary:
	return _apply_battle_outcome(win, player_losses, stage_id, stars, "")


func apply_campaign_battle_outcome_with_heroes(win: bool, player_losses: Dictionary, stage_id: String, stars: int, heroes: Array) -> Dictionary:
	return _apply_battle_outcome(win, player_losses, stage_id, stars, "", heroes)


func apply_march_battle_outcome(win: bool, player_losses: Dictionary, stage_id: String, stars: int, march_id: String) -> Dictionary:
	var march := march_by_id(march_id)
	if march.is_empty() or str(march.get("status", "")) != "in_battle" or str(march.get("stage_id", "")) != stage_id:
		return {}
	var node := world_node(str(march.get("node_id", "")))
	if stage_id == "" and bool(node.get("encounter", false)):
		return _apply_world_encounter(win, player_losses, march_id, node)
	if stage_id == "":
		return {}
	return _apply_battle_outcome(win, player_losses, stage_id, stars, march_id)


func _apply_world_encounter(win: bool, player_losses: Dictionary, march_id: String, node: Dictionary) -> Dictionary:
	var march := march_by_id(march_id)
	var sent: Dictionary = march.get("army", {})
	var applied_losses := {}
	var was_processing := _offline_processing
	_offline_processing = true
	for id in player_losses:
		var lost := clampi(int(player_losses[id]), 0, maxi(0, int(sent.get(id, 0))))
		if lost <= 0:
			continue
		applied_losses[id] = lost
		var hospital_rate := 0.55 if building_level("hospital") > 0 else 0.20
		wounded[id] = int(wounded.get(id, 0)) + int(round(float(lost) * hospital_rate))
	var node_id := str(node.get("id", ""))
	var gained := {}
	if win and now() >= float(world_bounty_next_at.get(node_id, 0.0)):
		gained = (node.get("bounty", {}) as Dictionary).duplicate(true)
		world_bounty_next_at[node_id] = now() + float(node.get("bounty_seconds", 21600.0))
		# A partner's contract requires this real, cooldown-eligible encounter;
		# its bonus is carried home with the same march, not created instantly.
		var partner_id := str(ai_diplomacy.get("partner", ""))
		var partner: Dictionary = AI_PARTNERS.get(partner_id, {})
		if building_level("alliance") > 0 and str(partner.get("target", "")) == node_id:
			gained["gold"] = int(gained.get("gold", 0)) + int(partner.get("contract_gold", 0))
			_change_ai_trust(partner_id, 1)
	if win and str(node.get("kind", "")) == "enemy":
		occupied[node_id] = true
	march["cargo"] = gained.duplicate(true)
	_return_march_by_id(march_id, win, applied_losses)
	army_changed.emit()
	resources_changed.emit()
	marches_changed.emit()
	_offline_processing = was_processing
	SaveSystem.save_game()
	return gained


func _apply_battle_outcome(win: bool, player_losses: Dictionary, stage_id: String, stars: int, march_id: String, campaign_heroes = null) -> Dictionary:
	# Rewards, unlocks, casualties and the return march are one transaction.
	# Signal handlers can synchronously request a save, so prevent a snapshot
	# containing only some of those changes (including when already offline).
	var was_processing := _offline_processing
	_offline_processing = true
	var march_fight := march_id != ""
	var march := march_by_id(march_id) if march_fight else {}
	var sent: Dictionary = march.get("army", {})
	var applied_losses := {}
	for id in player_losses.keys():
		var lost := maxi(0, int(player_losses[id]))
		if march_fight:
			lost = mini(lost, maxi(0, int(sent.get(id, 0))))
		else:
			var have := maxi(0, army_count(id))
			lost = mini(lost, have)
			army[id] = have - lost
		if lost <= 0:
			continue
		applied_losses[id] = lost
		var to_hospital := int(round(float(lost) * 0.55))
		if building_level("hospital") <= 0:
			to_hospital = int(round(float(lost) * 0.2))
		wounded[id] = int(wounded.get(id, 0)) + to_hospital
	var gained := {}
	if win:
		var st: Dictionary = Catalog.stage(stage_id)
		var prev := int(campaign_stars.get(stage_id, 0))
		var first_clear := prev <= 0
		campaign_stars[stage_id] = maxi(prev, stars)
		if first_clear:
			gained = st.get("reward", {}).duplicate()
			for k in gained.keys():
				if k == "xp":
					var participants: Array = (march.get("heroes", []) as Array) if march_fight else (available_selected_heroes() if campaign_heroes == null else campaign_heroes)
					_grant_hero_xp_for(int(gained[k]), participants)
			if not march_fight:
				grant_resources(gained)
			var nxt := Catalog.next_stage(stage_id)
			if nxt != "":
				var order: Array = Catalog.stage_ids_in_order()
				if order.find(nxt) > order.find(unlocked_stage):
					unlocked_stage = nxt
			var uh := str(st.get("unlock_hero", ""))
			if uh != "":
				if not bool(heroes_state.get(uh, {}).get("unlocked", false)):
					heroes_state[uh] = {"unlocked": true, "level": 1, "xp": 0, "gear": {}, "skill_lv": 1}
					gained["hero"] = uh
				if is_active_hero(uh) and not selected_heroes.has(uh) and selected_heroes.size() < 3:
					selected_heroes.append(uh)
			_maybe_drop_item(stars)
			_occupy_stage(stage_id)
		# Cleared camps and monster lairs provide a small repeatable bounty on
		# a per-node cooldown. The first campaign clear keeps its original
		# reward only; bounties are carried home by the actual survivors.
		if march_fight:
			var node_id := str(march.get("node_id", ""))
			var node := world_node(node_id)
			if node.has("bounty"):
				if first_clear:
					world_bounty_next_at[node_id] = now() + float(node.get("bounty_seconds", 21600.0))
				elif now() >= float(world_bounty_next_at.get(node_id, 0.0)):
					gained = (node.get("bounty", {}) as Dictionary).duplicate(true)
					world_bounty_next_at[node_id] = now() + float(node.get("bounty_seconds", 21600.0))
	if march_fight:
		if win:
			occupied[str(march.get("node_id", ""))] = true
		var cargo := {}
		for resource in gained:
			if resources.has(resource):
				cargo[resource] = maxi(0, int(gained[resource]))
		march["cargo"] = cargo
		_return_march_by_id(march_id, win, applied_losses)
	army_changed.emit()
	resources_changed.emit()
	campaign_changed.emit()
	_offline_processing = was_processing
	SaveSystem.save_game()
	return gained


func is_stage_unlocked(id: String) -> bool:
	var order: Array = Catalog.stage_ids_in_order()
	return order.find(id) >= 0 and order.find(id) <= order.find(unlocked_stage)


func campaign_missing_troops(id: String) -> Dictionary:
	var missing := {}
	var stage: Dictionary = Catalog.stages.get(id, {})
	var required: Dictionary = stage.get("player", {})
	for unit in required:
		var shortage := maxi(0, int(required[unit]) - available_army(str(unit)))
		if shortage > 0:
			missing[unit] = shortage
	return missing


func can_launch_campaign(id: String) -> bool:
	return Catalog.stages.has(id) and is_stage_unlocked(id) and campaign_missing_troops(id).is_empty()


func _grant_hero_xp(xp: int) -> void:
	_grant_hero_xp_for(xp, active_selected_heroes())


func _grant_hero_xp_for(xp: int, participants: Array) -> void:
	# The hall improves new experience awards only; existing XP is untouched.
	var awarded := int(floor(float(maxi(xp, 0) * (20 + maxi(building_level("hero_hall"), 0))) / 20.0))
	var rewarded: Array = []
	for hid in participants:
		if rewarded.has(hid) or not heroes_state.has(hid):
			continue
		var hs: Dictionary = heroes_state[hid]
		if not bool(hs.get("unlocked", false)):
			continue
		rewarded.append(hid)
		hs["xp"] = int(hs.get("xp", 0)) + awarded
		while int(hs["xp"]) >= _xp_to_next(int(hs.get("level", 1))):
			hs["xp"] = int(hs["xp"]) - _xp_to_next(int(hs["level"]))
			hs["level"] = int(hs["level"]) + 1
		heroes_state[hid] = hs


func _xp_to_next(level: int) -> int:
	return 80 + level * 40


func _maybe_drop_item(stars: int) -> void:
	if stars < 2:
		return
	var ids := Catalog.equipment.keys()
	if ids.is_empty():
		return
	var pick: String = str(ids[_drop_rng.randi() % ids.size()])
	_add_item(pick, 1)


func _next_uid() -> String:
	item_seq += 1
	return "it%d" % item_seq


func _normalize_inventory() -> void:
	# Older saves can lack item_seq or contain a stale value. Reserve all
	# existing numeric identifiers before creating IDs for legacy stacks, so
	# equipped gear still points at the same item and new items cannot collide.
	for entry in inventory:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var uid := str(entry.get("uid", ""))
		if uid.begins_with("it") and uid.substr(2).is_valid_int():
			item_seq = maxi(item_seq, int(uid.substr(2)))
	var out: Array = []
	for it in inventory:
		if typeof(it) != TYPE_DICTIONARY:
			continue
		if str(it.get("uid", "")) != "":
			if not it.has("def_id"):
				it["def_id"] = str(it.get("id", ""))
			out.append(it)
			continue
		var def_id := str(it.get("def_id", it.get("id", "")))
		var n := int(it.get("count", 1))
		for _i in n:
			out.append({"uid": _next_uid(), "def_id": def_id, "equipped_hero": str(it.get("equipped_hero", ""))})
	inventory = out


func _add_item(id: String, count: int) -> void:
	for _i in count:
		inventory.append({"uid": _next_uid(), "def_id": id, "equipped_hero": ""})


func find_item(uid: String) -> Dictionary:
	for it in inventory:
		if str(it.get("uid", "")) == uid:
			return it
	return {}


func unequip_slot(hero_id: String, slot: String) -> void:
	var hs: Dictionary = heroes_state.get(hero_id, {})
	var gear: Dictionary = hs.get("gear", {})
	var uid := str(gear.get(slot, ""))
	if uid != "":
		var it := find_item(uid)
		if not it.is_empty():
			it["equipped_hero"] = ""
		gear.erase(slot)
		hs["gear"] = gear
		heroes_state[hero_id] = hs


func equip_item(hero_id: String, uid: String, slot: String) -> bool:
	if not bool(heroes_state.get(hero_id, {}).get("unlocked", false)):
		return false
	var it := find_item(uid)
	if it.is_empty():
		return false
	var def: Dictionary = Catalog.equipment.get(str(it.get("def_id", "")), {})
	if str(def.get("slot", "")) != slot:
		return false
	var owner := str(it.get("equipped_hero", ""))
	if owner != "" and owner != hero_id:
		return false
	unequip_slot(hero_id, slot)
	it["equipped_hero"] = hero_id
	var hs: Dictionary = heroes_state[hero_id]
	var gear: Dictionary = hs.get("gear", {})
	gear[slot] = uid
	hs["gear"] = gear
	heroes_state[hero_id] = hs
	SaveSystem.save_game()
	return true


func available_army(id: String) -> int:
	# `army` is already the home garrison (away troops were deducted on march).
	return army_count(id)


func ai_partner_trust(partner_id: String) -> int:
	if not AI_PARTNERS.has(partner_id):
		return 0
	var trust: Dictionary = ai_diplomacy.get("trust", {})
	return clampi(int(trust.get(partner_id, 0)), 0, 6)


func ai_trade_yield(partner_id: String) -> int:
	return AI_TRADE_YIELD + 5 * floori(float(ai_partner_trust(partner_id)) / 2.0)


func ai_support_size(partner_id: String) -> int:
	return 4 + floori(float(ai_partner_trust(partner_id)) / 3.0)


func _change_ai_trust(partner_id: String, amount: int) -> void:
	if not AI_PARTNERS.has(partner_id):
		return
	var trust: Dictionary = ai_diplomacy.get("trust", {})
	trust[partner_id] = clampi(ai_partner_trust(partner_id) + amount, 0, 6)
	ai_diplomacy["trust"] = trust


func establish_ai_pact(partner_id: String) -> bool:
	if building_level("alliance") <= 0 or not AI_PARTNERS.has(partner_id):
		return false
	if str(ai_diplomacy.get("partner", "")) != "" or int(resources.get("gold", 0)) < AI_PACT_COST:
		return false
	resources["gold"] = int(resources["gold"]) - AI_PACT_COST
	ai_diplomacy["partner"] = partner_id
	resources_changed.emit()
	SaveSystem.save_game()
	return true


func end_ai_pact() -> bool:
	if str(ai_diplomacy.get("partner", "")) == "":
		return false
	# The trade cooldown survives leaving and switching partners.
	_change_ai_trust(str(ai_diplomacy.get("partner", "")), -1)
	ai_diplomacy["partner"] = ""
	SaveSystem.save_game()
	return true


func trade_with_ai_pact() -> bool:
	var partner_id := str(ai_diplomacy.get("partner", ""))
	if building_level("alliance") <= 0 or not AI_PARTNERS.has(partner_id) or now() < float(ai_diplomacy.get("next_trade", 0.0)):
		return false
	var partner: Dictionary = AI_PARTNERS[partner_id]
	var give := str(partner["give"])
	var receive := str(partner["receive"])
	var yield_amount := ai_trade_yield(partner_id)
	if int(resources.get(give, 0)) < AI_TRADE_COST:
		return false
	# Never charge a player for goods that do not fit in storage.
	if int(resources.get(receive, 0)) + yield_amount > int(storage_caps().get(receive, 0)):
		return false
	resources[give] = int(resources[give]) - AI_TRADE_COST
	resources[receive] = int(resources[receive]) + yield_amount
	_change_ai_trust(partner_id, 1)
	ai_diplomacy["next_trade"] = now() + AI_TRADE_COOLDOWN
	resources_changed.emit()
	resources_gained.emit({receive: yield_amount}, "ai_trade")
	SaveSystem.save_game()
	return true


func _update_world_raid(t: float) -> void:
	# Raid warning starts only once the player has cleared the first campaign
	# battle and upgraded the castle. No automatic losses during absence.
	if building_level("castle") < 2 or int(campaign_stars.get("c1s1", 0)) <= 0:
		return
	var changed := false
	if world_raid.is_empty() and t >= world_raid_next_at:
		var plan := _WorldRaidRules.plan(building_level("castle"), world_raid_sequence)
		world_raid = {"id": "raid-%d-%d" % [int(t * 1000.0), Time.get_ticks_usec()], "status": "warning", "arrive": t + _WorldRaidRules.WARNING_SECONDS, "kind": plan["kind"], "name_ar": plan["name_ar"], "enemy": plan["enemy"], "reward": plan["reward"]}
		world_raid_sequence += 1
		changed = true
	elif str(world_raid.get("status", "")) == "warning" and t >= float(world_raid.get("arrive", INF)):
		world_raid["status"] = "ready"
		changed = true
	if changed:
		marches_changed.emit()
		SaveSystem.save_game()


func begin_world_raid() -> Dictionary:
	_update_world_raid(now())
	if str(world_raid.get("status", "")) != "ready" or total_army() <= 0:
		return {}
	world_raid["status"] = "in_battle"
	marches_changed.emit()
	SaveSystem.save_game()
	return world_raid.duplicate(true)


func resolve_world_raid(raid_id: String, win: bool, losses: Dictionary) -> Dictionary:
	if raid_id == "" or str(world_raid.get("id", "")) != raid_id or str(world_raid.get("status", "")) != "in_battle":
		return {}
	for id in losses:
		var lost := clampi(int(losses[id]), 0, maxi(0, army_count(str(id))))
		if lost <= 0:
			continue
		army[id] = army_count(str(id)) - lost
		var hospital_rate := 0.55 if building_level("hospital") > 0 else 0.20
		wounded[id] = int(wounded.get(id, 0)) + int(round(float(lost) * hospital_rate))
	# The active AI partner learns from a jointly fought defense. An interrupted
	# raid does not settle and therefore cannot change relations.
	if building_level("alliance") > 0:
		_change_ai_trust(str(ai_diplomacy.get("partner", "")), 1 if win else -1)
	var reward: Dictionary = (world_raid.get("reward", {}) as Dictionary).duplicate(true) if win else {}
	world_raid = {}
	world_raid_next_at = now() + 3600.0
	if not reward.is_empty():
		grant_resources(reward)
	army_changed.emit()
	resources_changed.emit()
	marches_changed.emit()
	SaveSystem.save_game()
	return reward


func has_active_march() -> bool:
	for m in marches:
		var st := str(m.get("status", ""))
		if st in ["marching", "arrived", "in_battle", "gathering", "returning"]:
			return true
	return false


func start_march(node_id: String, composition: Dictionary, heroes: Array) -> String:
	var destination := world_node(node_id)
	if destination.is_empty() or node_id == "home":
		return ""
	var target_stage := str(destination.get("stage", ""))
	if target_stage != "":
		if not Catalog.stages.has(target_stage) or not is_stage_unlocked(target_stage):
			return ""
	elif bool(destination.get("encounter", false)):
		if not is_stage_unlocked(str(destination.get("unlock_stage", ""))):
			return ""
	elif not destination.has("reward"):
		return ""
	if has_active_march():
		return ""
	if composition.is_empty():
		return ""
	for k in composition.keys():
		var unit_id := str(k)
		var amount := int(composition[k])
		if amount <= 0 or not Catalog.units.has(unit_id) or amount > available_army(unit_id):
			return ""
	var unique_heroes: Array = []
	for hid in heroes:
		var hero_id := str(hid)
		if not is_active_hero(hero_id) or not bool(heroes_state.get(hero_id, {}).get("unlocked", false)) or hero_is_away(hero_id) or unique_heroes.has(hero_id) or unique_heroes.size() >= 3:
			return ""
		unique_heroes.append(hero_id)
	for k in composition.keys():
		var n := int(composition[k])
		army[k] = army_count(str(k)) - n
		army_away[k] = int(army_away.get(k, 0)) + n
	var dest := Vector2.ZERO
	var home := Vector2.ZERO
	var stage_id := ""
	for node in Catalog.world_nodes:
		if str(node["id"]) == "home":
			home = node["pos"]
		if str(node["id"]) == node_id:
			dest = node["pos"]
			stage_id = str(node.get("stage", ""))
	var dist := home.distance_to(dest)
	var bonus := 0.05 * float(research_level("march_spd")) + 0.04 * float(building_level("watchtower"))
	var secs := maxf(8.0, dist * 1.15 / maxf(0.35, 1.0 + bonus))
	var mid := "m%d-%d" % [int(now() * 1000.0), Time.get_ticks_usec()]
	marches.append({
		"id": mid,
		"node_id": node_id,
		"stage_id": stage_id,
		"army": composition.duplicate(),
		"heroes": unique_heroes,
		"depart": now(),
		"arrive": now() + secs,
		"status": "marching",
	})
	army_changed.emit()
	marches_changed.emit()
	SaveSystem.save_game()
	return mid


func _tick_marches(t: float) -> void:
	var changed := false
	var home_changed := false
	var delivered := {}
	var gathering_delivered := {}
	var remaining: Array = []
	for m in marches:
		var status := str(m.get("status", ""))
		if status == "marching" and t >= float(m.get("arrive", INF)):
			m["status"] = "arrived"
			status = "arrived"
			changed = true
		if status == "gathering" and t >= float(m.get("gather_finish", INF)):
			m["status"] = "returning"
			status = "returning"
			changed = true
		if status == "returning" and t >= float(m.get("return_arrive", INF)):
			var sent: Dictionary = m.get("army", {})
			for id in sent:
				var count := maxi(0, int(sent[id]))
				army_away[id] = maxi(0, int(army_away.get(id, 0)) - count)
				army[id] = army_count(str(id)) + count
			var caps := storage_caps()
			var cargo: Dictionary = m.get("cargo", {})
			for resource in cargo:
				if not resources.has(resource) or not caps.has(resource):
					continue
				var amount := mini(maxi(0, int(cargo[resource])), maxi(0, int(caps[resource]) - int(resources[resource])))
				resources[resource] = int(resources[resource]) + amount
				if amount > 0:
					delivered[resource] = int(delivered.get(resource, 0)) + amount
					var reason := str(m.get("return_reason", ""))
					# Version-five saves created before return_reason was introduced
					# identify collection missions by their resource-only node.
					if reason == "":
						var destination := world_node(str(m.get("node_id", "")))
						reason = "gather" if str(destination.get("kind", "")) == "resource" else "battle"
					if reason == "gather":
						gathering_delivered[resource] = int(gathering_delivered.get(resource, 0)) + amount
			home_changed = true
			changed = true
			continue
		remaining.append(m)
	if not changed:
		return
	# Delivery signals can synchronously save. Defer snapshots until both
	# cargo and its world/daily quest rewards have been applied, including
	# when this method is called directly from recall rather than tick().
	var was_processing := _offline_processing
	_offline_processing = true
	marches = remaining
	# Publish only after both the march and its cargo/garrison are committed.
	if home_changed:
		army_changed.emit()
		resources_changed.emit()
		if not gathering_delivered.is_empty():
			resources_gained.emit(gathering_delivered, "gather")
		var battle_delivered := delivered.duplicate()
		for resource in gathering_delivered:
			battle_delivered[resource] = int(battle_delivered.get(resource, 0)) - int(gathering_delivered[resource])
			if int(battle_delivered[resource]) <= 0:
				battle_delivered.erase(resource)
		if not battle_delivered.is_empty():
			resources_gained.emit(battle_delivered, "battle")
		if not gathering_delivered.is_empty() and QuestManager:
			QuestManager.notify_gather(gathering_delivered)
	marches_changed.emit()
	_offline_processing = was_processing
	SaveSystem.save_game()


func recall_march(mid: String) -> bool:
	# Resolve any already-due collection first: completed cargo goes home and
	# cannot be cancelled into a second copy of the resource stock.
	_tick_marches(now())
	var m := march_by_id(mid)
	if m.is_empty():
		return false
	var status := str(m.get("status", ""))
	if status not in ["marching", "arrived", "gathering"]:
		return false
	if status == "gathering":
		var node_id := str(m.get("node_id", ""))
		var remaining := resource_node_stock(node_id)
		var cargo: Dictionary = m.get("cargo", {})
		var limits: Dictionary = world_node(node_id).get("reward", {})
		for resource in cargo:
			if limits.has(resource):
				remaining[resource] = mini(int(limits[resource]), maxi(0, int(remaining.get(resource, 0))) + maxi(0, int(cargo[resource])))
		world_resource_stock[node_id] = {"remaining": remaining, "refresh_at": 0.0}
	m["cargo"] = {}
	m["return_reason"] = "recall"
	var depart := float(m.get("depart", now()))
	var arrive := float(m.get("arrive", depart + 8.0))
	var duration := maxf(1.0, arrive - depart)
	var distance_fraction := clampf((now() - depart) / duration, 0.0, 1.0) if status == "marching" else 1.0
	m["status"] = "returning"
	m["return_from"] = distance_fraction
	m["return_depart"] = now()
	m["return_arrive"] = now() + maxf(1.0, duration * distance_fraction)
	marches_changed.emit()
	SaveSystem.save_game()
	return true


func begin_march_battle(mid: String) -> Dictionary:
	for m in marches:
		if str(m.get("id", "")) == mid and str(m.get("status", "")) == "arrived":
			var stage := str(m.get("stage_id", ""))
			var node := world_node(str(m.get("node_id", "")))
			if stage == "":
				if not bool(node.get("encounter", false)) or not is_stage_unlocked(str(node.get("unlock_stage", ""))):
					return {}
			elif not Catalog.stages.has(stage) or not is_stage_unlocked(stage):
				return {}
			m["status"] = "in_battle"
			SaveSystem.save_game()
			return m
	return {}


func _occupy_stage(stage_id: String) -> void:
	for node in Catalog.world_nodes:
		if str(node.get("stage", "")) == stage_id:
			occupied[str(node["id"])] = true


func _return_march_if_any(win: bool, losses: Dictionary) -> void:
	# Legacy gathering path. Explicit battle outcomes call the ID-specific path.
	for m in marches:
		if str(m.get("status", "")) == "in_battle":
			_return_march_by_id(str(m.get("id", "")), win, losses)
			return


func _return_march_by_id(march_id: String, _win: bool, losses: Dictionary) -> void:
	var out: Array = []
	for m in marches:
		if str(m.get("status", "")) != "in_battle" or str(m.get("id", "")) != march_id:
			out.append(m)
			continue
		var sent: Dictionary = m.get("army", {})
		var survivors := {}
		var count_survivors := 0
		for k in sent.keys():
			var n := maxi(0, int(sent[k]))
			var lost := clampi(int(losses.get(k, 0)), 0, n)
			var back := n - lost
			army_away[k] = maxi(0, int(army_away.get(k, 0)) - lost)
			if back > 0:
				survivors[k] = back
				count_survivors += back
		# An entirely destroyed force without heroes has nobody left to return.
		if count_survivors == 0 and (m.get("heroes", []) as Array).is_empty():
			continue
		var travel := maxf(8.0, float(m.get("arrive", now())) - float(m.get("depart", now())))
		m["army"] = survivors
		m["status"] = "returning"
		m["return_reason"] = "battle"
		m["return_from"] = 1.0
		m["return_depart"] = now()
		m["return_arrive"] = now() + travel
		if not m.has("cargo"):
			m["cargo"] = {}
		out.append(m)
	marches = out
	marches_changed.emit()


func craft_item(def_id: String) -> bool:
	if building_level("workshop") <= 0:
		return false
	var def: Dictionary = Catalog.equipment.get(def_id, {})
	if def.is_empty():
		return false
	var cost: Dictionary = EconomyMath.clone_res(def.get("craft", {}))
	if cost.is_empty() or not EconomyMath.can_afford(resources, cost):
		return false
	EconomyMath.sub_res(resources, cost)
	_add_item(def_id, 1)
	resources_changed.emit()
	SaveSystem.save_game()
	return true


func wounded_total() -> int:
	var n := 0
	for k in wounded.keys():
		n += int(wounded[k])
	return n


func heal_cost_now() -> Dictionary:
	var n := wounded_total()
	var out := EconomyMath.empty_res()
	out["food"] = n * 6
	out["gold"] = n * 4
	return out


func heal_all_now() -> bool:
	if building_level("hospital") <= 0:
		return false
	var n := wounded_total()
	if n <= 0:
		return false
	var cost := heal_cost_now()
	if not EconomyMath.can_afford(resources, cost):
		return false
	EconomyMath.sub_res(resources, cost)
	for id in wounded.keys():
		army[id] = army_count(str(id)) + int(wounded[id])
	wounded = {}
	heal_frac = 0.0
	resources_changed.emit()
	army_changed.emit()
	SaveSystem.save_game()
	return true


func world_node(id: String) -> Dictionary:
	for node in Catalog.world_nodes:
		if str(node.get("id", "")) == id:
			return node
	return {}


func resource_node_stock(node_id: String) -> Dictionary:
	var node := world_node(node_id)
	if node.is_empty() or not node.has("reward") or str(node.get("stage", "")) != "":
		return {}
	var stock: Dictionary = world_resource_stock.get(node_id, {})
	if stock.is_empty() or (float(stock.get("refresh_at", 0.0)) > 0.0 and now() >= float(stock["refresh_at"])):
		stock = {"remaining": (node.get("reward", {}) as Dictionary).duplicate(true), "refresh_at": 0.0}
		world_resource_stock[node_id] = stock
	return (stock.get("remaining", {}) as Dictionary).duplicate(true)


func gather_arrived(mid: String) -> Dictionary:
	# Reserve finite stock and start a timed collection. The return value is the
	# planned cargo, not an immediate resource grant; it arrives with the army.
	var m := march_by_id(mid)
	if m.is_empty() or str(m.get("status", "")) != "arrived":
		return {}
	var node_id := str(m.get("node_id", ""))
	var stock := resource_node_stock(node_id)
	var troops := 0
	for id in (m.get("army", {}) as Dictionary):
		troops += maxi(0, int(m["army"][id]))
	var capacity := troops * 20
	var cargo := {}
	var collected := 0
	var keys: Array = stock.keys()
	keys.sort()
	for resource in keys:
		if capacity <= 0 or not resources.has(resource):
			continue
		var amount := mini(capacity, maxi(0, int(stock[resource])))
		if amount > 0:
			cargo[resource] = amount
			stock[resource] = int(stock[resource]) - amount
			capacity -= amount
			collected += amount
	if cargo.is_empty():
		return {}
	var remaining_total := 0
	for resource in stock:
		remaining_total += maxi(0, int(stock[resource]))
	world_resource_stock[node_id] = {"remaining": stock, "refresh_at": now() + 1800.0 if remaining_total <= 0 else 0.0}
	var finish := now() + maxf(10.0, 12.0 + float(collected) / maxf(1.0, float(troops)) * 0.5)
	var travel := maxf(8.0, float(m.get("arrive", now())) - float(m.get("depart", now())))
	m["status"] = "gathering"
	m["return_reason"] = "gather"
	m["cargo"] = cargo
	m["gather_finish"] = finish
	m["return_depart"] = finish
	m["return_arrive"] = finish + travel
	marches_changed.emit()
	SaveSystem.save_game()
	return cargo.duplicate(true)


func march_by_id(mid: String) -> Dictionary:
	for m in marches:
		if str(m.get("id", "")) == mid:
			return m
	return {}


func active_march_for_node(node_id: String) -> Dictionary:
	for m in marches:
		if str(m.get("node_id", "")) == node_id:
			return m
	return {}


func unlocked_hero_ids() -> Array:
	var out: Array = []
	for k in heroes_state.keys():
		if bool(heroes_state[k].get("unlocked", false)):
			out.append(k)
	return out


func is_active_hero(hero_id: String) -> bool:
	return Catalog.heroes.has(hero_id)


func selectable_hero_ids() -> Array:
	var out: Array = []
	for hid in Catalog.heroes.keys():
		if bool(heroes_state.get(hid, {}).get("unlocked", false)):
			out.append(str(hid))
	return out


func active_selected_heroes() -> Array:
	var out: Array = []
	for hid in selected_heroes:
		var id := str(hid)
		if is_active_hero(id) and bool(heroes_state.get(id, {}).get("unlocked", false)) and not out.has(id):
			out.append(id)
		if out.size() >= 3:
			break
	if out.is_empty() and bool(heroes_state.get("malik", {}).get("unlocked", true)):
		out.append("malik")
	return out


func hero_is_away(hero_id: String) -> bool:
	for march in marches:
		if str(march.get("status", "")) in ["marching", "arrived", "in_battle", "gathering", "returning"] and (march.get("heroes", []) as Array).has(hero_id):
			return true
	return false


func available_selected_heroes() -> Array:
	var result: Array = []
	for hero_id in active_selected_heroes():
		if not hero_is_away(str(hero_id)):
			result.append(hero_id)
	return result


func hero_level(id: String) -> int:
	return int(heroes_state.get(id, {}).get("level", 1))


func quality() -> String:
	return str(settings.get("quality", "med"))


func _normalize_heroes() -> void:
	for hid in heroes_state.keys():
		var hs: Dictionary = heroes_state[hid]
		if not hs.has("skill_lv"):
			hs["skill_lv"] = 1
		if not hs.has("gear"):
			hs["gear"] = {}
		heroes_state[hid] = hs
	# Retain unlocked heroes from older saves, but never allow duplicates,
	# unknown/locked IDs or a formation larger than the UI's three-hero limit.
	selected_heroes = active_selected_heroes()


func hero_skill_level(hero_id: String) -> int:
	return int(heroes_state.get(hero_id, {}).get("skill_lv", 1))


func upgrade_hero_skill(hero_id: String) -> bool:
	if not bool(heroes_state.get(hero_id, {}).get("unlocked", false)):
		return false
	var lv := hero_skill_level(hero_id)
	if lv >= 5:
		return false
	var cost := EconomyMath.empty_res()
	cost["gold"] = 40 + lv * 35
	cost["food"] = 20 + lv * 10
	if not EconomyMath.can_afford(resources, cost):
		return false
	EconomyMath.sub_res(resources, cost)
	heroes_state[hero_id]["skill_lv"] = lv + 1
	resources_changed.emit()
	SaveSystem.save_game()
	return true

```

---

## `scripts/autoload/QuestManager.gd` — المراحل: E

```gdscript
extends Node

signal quests_changed

# Counters for the active-play dailies ("gather X by hand", "plant and harvest",
# "arrange a building"). They live for one day and only feed the claim checks;
# what is claimed is persisted in GameState.daily_claimed.
var _progress: Dictionary = {}
var _progress_day := ""


func _ready() -> void:
	pass


func snapshot_day() -> String:
	var t := Time.get_datetime_dict_from_system()
	return "%04d-%02d-%02d" % [int(t.get("year", 0)), int(t.get("month", 0)), int(t.get("day", 0))]


func _counters() -> Dictionary:
	var today := snapshot_day()
	if _progress_day != today:
		_progress_day = today
		_progress.clear()
	return _progress


func _bump(event: String, amount: int) -> int:
	var counters := _counters()
	counters[event] = int(counters.get(event, 0)) + amount
	return int(counters[event])


func progress_of(event: String) -> int:
	return int(_counters().get(event, 0))


func _roll_daily_if_needed() -> void:
	var today := snapshot_day()
	if GameState.resources.is_empty():
		return
	if str(GameState.daily_day) != today:
		GameState.daily_day = today
		GameState.daily_claimed = {}
		if not GameState.buildings.is_empty():
			SaveSystem.save_game()
		quests_changed.emit()


func is_claimed(id: String) -> bool:
	return bool(GameState.quest_claimed.get(id, false))


func is_daily_claimed(id: String) -> bool:
	_roll_daily_if_needed()
	return bool(GameState.daily_claimed.get(id, false))


func _grant(reward: Dictionary) -> void:
	for k in reward.keys():
		if k == "xp":
			GameState._grant_hero_xp(int(reward[k]))
	GameState.grant_resources(reward)


func _try_claim(list: Array, id_key: String, claimed: Dictionary, ev: String, payload: Dictionary) -> void:
	for q in list:
		var qid := str(q.get("id", ""))
		if qid == "" or bool(claimed.get(qid, false)):
			continue
		if str(q.get("event", "")) != ev:
			continue
		if ev == "level_ready":
			var target := str(q.get("target", ""))
			if target != "" and GameState.building_level(target) < int(q.get("min_level", 1)):
				continue
			if target == "" and payload.is_empty():
				continue
		var need := int(q.get("need", 0))
		if need > 0 and int(payload.get("count", 0)) < need:
			continue
		if ev == "battle_win":
			var st := str(q.get("stage", ""))
			if st != "" and st != str(payload.get("stage", "")):
				continue
			if st == "" and not bool(payload.get("win", false)):
				continue
		_grant(q.get("reward", {}))
		claimed[qid] = true
		quests_changed.emit()
		SaveSystem.save_game()


func notify_buildings() -> void:
	_roll_daily_if_needed()
	_try_claim(ProgressRules.QUESTS, "id", GameState.quest_claimed, "level_ready", {})
	_try_claim(ProgressRules.DAILY, "id", GameState.daily_claimed, "level_ready", {"any": true})


func notify_train(_unit_id: String) -> void:
	_roll_daily_if_needed()
	_try_claim(ProgressRules.QUESTS, "id", GameState.quest_claimed, "train", {})
	_try_claim(ProgressRules.DAILY, "id", GameState.daily_claimed, "train", {})


func notify_battle(win: bool, stage_id: String) -> void:
	if not win:
		return
	_roll_daily_if_needed()
	_try_claim(ProgressRules.QUESTS, "id", GameState.quest_claimed, "battle_win", {"stage": stage_id, "win": true})
	_try_claim(ProgressRules.DAILY, "id", GameState.daily_claimed, "battle_win", {"stage": stage_id, "win": true})


func notify_gather(delivered: Dictionary) -> void:
	var total := 0
	for resource in delivered:
		total += maxi(0, int(delivered[resource]))
	if total <= 0:
		return
	_roll_daily_if_needed()
	_try_claim(ProgressRules.QUESTS, "id", GameState.quest_claimed, "gather", {})
	_try_claim(ProgressRules.DAILY, "id", GameState.daily_claimed, "gather", {})


func notify_manual_gather(amount: int) -> void:
	if amount <= 0:
		return
	_roll_daily_if_needed()
	var total := _bump("manual_gather", amount)
	var payload := {"count": total}
	# The world-gather quests keep their own event; kingdom gathering never
	# completes a world map mission.
	_try_claim(ProgressRules.QUESTS, "id", GameState.quest_claimed, "manual_gather", payload)
	_try_claim(ProgressRules.DAILY, "id", GameState.daily_claimed, "manual_gather", payload)


func notify_harvest() -> void:
	_roll_daily_if_needed()
	var total := _bump("harvest", 1)
	_try_claim(ProgressRules.DAILY, "id", GameState.daily_claimed, "harvest", {"count": total})


func notify_build_move() -> void:
	_roll_daily_if_needed()
	var total := _bump("build_move", 1)
	_try_claim(ProgressRules.DAILY, "id", GameState.daily_claimed, "build_move", {"count": total})


func notify_research() -> void:
	_roll_daily_if_needed()
	_try_claim(ProgressRules.QUESTS, "id", GameState.quest_claimed, "research", {})
	_try_claim(ProgressRules.DAILY, "id", GameState.daily_claimed, "research", {})

```

---

## `scripts/autoload/SaveSystem.gd` — المراحل: D

```gdscript
extends Node

const PATH := "user://malek_wars_save.json"
const PATH_TMP := "user://malek_wars_save.tmp"
const PATH_BAK := "user://malek_wars_save.bak"
var _autosave_acc := 0.0
# Non-empty only when loading would destroy unreadable or newer progress.
var load_error := ""


func _process(delta: float) -> void:
	if load_error != "":
		return
	GameState.tick(delta)
	_autosave_acc += delta
	if _autosave_acc >= 30.0:
		_autosave_acc = 0.0
		save_game()


func load_game() -> void:
	load_error = ""
	var data: Variant = _read_json(PATH)
	var recovered_from_backup := false
	# A newer release may legitimately have a schema this build cannot parse.
	# Detect its version before structural validation or backup recovery could
	# replace the newer primary with an older (but otherwise valid) backup.
	if _is_newer_save(data):
		_block_newer_save()
		return
	if not _is_loadable_data(data):
		data = _read_json(PATH_BAK)
		if _is_newer_save(data):
			_block_newer_save()
			return
		if _is_loadable_data(data):
			recovered_from_backup = true
			push_warning("ملف الحفظ الأساسي غير صالح؛ جارٍ الاستعادة من النسخة الاحتياطية.")
		else:
			if FileAccess.file_exists(PATH) or FileAccess.file_exists(PATH_BAK):
				load_error = "تعذر قراءة الحفظ والنسخة الاحتياطية. حُفظت الملفات دون تغيير؛ استعد نسخة سليمة ثم أعد تشغيل اللعبة."
				push_warning(load_error)
				return
			GameState.reset_new_game()
			save_game()
			return
	GameState.apply_save(data)
	GameState.apply_offline_progress()
	if recovered_from_backup and FileAccess.file_exists(PATH):
		var remove_error := DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
		if remove_error != OK:
			push_warning("تعذر إزالة ملف الحفظ التالف قبل الاستعادة (رمز الخطأ %d)." % remove_error)
	save_game()


func _is_newer_save(data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var version: Variant = data.get("version", 1)
	return typeof(version) in [TYPE_INT, TYPE_FLOAT] and float(version) > float(GameState.SAVE_VERSION)


func _block_newer_save() -> void:
	load_error = "هذا الحفظ من إصدار أحدث. لم تُغيّر ملفاته؛ حدّث اللعبة قبل المتابعة."
	push_warning(load_error)


func _read_json(p: String) -> Variant:
	if not FileAccess.file_exists(p):
		return null
	# JSON.parse_string() logs malformed user data as an engine ERROR even when
	# corruption is expected and handled. Use the parser API so invalid saves
	# return null quietly and can fall back to the verified backup.
	var parser := JSON.new()
	var parse_error := parser.parse(FileAccess.get_file_as_string(p))
	if parse_error != OK:
		return null
	return parser.data


func _is_loadable_data(data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	# Older saves can omit fields, but present collections must have the types
	# expected by apply_save. A syntactically valid JSON object can still be
	# damaged; reject it before replacing a known-good backup.
	for key in ["resources", "buildings", "army", "wounded", "training", "heroes_state", "research_lv", "researching", "campaign_stars", "occupied", "army_away", "settings", "prod_frac", "quest_claimed", "daily_claimed", "world_resource_stock", "world_bounty_next_at", "ai_diplomacy", "world_raid", "building_layout"]:
		if data.has(key) and typeof(data[key]) != TYPE_DICTIONARY:
			return false
	for key in ["selected_heroes", "inventory", "marches"]:
		if data.has(key) and typeof(data[key]) != TYPE_ARRAY:
			return false
	for key in ["buildings", "heroes_state"]:
		for id in data.get(key, {}):
			if typeof(data[key][id]) != TYPE_DICTIONARY:
				return false
	# A moved building is a plain {"x", "z"} pair; anything else is corruption.
	for id in data.get("building_layout", {}):
		var placed: Variant = data["building_layout"][id]
		if typeof(placed) != TYPE_DICTIONARY:
			return false
		for axis in ["x", "z"]:
			if placed.has(axis) and typeof(placed[axis]) not in [TYPE_INT, TYPE_FLOAT]:
				return false
	for id in data.get("heroes_state", {}):
		var hero: Dictionary = data["heroes_state"][id]
		if hero.has("gear") and typeof(hero["gear"]) != TYPE_DICTIONARY:
			return false
	if data.has("world_raid_next_at") and typeof(data["world_raid_next_at"]) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	if data.has("world_raid_sequence") and (typeof(data["world_raid_sequence"]) not in [TYPE_INT, TYPE_FLOAT] or float(data["world_raid_sequence"]) < 0.0 or float(data["world_raid_sequence"]) != floor(float(data["world_raid_sequence"]))):
		return false
	for deadline in data.get("world_bounty_next_at", {}).values():
		if typeof(deadline) not in [TYPE_INT, TYPE_FLOAT] or float(deadline) < 0.0:
			return false
	var raid: Dictionary = data.get("world_raid", {})
	for key in ["enemy", "reward"]:
		if raid.has(key) and typeof(raid[key]) != TYPE_DICTIONARY:
			return false
	for key in ["arrive"]:
		if raid.has(key) and typeof(raid[key]) not in [TYPE_INT, TYPE_FLOAT]:
			return false
	var diplomacy: Dictionary = data.get("ai_diplomacy", {})
	if diplomacy.has("partner") and typeof(diplomacy["partner"]) != TYPE_STRING:
		return false
	if diplomacy.has("next_trade") and typeof(diplomacy["next_trade"]) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	if diplomacy.has("trust"):
		if typeof(diplomacy["trust"]) != TYPE_DICTIONARY:
			return false
		for value in diplomacy["trust"].values():
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or float(value) < 0.0 or float(value) > 6.0:
				return false
	for stock in data.get("world_resource_stock", {}).values():
		if typeof(stock) != TYPE_DICTIONARY or (stock.has("remaining") and typeof(stock["remaining"]) != TYPE_DICTIONARY):
			return false
	for march in data.get("marches", []):
		if typeof(march) != TYPE_DICTIONARY:
			return false
		for key in ["army", "cargo"]:
			if march.has(key) and typeof(march[key]) != TYPE_DICTIONARY:
				return false
		if march.has("heroes") and typeof(march["heroes"]) != TYPE_ARRAY:
			return false
		var status := str(march.get("status", ""))
		if status in ["gathering", "returning"]:
			if not march.has("cargo") or typeof(march["cargo"]) != TYPE_DICTIONARY:
				return false
			for key in ["return_depart", "return_arrive"]:
				if not march.has(key) or typeof(march[key]) not in [TYPE_INT, TYPE_FLOAT]:
					return false
			if status == "gathering" and (not march.has("gather_finish") or typeof(march["gather_finish"]) not in [TYPE_INT, TYPE_FLOAT]):
				return false
	return true


func _is_valid_save_file(p: String) -> bool:
	return _is_loadable_data(_read_json(p))


func _remove_if_exists(p: String) -> bool:
	if not FileAccess.file_exists(p):
		return true
	var err := DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	if err != OK:
		push_warning("تعذر حذف الملف %s (رمز الخطأ %d)." % [p, err])
		return false
	return true


func save_game() -> void:
	# load_game saves once offline progress and its signals are fully applied.
	# A quest/tutorial callback must not write a partially processed window.
	if load_error != "" or GameState._offline_processing:
		return
	GameState.last_tick_unix = GameState.now()
	GameState.settings["lang"] = "ar"
	var txt := JSON.stringify(GameState.to_save())
	var f := FileAccess.open(PATH_TMP, FileAccess.WRITE)
	if f == null:
		push_warning("تعذر فتح ملف الحفظ المؤقت: %s" % FileAccess.get_open_error())
		return
	f.store_string(txt)
	f.flush()
	var write_error := f.get_error()
	f.close()
	if write_error != OK:
		push_warning("فشلت كتابة ملف الحفظ المؤقت (رمز الخطأ %d)." % write_error)
		_remove_if_exists(PATH_TMP)
		return
	if not _is_valid_save_file(PATH_TMP):
		push_warning("ملف الحفظ المؤقت غير مكتمل أو غير صالح؛ تم إلغاء الاستبدال.")
		_remove_if_exists(PATH_TMP)
		return

	# Never replace a known-good backup with a corrupt primary save during recovery.
	if _is_valid_save_file(PATH):
		if not _remove_if_exists(PATH_BAK):
			push_warning("تعذر تجهيز النسخة الاحتياطية؛ تم الاحتفاظ بالحفظ الحالي.")
			_remove_if_exists(PATH_TMP)
			return
		var copy_error := DirAccess.copy_absolute(
			ProjectSettings.globalize_path(PATH),
			ProjectSettings.globalize_path(PATH_BAK)
		)
		if copy_error != OK or not _is_valid_save_file(PATH_BAK):
			push_warning("تعذر تأمين نسخة احتياطية صالحة؛ تم الاحتفاظ بالحفظ الحالي.")
			_remove_if_exists(PATH_TMP)
			return

	# The previous primary is now safely backed up (when valid), so remove it
	# before renaming. This avoids platform-specific rename-over-existing failures.
	if FileAccess.file_exists(PATH):
		var remove_primary_error := DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
		if remove_primary_error != OK:
			push_warning("تعذر استبدال ملف الحفظ الحالي (رمز الخطأ %d)." % remove_primary_error)
			_remove_if_exists(PATH_TMP)
			return

	var rename_error := DirAccess.rename_absolute(
		ProjectSettings.globalize_path(PATH_TMP),
		ProjectSettings.globalize_path(PATH)
	)
	if rename_error != OK:
		push_warning("تعذر اعتماد ملف الحفظ الجديد (رمز الخطأ %d)." % rename_error)
		_remove_if_exists(PATH_TMP)
		if not FileAccess.file_exists(PATH) and _is_valid_save_file(PATH_BAK):
			var restore_error := DirAccess.copy_absolute(
				ProjectSettings.globalize_path(PATH_BAK),
				ProjectSettings.globalize_path(PATH)
			)
			if restore_error != OK:
				push_error("تعذرت استعادة ملف الحفظ الاحتياطي (رمز الخطأ %d)." % restore_error)
		return
	if not _is_valid_save_file(PATH):
		push_error("فشل التحقق من ملف الحفظ بعد الاستبدال.")
		if _is_valid_save_file(PATH_BAK):
			_remove_if_exists(PATH)
			var restore_error := DirAccess.copy_absolute(
				ProjectSettings.globalize_path(PATH_BAK),
				ProjectSettings.globalize_path(PATH)
			)
			if restore_error != OK:
				push_error("تعذرت استعادة النسخة الاحتياطية بعد فشل التحقق (رمز الخطأ %d)." % restore_error)


func wipe() -> void:
	# Remove every generation so an old backup cannot silently resurrect wiped progress.
	var removed := _remove_if_exists(PATH)
	removed = _remove_if_exists(PATH_TMP) and removed
	removed = _remove_if_exists(PATH_BAK) and removed
	if not removed:
		push_error("تعذر مسح جميع ملفات الحفظ؛ أُلغي إنشاء حفظ جديد لتجنب استعادة بيانات قديمة.")
		return
	load_error = ""
	GameState.reset_new_game()
	save_game()

```

---

## `scripts/autoload/TutorialDirector.gd` — المراحل: A

```gdscript
extends Node

signal step_changed

var hud: CanvasLayer
var arrow: Control
var panel: PanelContainer
var text_lbl: Label
var kingdom: Node
var hand: Node3D


func _ready() -> void:
	if GameState:
		if not GameState.buildings_changed.is_connected(_on_buildings):
			GameState.buildings_changed.connect(_on_buildings)
		if not GameState.army_changed.is_connected(_on_army):
			GameState.army_changed.connect(_on_army)
		if not GameState.campaign_changed.is_connected(_on_campaign):
			GameState.campaign_changed.connect(_on_campaign)


func is_active() -> bool:
	return not GameState.tutorial_done and GameState.tutorial_step < ProgressRules.step_count()


func current() -> Dictionary:
	return ProgressRules.step_at(GameState.tutorial_step)


func attach_kingdom(k: Node, host: CanvasLayer) -> void:
	kingdom = k
	_ensure_hud(host)
	_sync_satisfied()
	_refresh()


func allow_building(id: String) -> bool:
	if not is_active():
		return true
	var st := current()
	if str(st.get("id", "")) in ["upgrade_castle", "expand_academy_district"] and id in ["castle", "farm", "lumber", "quarry", "iron_mine", "gold_mine"]:
		return true
	var target := str(st.get("target", ""))
	if target == "":
		return true
	return id == target


func allow_free_move() -> bool:
	# Walking the king around never blocks a tutorial step. Only the opening
	# "tap the castle" beat keeps him in place, because the arrow points at it.
	if not is_active():
		return true
	return str(current().get("id", "")) != "tap_castle"


func allow_tab(id: String) -> bool:
	if not is_active():
		return true
	if id == "kingdom":
		return true
	var st := current()
	# The player may return from a defeat (or leave the campaign screen)
	# before this step completes. Allow rebuilding and retrying the army.
	if str(st.get("id", "")) == "win_first" and id in ["army", "campaign"]:
		return true
	var tab := str(st.get("tab", ""))
	if tab == "":
		return false
	return id == tab


func notify_opened(building_id: String) -> void:
	_try_event("open_building", {"target": building_id})


func notify_tab(tab_id: String) -> void:
	_try_event("tab", {"tab": tab_id})


func notify_trained(unit_id: String) -> void:
	_try_event("train", {"unit": unit_id})
	if QuestManager:
		QuestManager.notify_train(unit_id)


func notify_research() -> void:
	_try_event("research", {})
	if QuestManager:
		QuestManager.notify_research()


func notify_equip() -> void:
	_try_event("equip", {})


func notify_battle(win: bool, stage_id: String) -> void:
	if win:
		_try_event("battle_win", {"stage": stage_id})
	if QuestManager:
		QuestManager.notify_battle(win, stage_id)


func skip() -> void:
	AudioManager.play_click()
	# Grant one production farm and minimum supplies, not a garrison or other buildings.
	GameState.tutorial_done = true
	GameState.tutorial_step = ProgressRules.step_count()
	if GameState.building_level("farm") <= 0:
		GameState.buildings["farm"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	var minimums := {"food": 500, "wood": 500, "stone": 300, "gold": 200}
	for resource in minimums:
		GameState.resources[resource] = maxi(int(GameState.resources.get(resource, 0)), int(minimums[resource]))
	GameState.buildings_changed.emit()
	GameState.army_changed.emit()
	GameState.resources_changed.emit()
	SaveSystem.save_game()
	UnlockManager.refresh()
	_refresh()
	step_changed.emit()


func _on_buildings() -> void:
	_sync_satisfied()
	if QuestManager:
		QuestManager.notify_buildings()


func _on_army() -> void:
	_sync_satisfied()


func _on_campaign() -> void:
	_sync_satisfied()


func _sync_satisfied() -> void:
	_ensure_tutorial_equipment()
	var guard := 0
	while is_active() and _satisfied(current()) and guard < 20:
		guard += 1
		_advance()


func _satisfied(st: Dictionary) -> bool:
	if st.is_empty():
		return false
	var ev := str(st.get("event", ""))
	match ev:
		"army_ready":
			return GameState.army_count(str(st.get("unit", ""))) >= int(st.get("min_count", 1))
		"district_ready":
			return GameState.districts_unlocked >= int(st.get("min_district", 1))
		"level_ready":
			return GameState.building_level(str(st.get("target", ""))) >= int(st.get("min_level", 1))
		"battle_win":
			return int(GameState.campaign_stars.get(str(st.get("stage", "")), 0)) >= 1
		"equip":
			for hid in GameState.heroes_state.keys():
				var gear: Dictionary = GameState.heroes_state[hid].get("gear", {})
				if not gear.is_empty():
					return true
			return false
		"train":
			return GameState.army_count("swordsman") > 4 or (not GameState.training.is_empty())
		"research":
			return GameState.research_level("food_prod") > 0 or not GameState.researching.is_empty()
		_:
			return false


func _try_event(ev: String, payload: Dictionary) -> void:
	if not is_active():
		return
	var st := current()
	if str(st.get("event", "")) != ev:
		return
	if ev == "open_building" and str(st.get("target", "")) != str(payload.get("target", "")):
		return
	if ev == "tab" and str(st.get("tab", "")) != str(payload.get("tab", "")):
		return
	if ev == "train":
		var need := str(st.get("unit", ""))
		if need != "" and need != str(payload.get("unit", "")):
			return
	if ev == "battle_win":
		var need_s := str(st.get("stage", ""))
		if need_s != "" and need_s != str(payload.get("stage", "")):
			return
	_advance()


func _ensure_tutorial_equipment() -> void:
	# A one-star first victory has no random drop. Also repair older saves that
	# reached this lesson without equipment; never duplicate an existing item.
	if is_active() and str(current().get("id", "")) == "equip_gear" and int(GameState.campaign_stars.get("c1s1", 0)) > 0 and GameState.inventory.is_empty() and not _satisfied(current()):
		GameState._add_item("iron_sword", 1)
		SaveSystem.save_game()


func _advance() -> void:
	GameState.tutorial_step = ProgressRules.clamp_step(GameState.tutorial_step + 1)
	_ensure_tutorial_equipment()
	if GameState.tutorial_step >= ProgressRules.step_count():
		GameState.tutorial_done = true
	SaveSystem.save_game()
	UnlockManager.refresh()
	_refresh()
	step_changed.emit()


func _ensure_hud(host: CanvasLayer) -> void:
	if hud != null and is_instance_valid(hud) and hud == host:
		return
	hud = host
	panel = UIKit.panel()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 16
	panel.offset_right = -16
	panel.offset_top = -250
	panel.offset_bottom = -90
	host.add_child(panel)
	var v := UIKit.vbox(8)
	panel.add_child(v)
	text_lbl = UIKit.label("", 16, UIKit.CREAM)
	text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(text_lbl)
	var row := UIKit.hbox(8)
	var skip_b := UIKit.gold_button(Loc.t("skip_tutorial"), 160)
	skip_b.pressed.connect(skip)
	row.add_child(skip_b)
	v.add_child(row)
	arrow = UIKit.label("▼", 36, UIKit.GOLD)
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(arrow)
	if not host.tree_exiting.is_connected(_on_host_exiting):
		host.tree_exiting.connect(_on_host_exiting)


func _on_host_exiting() -> void:
	hud = null
	panel = null
	text_lbl = null
	arrow = null
	kingdom = null
	if is_instance_valid(hand):
		hand.queue_free()
	hand = null


func _refresh() -> void:
	if panel == null or not is_instance_valid(panel):
		return
	if not is_active():
		panel.visible = false
		if arrow and is_instance_valid(arrow):
			arrow.visible = false
		_sync_point_hand()
		return
	panel.visible = true
	var st := current()
	if text_lbl and is_instance_valid(text_lbl):
		text_lbl.text = Loc.t(str(st.get("text_key", "")))
	if arrow and is_instance_valid(arrow):
		arrow.visible = false
	_sync_point_hand()


func _sync_point_hand() -> void:
	if kingdom == null or not is_instance_valid(kingdom):
		if is_instance_valid(hand):
			hand.visible = false
		return
	if hand == null or not is_instance_valid(hand):
		hand = MeshFactory.make_point_hand()
		kingdom.add_child(hand)
	if not is_active():
		hand.visible = false
		return
	var target := str(current().get("target", ""))
	if target == "" or not kingdom.has_method("slot_pos"):
		hand.visible = false
		return
	var pos: Vector3 = kingdom.slot_pos(target)
	if pos == Vector3.ZERO and target != "castle":
		hand.visible = false
		return
	hand.visible = true
	hand.position = pos + Vector3(0.0, 2.45, 0.6)

```

---

## `scripts/autoload/Loc.gd` — المراحل: B, C, D, E

```gdscript
extends Node

## Arabic-only string table for this build.

var lang: String = "ar"

var _t: Dictionary = {
	"app_title": "مالك وورز",
	"subtitle": "مملكة. جيش. مجد.",
	"play": "ادخل المملكة",
	"gallery": "معرض النماذج",
	"gallery_hint": "اسحب للتدوير — قرّب بإصبعيك — مقارنة تعرض النموذج القديم بجانب الجديد",
	"compare": "قبل/بعد",
	"view_front": "أمام",
	"view_side": "جانب",
	"view_back": "خلف",
	"view_top": "أعلى",
	"kingdom": "المملكة",
	"campaign": "الحملة",
	"world": "العالم",
	"army": "الجيش",
	"heroes": "الأبطال",
	"research": "الأبحاث",
	"settings": "الإعدادات",
	"settings_hint": "تحكم بالموسيقى والمؤثرات وجودة الرسومات ومعلومات الأداء.",
	"save_settings": "حفظ الإعدادات",
	"music_volume": "مستوى صوت الموسيقى",
	"sfx_volume": "مستوى صوت المؤثرات",
	"back": "رجوع",
	"close": "إغلاق",
	"build": "بناء",
	"upgrade": "ترقية",
	"train": "تدريب",
	"heal": "علاج",
	"craft": "تصنيع",
	"equip": "تجهيز",
	"unequip": "إزالة",
	"march": "إرسال الجيش",
	"attack": "هجوم",
	"start_battle": "ابدأ المعركة",
	"victory": "نصر",
	"defeat": "هزيمة",
	"continue": "متابعة",
	"retry": "إعادة",
	"paused": "إيقاف",
	"speed": "السرعة",
	"quality": "الجودة",
	"quality_low": "منخفضة",
	"quality_med": "متوسطة",
	"quality_high": "عالية",
	"fps": "إطارات",
	"show_fps": "عداد الإطارات",
	"recenter": "توسيط",
	"music": "الموسيقى",
	"sfx": "المؤثرات",
	"food": "طعام",
	"wood": "خشب",
	"stone": "حجر",
	"iron": "حديد",
	"gold": "ذهب",
	"gems": "جواهر",
	"level": "مستوى",
	"locked": "مقفل",
	"coming": "قريبًا — اللعب الجماعي غير مفعّل",
	"not_enough": "الموارد لا تكفي",
	"busy": "المبنى مشغول",
	"complete": "اكتمل",
	"in_progress": "جارٍ",
	"tap_move": "المس الأرض لتحريك الجيش — اسحب للتحريك وقرّب بإصبعيك",
	"tap_skill": "المهارات",
	"stars": "نجوم",
	"rewards": "المكافآت",
	"losses": "خسائر",
	"no_losses": "لا خسائر",
	"wounded": "جرحى",
	"idle": "جاهز",
	"chapter": "فصل",
	"stage": "مرحلة",
	"objective": "الهدف",
	"defeat_all": "اهزم كل الأعداء",
	"new_game_hint": "قد مملكتك من الصفر. ابنِها بالعمال، وقاتل مع الملك مالك.",
	"save_ok": "تم الحفظ",
	"alliance": "التحالف",
	"inventory": "المخزون",
	"workshop": "الورشة",
	"hospital": "المستشفى",
	"barracks": "الثكنات",
	"select_heroes": "اختر الأبطال",
	"deploy": "انشر الجيش",
	"no_army": "لا يوجد جنود. درّب جيشًا في الثكنات.",
	"arrived": "وصل الجيش",
	"offline": "إنتاج أثناء الغياب",
	"hp": "صحة",
	"atk": "هجوم",
	"def": "دفاع",
	"slot_weapon": "سلاح",
	"slot_armor": "درع",
	"slot_helm": "خوذة",
	"slot_boots": "حذاء",
	"slot_acc": "تميمة",
	"empty_slot": "فارغ",
	"marching": "في الطريق",
	"eta": "الوصول بعد",
	"seconds": "ث",
	"send": "إرسال",
	"occupied": "محتل",
	"neutral": "محايد",
	"confirm": "تأكيد",
	"cancel": "إلغاء",
	"stats": "إحصاءات",
	"gear": "المعدات",
	"xp": "خبرة",
	"choose": "اختيار",
	"selected": "مختار",
	"max_heroes": "ثلاثة أبطال كحد أقصى",
	"no_march": "لا يمكن إرسال الجيش الآن",
	"army_away": "الجيش في مهمة",
	"wait_arrive": "انتظر وصول الجيش قبل المعركة",
	"prod_hour": "في الساعة",
	"cost": "التكلفة",
	"available": "المتاح",
	"none": "لا شيء",
	"troops": "الجنود",
	"all": "الكل",
	"plus": "+",
	"minus": "−",
	"power": "القوة",
	"rarity_common": "شائع",
	"rarity_rare": "نادر",
	"rarity_epic": "ملحمي",
	"rarity_legendary": "أسطوري",
	"on": "تشغيل",
	"off": "إيقاف",
	"infantry": "مشاة",
	"archer": "رماة",
	"cavalry": "فرسان",
	"siege": "حصار",
	"magic": "سحر",
	"monster": "وحش",
	"gather": "جمع الموارد",
	"gathered": "تم الجمع",
	"heal_now": "علاج فوري",
	"no_wounded": "لا جرحى",
	"craft_ok": "تم التصنيع",
	"loading": "جاري التحميل…",
	"skip": "تخطي",
	"skip_tutorial": "تجاوز التعليم",
	"name_kingdom": "اسم مملكتك",
	"name_kingdom_hint": "اختر اسماً عربياً لمملكتك.",
	"kingdom_placeholder": "مملكة المالك",
	"intro_1": "بعد سقوط حصن النور، لم يبقَ في المملكة سوى القلعة والملك مالك.",
	"intro_2": "عاد العمال إلى أطلال المملكة، وينتظرون أوامرك لإعادة بنائها.",
	"intro_3": "ابدأ بالمزرعة والثكنات، ثم كوّن جيشك الأول بقيادة الملك.",
	"intro_4": "هذه مملكتك يا ملك. العمال يبنونها، وأنت تقودها نحو المجد.",
	"tut_welcome": "أهلاً بك أيها الملك مالك. عمالك ينتظرون أوامرك. ابدأ بلمس القلعة.",
	"tut_tap_castle": "المس القلعة لمعرفة مستواها ومتطلبات الترقية.",
	"tut_build_farm": "وجّه عمالك لبناء أول مزرعة حتى يبدأ إنتاج الطعام لمملكتك.",
	"tut_open_farm": "افتح المزرعة مجدداً لترى إنتاج الطعام في الساعة.",
	"tut_build_barracks": "أحسنت! الآن وجّه العمال لبناء الثكنات لتجنيد أول جنودك.",
	"tut_open_army": "افتح تبويب الجيش من الشريط السفلي.",
	"tut_train_swords": "درّب ستة سيافين من الثكنات: اختر +5 ثم +1 بعد اكتمال التدريب.",
	"tut_open_campaign": "الملك مالك مستعد للقتال. افتح الحملة لخوض أول معركة بقيادته.",
	"tut_win_first": "قد الملك مالك في أول معركة، وانتصر لتحصل على موارد تساعدك في بناء المملكة.",
	"tut_open_heroes": "تعرّف على الأبطال ومهارات الملك مالك ومعداته.",
	"tut_equip_gear": "جهّز سيفاً أو درعاً على بطل.",
	"tut_upgrade_castle": "ارفع القلعة إلى المستوى 2 لفتح الأكاديمية والعالم.",
	"tut_expand_academy": "وسّع المملكة حتى المنطقة الرابعة؛ ارفع القلعة إلى المستوى 3 وابنِ المحجر والمنشرة ومنجم الذهب عند الحاجة.",
	"tut_build_academy": "ابنِ الأكاديمية لفتح الأبحاث.",
	"tut_start_research": "ابدأ بحثاً اقتصادياً أو عسكرياً.",
	"tut_open_world": "افتح خريطة العالم. أرسل المسيرات من هناك.",
	"tut_need_barracks": "ابنِ الثكنات لفتح الجيش.",
	"tut_need_train": "ابنِ الثكنات أولاً لفتح الحملة.",
	"tut_need_intro": "أكمل التعليم لفتح الحملة.",
	"tut_need_first_win": "انتصر في أول مرحلة حملة لفتح الأبطال.",
	"tut_need_castle2": "ارفع القلعة إلى المستوى 2.",
	"tut_need_academy": "ابنِ الأكاديمية لفتح الأبحاث.",
	"tut_need_world": "انتصر في الحملة وارفع القلعة إلى 2 لفتح العالم.",
	"locked_feature": "هذه الميزة مقفلة",
	"need_building": "يلزم",
	"skill_lv": "مستوى المهارة",
	"upgrade_skill": "تطوير المهارة",
	"quests": "المهام",
	"quest_farm": "ابنِ المزرعة",
	"quest_world_gather": "أعِد موارد من خريطة العالم",
	"daily_world_gather": "أعِد موارد من رحلة جمع اليوم",
	"quest_barracks": "ابنِ الثكنات",
	"quest_train": "درّب جنوداً",
	"quest_c1s1": "انتصر في أول أمر",
	"quest_research": "أكمل بحثاً في الأكاديمية",
	"daily_train": "تدريب يومي",
	"daily_upgrade": "ترقية يومية",
	"daily_battle": "انتصار يومي",
	"daily_research": "أكمل بحثاً اليوم",
	"claimed": "تم الاستلام",
	"preview_note": "معاينة تصميم — ليست اللعبة المحفوظة",
	"hint_generic": "راجع التكلفة ثم اضغط بناء. العمال يظهرون على القطعة أثناء الإنشاء.",
	"hint_castle": "ارفع القلعة لتفتح مباني أعلى، ثم وسّع الأرض من هنا.",
	"hint_farm": "المزرعة تنتج الطعام كل ساعة. ابنِها أولاً ليعيش الجيش.",
	"hint_barracks": "من هنا تدرّب الجنود. التدريب يستغرق وقتاً ويستهلك طعاماً.",
	"hint_lumber": "المنشرة تنتج الخشب. ابنِها قبل التوسع.",
	"hint_warehouse": "المخزن يرفع سقف تخزين الموارد.",
	"land_locked": "هذه الأرض خارج أسوارك. افتحها بالخشب والحجر والذهب.",
	"expand_land": "فتح أرض جديدة",
	"expand_need_castle": "ارفع مستوى القلعة قبل فتح أرض جديدة.",
	"expand_done": "فُتحت أرض جديدة داخل الأسوار.",
	"district_1": "المخيم",
	"district_2": "القرية",
	"district_3": "المدينة",
	"district_4": "الحصن",
	"hero_energy": "طاقة",
	"act_gather": "اجمع",
	"manual_gather_done": "جمعت %d موردًا!",
	"manual_gather_far": "اقترب من موقع الإنتاج أولًا.",
	"manual_gather_tired": "طاقة الملك لا تكفي، انتظر لحظات.",
	"storage_full": "المخزن ممتلئ لهذا المورد.",
	"auto_workers": "العمال التلقائيون",
	"act_plant": "ازرع",
	"act_harvest": "احصد",
	"act_growing": "ينمو",
	"act_extract": "استخرج",
	"plant_done": "زرعت البذور، انتظر نضوج المحصول.",
	"plant_no_seed": "لا يكفي الطعام للبذور.",
	"harvest_done": "حصدت %d طعامًا!",
	"mine_payout_done": "استخرجت",
	"arrange_done": "تم ترتيب المبنى في مكانه الجديد.",
	"arrange_blocked": "لا يمكن وضع المبنى هنا: المسافة أو الحدود غير مناسبة.",
	"quest_manual_gather": "اجمع 30 موردًا يدويًا",
	"daily_manual_gather": "اجمع 40 موردًا يدويًا اليوم",
	"daily_harvest": "ازرع واحصد 3 محاصيل اليوم",
	"daily_arrange": "رتّب مبنى في مكان جديد اليوم",
}


func t(key: String) -> String:
	if _t.has(key):
		return str(_t[key])
	return key


func unit_name(id: String) -> String:
	return Catalog.unit_name(id, "ar")


func hero_name(id: String) -> String:
	return Catalog.hero_name(id, "ar")


func building_name(id: String) -> String:
	return Catalog.building_name(id, "ar")


func rarity_name(r: String) -> String:
	return t("rarity_%s" % r) if _t.has("rarity_%s" % r) else r


func is_rtl() -> bool:
	return true


func apply_tree(root: Node) -> void:
	if root is Control:
		(root as Control).layout_direction = Control.LAYOUT_DIRECTION_RTL
	for c in root.get_children():
		apply_tree(c)

```

---

## `scripts/progress/ProgressRules.gd` — المراحل: E

```gdscript
class_name ProgressRules
extends RefCounted

## Data-driven tutorial steps and feature gates. No Godot autoloads.

const TUTORIAL: Array = [
	{"id": "tap_castle", "text_key": "tut_tap_castle", "target": "castle", "event": "open_building"},
	{"id": "build_farm", "text_key": "tut_build_farm", "target": "farm", "event": "level_ready", "min_level": 1},
	{"id": "open_farm", "text_key": "tut_open_farm", "target": "farm", "event": "open_building"},
	{"id": "build_barracks", "text_key": "tut_build_barracks", "target": "barracks", "event": "level_ready", "min_level": 1},
	{"id": "train_first_army", "text_key": "tut_train_swords", "target": "barracks", "tab": "army", "event": "army_ready", "unit": "swordsman", "min_count": 6},
	{"id": "open_campaign", "text_key": "tut_open_campaign", "tab": "campaign", "event": "tab"},
	{"id": "win_first", "text_key": "tut_win_first", "event": "battle_win", "stage": "c1s1"},
	{"id": "open_heroes", "text_key": "tut_open_heroes", "tab": "heroes", "event": "tab"},
	{"id": "equip_gear", "text_key": "tut_equip_gear", "tab": "heroes", "event": "equip"},
	{"id": "upgrade_castle", "text_key": "tut_upgrade_castle", "target": "castle", "event": "level_ready", "min_level": 2},
	{"id": "expand_academy_district", "text_key": "tut_expand_academy", "target": "castle", "event": "district_ready", "min_district": 4},
	{"id": "build_academy", "text_key": "tut_build_academy", "target": "academy", "event": "level_ready", "min_level": 1},
	{"id": "start_research", "text_key": "tut_start_research", "target": "academy", "tab": "research", "event": "research"},
	{"id": "open_world", "text_key": "tut_open_world", "tab": "world", "event": "tab"},
]

const QUESTS: Array = [
	{"id": "q_farm", "text_key": "quest_farm", "event": "level_ready", "target": "farm", "min_level": 1, "reward": {"food": 80, "wood": 40}},
	{"id": "q_barracks", "text_key": "quest_barracks", "event": "level_ready", "target": "barracks", "min_level": 1, "reward": {"gold": 40, "food": 40}},
	{"id": "q_train", "text_key": "quest_train", "event": "train", "reward": {"gold": 30, "iron": 10}},
	{"id": "q_c1s1", "text_key": "quest_c1s1", "event": "battle_win", "stage": "c1s1", "reward": {"wood": 80, "gold": 50, "xp": 20}},
	{"id": "q_research", "text_key": "quest_research", "event": "research", "reward": {"gold": 45, "iron": 20, "xp": 15}},
	{"id": "q_world_gather", "text_key": "quest_world_gather", "event": "gather", "reward": {"gold": 30, "food": 30}},
	{"id": "q_manual_gather", "text_key": "quest_manual_gather", "event": "manual_gather", "need": 30, "reward": {"gold": 20, "wood": 40}},
]

const DAILY: Array = [
	{"id": "d_train", "text_key": "daily_train", "event": "train", "reward": {"gold": 25, "food": 40}},
	{"id": "d_upgrade", "text_key": "daily_upgrade", "event": "level_ready", "reward": {"wood": 40, "stone": 20}},
	{"id": "d_battle", "text_key": "daily_battle", "event": "battle_win", "reward": {"gold": 35, "iron": 15}},
	{"id": "d_research", "text_key": "daily_research", "event": "research", "reward": {"gold": 20, "stone": 20}},
	{"id": "d_world_gather", "text_key": "daily_world_gather", "event": "gather", "reward": {"wood": 25}},
	{"id": "d_manual_gather", "text_key": "daily_manual_gather", "event": "manual_gather", "need": 40, "reward": {"gold": 25}},
	{"id": "d_harvest", "text_key": "daily_harvest", "event": "harvest", "need": 3, "reward": {"food": 60}},
	{"id": "d_arrange", "text_key": "daily_arrange", "event": "build_move", "need": 1, "reward": {"stone": 40}},
]


static func step_count() -> int:
	return TUTORIAL.size()


static func step_at(i: int) -> Dictionary:
	if i < 0 or i >= TUTORIAL.size():
		return {}
	return TUTORIAL[i]


static func clamp_step(i: int) -> int:
	return clampi(i, 0, TUTORIAL.size())


static func step_index(id: String) -> int:
	for i in TUTORIAL.size():
		if str(TUTORIAL[i].get("id", "")) == id:
			return i
	return -1


static func reached(snap: Dictionary, id: String) -> bool:
	if bool(snap.get("tutorial_done", false)):
		return true
	var idx := step_index(id)
	if idx < 0:
		return false
	return int(snap.get("tutorial_step", 0)) > idx


static func feature_open(id: String, snap: Dictionary) -> bool:
	match id:
		"kingdom", "settings", "build":
			return true
		"army":
			return int(snap.get("barracks", 0)) >= 1
		"campaign":
			return int(snap.get("barracks", 0)) >= 1
		"heroes":
			return int(snap.get("c1s1_stars", 0)) >= 1
		"research":
			return int(snap.get("academy", 0)) >= 1
		"world":
			return int(snap.get("c1s1_stars", 0)) >= 1 and int(snap.get("castle", 1)) >= 2
		"workshop":
			return int(snap.get("workshop", 0)) >= 1
		"hospital":
			return int(snap.get("hospital", 0)) >= 1
		"quests":
			return true
		_:
			return false


static func lock_reason(id: String) -> String:
	match id:
		"army":
			return "tut_need_barracks"
		"campaign":
			return "tut_need_barracks"
		"heroes":
			return "tut_need_first_win"
		"research":
			return "tut_need_academy"
		"world":
			return "tut_need_world"
		_:
			return "locked_feature"

```

---

## `tests/test_active_kingdom.gd` — المراحل: D, E (ملف جديد)

```gdscript
extends SceneTree

# Contracts for the active-kingdom conversion: the manual-gather entry point in
# GameState, the save-v6 building layout and the tunables the controller exposes.
# Runs headless against the real autoloads with an isolated XDG_DATA_HOME.
var state
var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("ACTIVE_KINGDOM_FAILED: " + message)


func _run() -> void:
	state = root.get_node("GameState")
	_test_save_version()
	_test_layout_round_trip()
	_test_layout_migration()
	_test_add_resources()
	_test_tunables()
	_test_active_quests()
	state.reset_new_game()
	print("ACTIVE_KINGDOM_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("ACTIVE_KINGDOM_PASSED")
	quit(0 if failures == 0 else 1)


func _test_save_version() -> void:
	state.reset_new_game()
	check(int(state.SAVE_VERSION) == 6, "save version raised to six")
	check(state.building_layout.is_empty(), "a fresh game has no moved buildings")
	check(state.to_save().has("building_layout"), "layout is part of the save record")


func _test_layout_round_trip() -> void:
	state.reset_new_game()
	var fallback := Vector3(0, 0, -3.4)
	check(state.layout_pos("farm", fallback) == fallback, "an unmoved building keeps its default slot")
	state.set_building_layout("farm", Vector3(-4.2, 0, 7.28))
	var placed: Vector3 = state.layout_pos("farm", fallback)
	check(is_equal_approx(placed.x, -4.2) and is_equal_approx(placed.z, 7.28), "a moved building reports its saved spot")
	check(is_equal_approx(placed.y, 0.0), "layout keeps the settlement on the ground plane")
	state.set_building_layout("castle", Vector3(5, 0, 5))
	var castle_default := Vector3(0, 0, 0)
	check(state.layout_pos("castle", castle_default).is_equal_approx(castle_default), "the keep cannot be dragged")
	var snapshot: Dictionary = state.to_save().duplicate(true)
	state.building_layout = {}
	state.apply_save(snapshot)
	placed = state.layout_pos("farm", Vector3.ZERO)
	check(is_equal_approx(placed.x, -4.2) and is_equal_approx(placed.z, 7.28), "a moved building survives save and reload")


func _test_layout_migration() -> void:
	# Version five had no layout key at all: every building must land on its slot.
	state.reset_new_game()
	state.set_building_layout("lumber", Vector3(4.0, 0, -8.0))
	var snapshot: Dictionary = state.to_save().duplicate(true)
	var legacy := snapshot.duplicate(true)
	legacy.erase("building_layout")
	legacy["version"] = 5
	state.apply_save(legacy)
	var fallback := Vector3(-13.8, 0, -3.4)
	check(state.building_layout.is_empty(), "version five saves load with an empty layout")
	check(state.layout_pos("lumber", fallback).is_equal_approx(fallback), "version five keeps the default slot grid")
	# A damaged record must not move anything to an impossible place.
	var broken := snapshot.duplicate(true)
	broken["building_layout"] = {
		"farm": {"x": "left", "z": 3.0},
		"lumber": {"x": 999.0, "z": 0.0},
		"quarry": {"x": 2.5, "z": -3.5},
	}
	state.apply_save(broken)
	check(not state.building_layout.has("farm"), "a non-numeric placement is dropped")
	check(not state.building_layout.has("lumber"), "an out-of-bounds placement is dropped")
	check(state.building_layout.has("quarry"), "a valid placement in the same record survives")


func _test_add_resources() -> void:
	state.reset_new_game()
	var seen: Array = []
	var handler := func(deltas: Dictionary, source: String) -> void:
		seen.append([deltas.duplicate(), source])
	state.resources_gained.connect(handler)
	state.resources["food"] = 0
	state.add_resources({"food": 42, "wood": 0}, "manual_gather")
	check(int(state.resources["food"]) == 42, "a manual gain is credited")
	check(seen.size() == 1, "a manual gain announces itself once")
	if seen.size() == 1:
		check(str(seen[0][1]) == "manual_gather", "the announcement keeps the manual_gather source")
		check(int(seen[0][0].get("food", 0)) == 42, "the announcement carries the delivered amount")
		check(not seen[0][0].has("wood") or int(seen[0][0]["wood"]) == 0, "empty deltas are not announced")
	var cap := int(state.storage_caps()["food"])
	state.resources["food"] = cap - 5
	seen.clear()
	state.add_resources({"food": 100}, "manual_gather")
	check(int(state.resources["food"]) == cap, "storage caps clamp manual gains")
	check(seen.size() == 1 and int(seen[0][0]["food"]) == 5, "only the delivered amount is announced")
	seen.clear()
	state.add_resources({"food": 10}, "manual_gather")
	check(seen.is_empty(), "a full store announces nothing")
	check(int(state.resources["food"]) == cap, "a full store cannot overflow")
	state.resources_gained.disconnect(handler)


func _test_active_quests() -> void:
	state.reset_new_game()
	var quests = root.get_node("QuestManager")
	state.daily_day = quests.snapshot_day()
	state.daily_claimed = {}
	state.quest_claimed = {}
	# Keep the one-time quests out of the way so only the new dailies can fire.
	for quest in ProgressRules.QUESTS:
		if str(quest.get("id", "")) != "q_manual_gather":
			state.quest_claimed[str(quest.get("id", ""))] = true
	quests.notify_manual_gather(10)
	check(quests.progress_of("manual_gather") == 10, "manual gathering accumulates a counter")
	check(not quests.is_daily_claimed("d_manual_gather"), "the daily is not claimed before its threshold")
	quests.notify_manual_gather(30)
	check(quests.progress_of("manual_gather") == 40, "manual gathering keeps counting past the threshold")
	check(quests.is_daily_claimed("d_manual_gather"), "forty units of hand gathering claim the daily")
	check(quests.is_claimed("q_manual_gather"), "thirty units also claim the one-time gather quest")
	quests.notify_harvest()
	quests.notify_harvest()
	check(not quests.is_daily_claimed("d_harvest"), "two harvests are not enough")
	quests.notify_harvest()
	check(quests.is_daily_claimed("d_harvest"), "three harvests claim the harvest daily")
	quests.notify_build_move()
	check(quests.is_daily_claimed("d_arrange"), "one arranged building claims the layout daily")
	# A world-map gathering delivery still belongs to its own quest line.
	check(not quests.is_daily_claimed("d_world_gather"), "kingdom gathering never claims the world gather daily")


func _test_tunables() -> void:
	var konst: Dictionary = load("res://scripts/kingdom/KingdomController.gd").get_script_constant_map()
	check(is_equal_approx(float(konst.get("GATHER_COST", 0.0)), 12.0), "gather costs twelve energy")
	check(is_equal_approx(float(konst.get("GATHER_COOLDOWN", 0.0)), 1.0), "gathering has a one second cooldown")
	check(is_equal_approx(float(konst.get("ENERGY_MAX", 0.0)), 100.0), "the king has one hundred energy")
	check(is_equal_approx(float(konst.get("ENERGY_REGEN", 0.0)), 4.0), "energy regenerates four per second")
	check(is_equal_approx(float(konst.get("GATHER_RANGE", 0.0)), 2.8), "gathering needs two point eight metres")
	check(is_equal_approx(float(konst.get("FARM_GROW_SECONDS", 0.0)), 20.0), "a farm crop grows in twenty seconds")
	check(int(konst.get("FARM_SEED_COST", 0)) == 5, "a seed costs five food")
	check(is_equal_approx(float(konst.get("MINE_STEP", 0.0)), 0.2), "one swing fills a fifth of the meter")
	check(is_equal_approx(float(konst.get("DRAG_HOLD", 0.0)), 0.4), "dragging needs a four hundred millisecond hold")
	check(is_equal_approx(float(konst.get("DRAG_SNAP", 0.0)), 1.0), "drops snap to a one metre grid")
	check(is_equal_approx(float(konst.get("DRAG_SPACING", 0.0)), 4.5), "buildings keep four point five metres apart")
	var base: Dictionary = konst.get("GATHER_BASE", {})
	check(int(base.get("farm", 0)) == 14 and int(base.get("lumber", 0)) == 12 and int(base.get("quarry", 0)) == 11, "gather bases match the design")
	check(int(base.get("iron_mine", 0)) == 9 and int(base.get("gold_mine", 0)) == 7, "mine gather bases match the design")
	var loc = root.get_node("Loc")
	for key in ["manual_gather_done", "manual_gather_far", "manual_gather_tired", "storage_full", "act_gather",
			"act_plant", "act_harvest", "act_growing", "act_extract", "plant_done", "plant_no_seed",
			"harvest_done", "mine_payout_done", "arrange_done", "arrange_blocked", "auto_workers", "hero_energy"]:
		check(str(loc.t(key)) != str(key), "Arabic string exists for %s" % str(key))
	check(str(loc.t("manual_gather_done")).contains("%d"), "the gather toast keeps its amount placeholder")

```

---

## الأسطر المتغيّرة في الملفات الكبيرة السابقة للمهمة

### `tests/runtime_tests.gd` — D

```gdscript
1296: 	_check(int(snapshot.get("version", 0)) == 6, "Save version is 6")
1890: 	_check(ksrc.find("\"warehouse\": Vector3(-9.8, 0, 6.6)") >= 0, "warehouse slot sits outside the castle pad")
1891: 	_check(ksrc.find("\"hospital\": Vector3(9.8, 0, 6.6)") >= 0, "hospital slot sits outside the castle pad")
```

### `tests/test_world_gather.gd` — D

```gdscript
47: 	check(int(saved.get("version", 0)) == 6, "new resource mission uses a versioned save")
```

### `.github/workflows/android.yml` — D

```yaml
      - name: Test active kingdom contracts
        run: |
          set -euo pipefail
          mkdir -p "$RUNNER_TEMP/malek-active-kingdom-data"
          XDG_DATA_HOME="$RUNNER_TEMP/malek-active-kingdom-data" "$HOME/godot/godot" --headless --path "$GITHUB_WORKSPACE" --script res://tests/test_active_kingdom.gd 2>&1 | tee active-kingdom-tests.log
          grep -q "ACTIVE_KINGDOM_PASSED" active-kingdom-tests.log
          grep '^ACTIVE_KINGDOM_CHECKS=' active-kingdom-tests.log | while IFS= read -r line; do echo "::notice::$line"; done
          if grep -E "SCRIPT ERROR|Parse Error|ACTIVE_KINGDOM_FAILED" active-kingdom-tests.log; then exit 1; fi
      - name: Report active kingdom failures
        if: failure()
        run: |
          if [ -f active-kingdom-tests.log ]; then
            grep -E 'SCRIPT ERROR|ERROR:|Parse Error|ACTIVE_KINGDOM_FAILED' active-kingdom-tests.log | head -30 | while IFS= read -r line; do echo "::error::$line"; done
          fi
```
