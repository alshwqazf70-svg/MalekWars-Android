extends Node3D

var page := 0
const KEYS := ["intro_1", "intro_2", "intro_3", "intro_4"]
var body: Label
var keep: Node3D
var _busy := false


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	MeshFactory.set_quality(GameState.quality())
	var world := Node3D.new()
	add_child(world)
	EnvironmentBuilder.build(world, "kingdom", Vector2(18, 14), GameState.quality(), rng)
	keep = MeshFactory.make_building("castle", 4)
	world.add_child(keep)
	var cam := Camera3D.new()
	cam.fov = 38
	cam.position = Vector3(14, 11, 18)
	add_child(cam)
	cam.look_at(Vector3(0, 2.2, 0), Vector3.UP)
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.apply(root)
	layer.add_child(root)
	var panel := UIKit.panel()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 12
	panel.offset_right = -12
	panel.offset_top = -188
	panel.offset_bottom = -8
	root.add_child(panel)
	var v := UIKit.vbox(6)
	panel.add_child(v)
	var head := UIKit.label(Loc.t("app_title"), 18, UIKit.GOLD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	body = UIKit.label(Loc.t(KEYS[0]), 15)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(body)
	var row := UIKit.hbox(10)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var skip := UIKit.gold_button(Loc.t("skip"), 150)
	skip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.bind_tap(skip, _finish)
	row.add_child(skip)
	var nxt := UIKit.gold_button(Loc.t("continue"), 170)
	nxt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.bind_tap(nxt, _next)
	row.add_child(nxt)
	v.add_child(row)


func _process(delta: float) -> void:
	if keep:
		keep.rotation.y += delta * 0.12


func _next() -> void:
	if _busy:
		return
	AudioManager.play_click()
	page += 1
	if page >= KEYS.size():
		_finish()
		return
	body.text = Loc.t(KEYS[page])


func _finish() -> void:
	if _busy:
		return
	_busy = true
	AudioManager.play_click()
	GameState.intro_seen = true
	SaveSystem.save_game()
	if not GameState.kingdom_named:
		App.go_name()
	else:
		App.go_title()
