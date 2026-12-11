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
	_apply_quality()


func setup() -> void:
	Fonts.ensure()
	TranslationServer.set_locale("ar")
	_apply_quality()
	AudioManager.ensure()
	AudioManager.apply_music()


func _apply_quality() -> void:
	var q := GameState.quality() if is_instance_valid(GameState) else "med"
	var root_vp := get_tree().root if get_tree() else null
	match q:
		"low":
			Engine.max_fps = 30
			if root_vp:
				root_vp.msaa_3d = Viewport.MSAA_DISABLED
				root_vp.scaling_3d_scale = 0.75
		"high":
			Engine.max_fps = 60
			if root_vp:
				root_vp.msaa_3d = Viewport.MSAA_2X
				root_vp.scaling_3d_scale = 1.0
		_:
			Engine.max_fps = 45
			if root_vp:
				root_vp.msaa_3d = Viewport.MSAA_2X
				root_vp.scaling_3d_scale = 0.9
	MeshFactory.set_quality(q)


func go_intro() -> void:
	_change(INTRO)


func go_name() -> void:
	_change(NAME_KINGDOM)


func go_title() -> void:
	_change(TITLE)


func go_gallery() -> void:
	_change(GALLERY)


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
	pending_battle = cfg
	_change(BATTLE)


func go_results_then_kingdom(result: Dictionary) -> void:
	last_result = result
	_change(KINGDOM)


# Used only by boot.gd: initial routing must not depend on a fade tween.
# This avoids a startup deadlock before the first interactive screen appears.
func open_initial_scene(path: String) -> void:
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
	print("INITIAL_SCENE_READY: ", current.scene_file_path)


func _change(path: String) -> void:
	# Ignore repeated taps while a scene transition is already running.
	if _changing_scene:
		return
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
	_changing_scene = false


func _fade_to(a: float) -> void:
	if fade == null:
		return
	fade.visible = true
	fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.tween_property(fade, "color:a", a, 0.18)
	await tw.finished
	if a <= 0.02:
		fade.color.a = 0.0
		fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fade.visible = false
