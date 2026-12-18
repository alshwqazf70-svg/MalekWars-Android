extends Node

const _PerformanceMeter := preload("res://scripts/ui/PerformanceMeter.gd")

var fade: ColorRect
var overlay: CanvasLayer
var pending_battle: Dictionary = {}
var last_result: Dictionary = {}
var pending_tab: String = ""
var _changing_scene := false

const TITLE := "res://scenes/title.tscn"
const KINGDOM := "res://scenes/kingdom.tscn"
const BATTLE := "res://scenes/battle.tscn"
const WORLD := "res://scenes/world_map.tscn"
const CAMPAIGN := "res://scenes/campaign.tscn"
const INTRO := "res://scenes/intro.tscn"
const NAME_KINGDOM := "res://scenes/name_kingdom.tscn"
const GALLERY := "res://scenes/gallery.tscn"
const SETTINGS := "res://scenes/settings.tscn"
var settings_return_path := TITLE


func _input(event: InputEvent) -> void:
	if not is_instance_valid(GameState) or not bool(GameState.settings.get("show_input_debug", false)):
		return
	if event is InputEventMouseMotion or event is InputEventScreenDrag:
		return
	var pos := Vector2.ZERO
	if event is InputEventMouse:
		pos = (event as InputEventMouse).position
	elif event is InputEventScreenTouch:
		pos = (event as InputEventScreenTouch).position
	print("INPUT_DEBUG class=%s device=%d pos=%s" % [event.get_class(), event.device, str(pos)])


func _ready() -> void:
	overlay = CanvasLayer.new()
	overlay.layer = 128
	overlay.name = "AppOverlay"
	add_child(overlay)
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.visible = false
	overlay.add_child(fade)
	var meter := _PerformanceMeter.new()
	meter.name = "PerformanceMeter"
	overlay.add_child(meter)


func setup() -> void:
	Fonts.ensure()
	TranslationServer.set_locale("ar")
	AudioManager.ensure()
	_sanitize_input_blockers()


func apply_startup_quality() -> void:
	var q := GameState.quality() if is_instance_valid(GameState) else "med"
	_apply_quality()
	if q == "low":
		ProjectSettings.set_setting("rendering/lights_and_shadows/directional_shadow/size", 1024)


func _sanitize_input_blockers() -> void:
	# Buttons on Android receive touch ONLY via touch->mouse emulation. Force it on.
	ProjectSettings.set_setting("input_devices/pointing/emulate_mouse_from_touch", true)
	ProjectSettings.set_setting("input_devices/pointing/emulate_touch_from_mouse", true)
	# Only the App overlay (layer 128) may sit above every UI. Never walk the
	# whole tree — modal dimmers must keep STOP while open.
	if is_instance_valid(fade):
		fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if fade.color.a <= 0.01:
			fade.visible = false
	if is_instance_valid(overlay):
		for c in overlay.get_children():
			if c is ColorRect:
				c.mouse_filter = Control.MOUSE_FILTER_IGNORE
				if c.color.a <= 0.01:
					c.visible = false
			elif c is Control and String(c.name) == "PerformanceMeter":
				c.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _apply_quality() -> void:
	var q := GameState.quality() if is_instance_valid(GameState) else "med"
	# Never mutate root MSAA / 3D scale at runtime on gl_compatibility.
	# Recreating those buffers on Android leaves a live 2D overlay on a blank 3D view.
	match q:
		"low":
			Engine.max_fps = 30
		"high":
			Engine.max_fps = 60
		_:
			# 30 divides common 60/90/120 Hz panels. A 45 FPS software cap on
			# 60 Hz alternates presentation intervals and performs extra work.
			Engine.max_fps = 30
	MeshFactory.set_quality(q)


func go_intro() -> void:
	_change(INTRO)


func go_name() -> void:
	_change(NAME_KINGDOM)


func go_title() -> void:
	_change(TITLE)


func go_gallery() -> void:
	_change(GALLERY)


func go_settings() -> void:
	var current := get_tree().current_scene
	settings_return_path = current.scene_file_path if current != null and current.scene_file_path != SETTINGS else TITLE
	_change(SETTINGS)


func go_settings_back() -> void:
	var target := settings_return_path if settings_return_path != SETTINGS else TITLE
	_change(target)


func navigate(id: String) -> bool:
	if id != "kingdom" and UnlockManager and not UnlockManager.is_open(id):
		return false
	match id:
		"world":
			go_world()
		"campaign":
			go_campaign()
		"kingdom":
			pending_tab = ""
			go_kingdom()
		"army", "heroes", "research":
			pending_tab = id
			go_kingdom()
		_:
			return false
	return true


func go_kingdom() -> void:
	_change(KINGDOM)


func go_world() -> void:
	_change(WORLD)


func go_campaign() -> void:
	_change(CAMPAIGN)


func go_battle(cfg: Dictionary) -> void:
	# Marches have already reserved their own troops; campaign battles must
	# validate the actual home garrison even if called outside the campaign UI.
	if cfg.has("raid_id"):
		var raid: Dictionary = GameState.world_raid
		if str(raid.get("status", "")) != "in_battle" or str(raid.get("id", "")) != str(cfg.get("raid_id", "")):
			return
		cfg = {"raid_id": str(raid["id"]), "stage_id": "c1s1", "player": GameState.army.duplicate(true), "heroes": GameState.available_selected_heroes(), "enemy": (raid.get("enemy", {}) as Dictionary).duplicate(true), "biome": "meadow", "siege": false}
	elif cfg.has("march_id"):
		var march := GameState.march_by_id(str(cfg.get("march_id", "")))
		if march.is_empty() or str(march.get("status", "")) != "in_battle":
			return
		var destination := GameState.world_node(str(march.get("node_id", "")))
		var encounter := bool(destination.get("encounter", false))
		if str(march.get("stage_id", "")) == "" and not encounter:
			return
		# The reserved march, not client-provided composition, is authoritative.
		cfg = {
			"march_id": str(march.get("id", "")),
			"stage_id": str(march.get("stage_id", "")),
			"player": (march.get("army", {}) as Dictionary).duplicate(true),
			"heroes": (march.get("heroes", []) as Array).duplicate(true),
		}
		if encounter:
			cfg["encounter_id"] = str(destination.get("id", ""))
			cfg["enemy"] = (destination.get("enemy", {}) as Dictionary).duplicate(true)
			cfg["biome"] = str(destination.get("biome", "meadow"))
			cfg["siege"] = false
	else:
		var sid := str(cfg.get("stage_id", ""))
		if not GameState.can_launch_campaign(sid):
			return
		if cfg.has("player"):
			var selected: Dictionary = cfg["player"]
			var required: Dictionary = Catalog.stages[sid].get("player", {})
			for unit in required:
				if int(selected.get(unit, 0)) < int(required[unit]) or int(selected.get(unit, 0)) > GameState.available_army(str(unit)):
					return
			for unit in selected:
				if int(selected[unit]) < 0 or int(selected[unit]) > GameState.available_army(str(unit)):
					return
	pending_battle = cfg
	_change(BATTLE)


func go_results_then_kingdom(result: Dictionary) -> void:
	last_result = result
	_change(KINGDOM)


# Used only by boot.gd: initial routing must not depend on a fade tween.
# This avoids a startup deadlock before the first interactive screen appears.
func open_initial_scene(path: String = NAME_KINGDOM) -> void:
	var err := get_tree().change_scene_to_file(path)
	if err != OK:
		push_error("Initial scene change failed (%s): %s" % [path, error_string(err)])
		return
	await get_tree().process_frame
	await get_tree().process_frame
	var current := get_tree().current_scene
	if current == null:
		push_error("Initial scene did not become current: %s" % path)
		return
	Loc.apply_tree(current)
	_sanitize_input_blockers()
	print("INITIAL_SCENE_READY: ", current.scene_file_path)


func _change(path: String) -> void:
	# Ignore repeated taps while a scene transition is already running.
	if _changing_scene:
		return
	SaveSystem.request_save(true)
	_changing_scene = true
	await _fade_to(1.0)
	var err := get_tree().change_scene_to_file(path)
	if err != OK:
		push_error("Scene change failed (%s): %s" % [path, error_string(err)])
		await _fade_to(0.0)
		_changing_scene = false
		return
	await get_tree().process_frame
	await get_tree().process_frame
	var current := get_tree().current_scene
	if current == null:
		push_error("Scene change completed without a current scene: %s" % path)
		await _fade_to(0.0)
		_changing_scene = false
		return
	Loc.apply_tree(current)
	print("SCENE_READY: ", current.scene_file_path)
	await _fade_to(0.0)
	_sanitize_input_blockers()
	_changing_scene = false


func _fade_to(a: float) -> void:
	if fade == null or not is_instance_valid(fade):
		return
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.visible = a > 0.001 or fade.color.a > 0.001
	var tw := create_tween()
	tw.tween_property(fade, "color:a", a, 0.18)
	if a <= 0.001:
		tw.tween_callback(func() -> void:
			if is_instance_valid(fade):
				fade.visible = false
		)
	await tw.finished
	if a <= 0.001 and is_instance_valid(fade):
		fade.visible = false
		fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
