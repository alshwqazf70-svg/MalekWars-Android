extends Node3D

var rng := RandomNumberGenerator.new()
var keep: Node3D


func _ready() -> void:
	rng.randomize()
	MeshFactory.set_quality(GameState.quality())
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
	cam.look_at(Vector3(0, 1.5, 0), Vector3.UP)
	add_child(cam)
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	UIKit.apply(root)
	layer.add_child(root)
	var v := UIKit.vbox(14)
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.offset_left = -260
	v.offset_right = 260
	v.offset_top = -280
	v.offset_bottom = 320
	root.add_child(v)
	v.add_child(UIKit.title(Loc.t("app_title")))
	v.add_child(UIKit.label(Loc.t("subtitle"), 18, UIKit.CREAM))
	v.add_child(UIKit.label(Loc.t("new_game_hint"), 15))
	var play := UIKit.gold_button(Loc.t("play"))
	play.pressed.connect(func():
		AudioManager.play_click()
		App.go_kingdom()
	)
	v.add_child(play)
	var camp := UIKit.gold_button(Loc.t("campaign"))
	camp.pressed.connect(func():
		AudioManager.play_click()
		App.go_campaign()
	)
	v.add_child(camp)
	var world_b := UIKit.gold_button(Loc.t("world"))
	world_b.pressed.connect(func():
		AudioManager.play_click()
		App.go_world()
	)
	v.add_child(world_b)
	var lang := UIKit.gold_button("عربي  |  English")
	lang.pressed.connect(func():
		AudioManager.play_click()
		Loc.set_lang("en" if Loc.lang == "ar" else "ar")
		get_tree().reload_current_scene()
	)
	v.add_child(lang)
	var q := UIKit.gold_button("%s: %s" % [Loc.t("quality"), GameState.quality()])
	q.pressed.connect(func():
		AudioManager.play_click()
		var cur := GameState.quality()
		GameState.settings["quality"] = "med" if cur == "low" else ("high" if cur == "med" else "low")
		SaveSystem.save_game()
		App._apply_quality()
		get_tree().reload_current_scene()
	)
	v.add_child(q)


func _process(delta: float) -> void:
	if keep:
		keep.rotation.y += delta * 0.12
