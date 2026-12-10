extends Node3D

var page := 0
const KEYS := ["intro_1", "intro_2", "intro_3", "intro_4"]
var body: Label
var keep: Node3D


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	MeshFactory.set_quality(GameState.quality())
	var world := Node3D.new()
	add_child(world)
	EnvironmentBuilder.build(world, "kingdom", Vector2(18, 14), "low", rng)
	keep = MeshFactory.make_building("castle", 3)
	world.add_child(keep)
	var cam := Camera3D.new()
	cam.fov = 40
	cam.position = Vector3(11, 13, 15)
	add_child(cam)
	cam.look_at(Vector3(0, 1.4, 0), Vector3.UP)
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	# The full-screen root is only a layout container; let touch input reach its buttons.
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.apply(root)
	layer.add_child(root)
	var panel := UIKit.panel()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 18
	panel.offset_right = -18
	panel.offset_top = -320
	panel.offset_bottom = -24
	root.add_child(panel)
	var v := UIKit.vbox(10)
	panel.add_child(v)
	v.add_child(UIKit.title(Loc.t("app_title")))
	body = UIKit.label(Loc.t(KEYS[0]), 16)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(body)
	var row := UIKit.hbox(10)
	var skip := UIKit.gold_button(Loc.t("skip"), 140)
	skip.pressed.connect(_finish)
	row.add_child(skip)
	var nxt := UIKit.gold_button(Loc.t("continue"), 160)
	nxt.pressed.connect(_next)
	row.add_child(nxt)
	v.add_child(row)


func _process(delta: float) -> void:
	if keep:
		keep.rotation.y += delta * 0.15


func _next() -> void:
	AudioManager.play_click()
	page += 1
	if page >= KEYS.size():
		_finish()
		return
	body.text = Loc.t(KEYS[page])


func _finish() -> void:
	GameState.intro_seen = true
	SaveSystem.save_game()
	if not GameState.kingdom_named:
		App.go_name()
	else:
		App.go_title()
