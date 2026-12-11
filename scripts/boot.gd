extends Node

var bar: ProgressBar
var status: Label
var root: Control


func _ready() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.10, 0.11, 1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	Fonts.ensure()
	UIKit.apply(root)
	var v := UIKit.vbox(14)
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.offset_left = -240
	v.offset_right = 240
	v.offset_top = -140
	v.offset_bottom = 160
	root.add_child(v)
	v.add_child(UIKit.title(Loc.t("app_title")))
	v.add_child(UIKit.label(Loc.t("subtitle"), 16))
	status = UIKit.label(Loc.t("loading"), 15, UIKit.GOLD)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(status)
	bar = ProgressBar.new()
	bar.custom_minimum_size = Vector2(400, 18)
	bar.min_value = 0
	bar.max_value = 100
	bar.value = 0
	bar.show_percentage = false
	v.add_child(bar)
	await get_tree().process_frame
	print("BOOT_START")
	await _load_real()
	App.setup()
	print("BOOT_APP_READY")
	SaveSystem.load_game()
	print("BOOT_SAVE_READY named=", GameState.kingdom_named)
	await _route()
	var active_scene := get_tree().current_scene
	print("BOOT_ROUTE_COMPLETED: ", active_scene.scene_file_path if active_scene else "NO_CURRENT_SCENE")


func _load_real() -> void:
	# Do not synchronously load every game scene during startup.
	# Scenes are loaded on demand when the player opens them.
	status.text = Loc.t("loading")
	bar.value = 20
	await get_tree().process_frame
	Fonts.ensure()
	bar.value = 70
	await get_tree().process_frame
	bar.value = 100
	print("BOOT_RESOURCES_READY")


func _route() -> void:
	# The cinematic intro is intentionally removed from the startup flow.
	# Keep legacy saves compatible while routing new players straight to setup/gameplay.
	if not GameState.intro_seen:
		GameState.intro_seen = true
		SaveSystem.save_game()
	if not GameState.kingdom_named:
		await App.open_initial_scene(App.NAME_KINGDOM)
	else:
		await App.open_initial_scene(App.TITLE)
