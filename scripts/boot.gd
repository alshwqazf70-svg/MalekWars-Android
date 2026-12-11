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
	await _load_real()
	App.setup()
	SaveSystem.load_game()
	await _route()
	var active_scene := get_tree().current_scene
	print("BOOT_ROUTE_COMPLETED: ", active_scene.scene_file_path if active_scene else "NO_CURRENT_SCENE")


func _load_real() -> void:
	var packs := [
		"res://scenes/title.tscn",
		"res://scenes/name_kingdom.tscn",
		"res://scenes/kingdom.tscn",
		"res://scenes/battle.tscn",
		"res://scenes/campaign.tscn",
		"res://scenes/world_map.tscn",
		"res://scenes/gallery.tscn",
		"res://assets/fonts/NotoSansArabic-Regular.ttf",
		"res://assets/fonts/NotoSansArabic-Bold.ttf",
	]
	var n := packs.size()
	for i in n:
		status.text = Loc.t("loading")
		bar.value = 100.0 * float(i) / float(n)
		var res = load(packs[i])
		if res == null:
			push_warning("تعذر تحميل %s" % packs[i])
		await get_tree().process_frame
	bar.value = 100


func _route() -> void:
	# The cinematic intro is intentionally removed from the startup flow.
	# Keep legacy saves compatible while routing new players straight to setup/gameplay.
	if not GameState.intro_seen:
		GameState.intro_seen = true
		SaveSystem.save_game()
	if not GameState.kingdom_named:
		await App._change(App.NAME_KINGDOM)
	else:
		await App._change(App.TITLE)
