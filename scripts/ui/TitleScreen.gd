extends Node3D

var rng := RandomNumberGenerator.new()
var keep: Node3D


func _ready() -> void:
	rng.seed = GameState.runtime_seed("title")
	MeshFactory.set_quality(GameState.quality())
	# Put the interactive menu on screen before constructing the decorative 3D
	# background. On slower phones, world generation must not hide all controls.
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.apply(root)
	layer.add_child(root)
	# Keep every title/menu label readable over the animated 3D castle.
	# PanelContainer uses the shared dark teal + gold theme from UIKit.
	var menu_panel := UIKit.panel()
	menu_panel.set_anchors_preset(Control.PRESET_CENTER)
	# Fit the menu to the actual Android viewport instead of assuming 1280x720.
	# A scrollable content area keeps every option reachable on short landscape screens.
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var panel_width := minf(572.0, viewport_size.x - 24.0)
	var panel_height := minf(504.0, viewport_size.y - 24.0)
	menu_panel.offset_left = -panel_width * 0.5
	menu_panel.offset_right = panel_width * 0.5
	menu_panel.offset_top = -panel_height * 0.5
	menu_panel.offset_bottom = panel_height * 0.5
	root.add_child(menu_panel)
	var menu_scroll := ScrollContainer.new()
	menu_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	menu_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	menu_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	menu_panel.add_child(menu_scroll)
	var v := UIKit.vbox(12)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_scroll.add_child(v)
	v.add_child(UIKit.title(Loc.t("app_title")))
	v.add_child(UIKit.label(Loc.t("subtitle"), 18, UIKit.CREAM))
	v.add_child(UIKit.label(Loc.t("new_game_hint"), 15))
	v.add_child(UIKit.label(GameState.player_name, 16, UIKit.GOLD))
	var play := UIKit.gold_button(Loc.t("play"))
	UIKit.bind_tap(play, _go_kingdom)
	v.add_child(play)
	var gal := UIKit.gold_button(Loc.t("gallery"))
	UIKit.bind_tap(gal, func() -> void:
		AudioManager.play_click()
		App.go_gallery()
	)
	v.add_child(gal)
	if UnlockManager.is_open("campaign"):
		var camp := UIKit.gold_button(Loc.t("campaign"))
		UIKit.bind_tap(camp, _go_campaign)
		v.add_child(camp)
	if UnlockManager.is_open("world"):
		var world_b := UIKit.gold_button(Loc.t("world"))
		UIKit.bind_tap(world_b, _go_world)
		v.add_child(world_b)
	var settings_btn := UIKit.gold_button(Loc.t("settings"))
	UIKit.bind_tap(settings_btn, func() -> void:
		AudioManager.play_click()
		App.go_settings()
	)
	v.add_child(settings_btn)
	var qn := Loc.t("quality_med")
	if GameState.quality() == "low":
		qn = Loc.t("quality_low")
	elif GameState.quality() == "high":
		qn = Loc.t("quality_high")
	var q := UIKit.gold_button("%s: %s" % [Loc.t("quality"), qn])
	UIKit.bind_tap(q, _cycle_quality)
	v.add_child(q)
	print("TITLE_MENU_UI_READY")
	await get_tree().create_timer(0.5).timeout
	_build_title_world()


func _build_title_world() -> void:
	if not is_inside_tree():
		return
	var world := Node3D.new()
	add_child(world)
	EnvironmentBuilder.build(world, "kingdom", Vector2(22, 18), GameState.quality(), rng)
	keep = MeshFactory.make_building("castle", 4)
	keep.position = Vector3(0, 0, 0)
	world.add_child(keep)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 40
	cam.position = Vector3(10, 14, 16)
	add_child(cam)
	cam.look_at(Vector3(0, 1.5, 0), Vector3.UP)
	cam.make_current()


func _go_kingdom() -> void:
	AudioManager.play_click()
	App.go_kingdom()


func _go_campaign() -> void:
	AudioManager.play_click()
	App.go_campaign()


func _go_world() -> void:
	AudioManager.play_click()
	App.go_world()


func _cycle_quality() -> void:
	AudioManager.play_click()
	var cur := GameState.quality()
	GameState.settings["quality"] = "med" if cur == "low" else ("high" if cur == "med" else "low")
	SaveSystem.request_save()
	get_tree().reload_current_scene()


func _process(delta: float) -> void:
	if keep:
		keep.rotation.y += delta * 0.12
