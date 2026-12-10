extends Node3D

var camera: IsoCamera
var tokens: Dictionary = {}
var hud: CanvasLayer
var modal: Control
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	MeshFactory.set_quality(GameState.quality())
	var world := Node3D.new()
	add_child(world)
	EnvironmentBuilder.build(world, "meadow", Vector2(40, 32), GameState.quality(), rng)
	for node in Catalog.world_nodes:
		var pos: Vector2 = node["pos"]
		var kind := str(node.get("kind", "village"))
		var vis: Node3D
		match kind:
			"castle":
				vis = MeshFactory.make_building("castle", GameState.building_level("castle"))
			"fort":
				vis = MeshFactory.make_building("walls", 4)
			"monster", "boss":
				vis = MeshFactory.make_monster("dragon" if kind == "boss" else "wolf")
			"resource":
				vis = MeshFactory.make_building("gold_mine", 2)
			_:
				vis = MeshFactory.make_building("farm", 2)
		vis.position = Vector3(pos.x, 0, pos.y)
		vis.set_meta("node_id", str(node["id"]))
		world.add_child(vis)
		var flag := MeshFactory.make_flag(MeshFactory.PLAYER if bool(GameState.occupied.get(node["id"], false)) else MeshFactory.ENEMY)
		flag.position = vis.position + Vector3(1.2, 0, 0)
		world.add_child(flag)
		tokens[str(node["id"])] = vis
	camera = IsoCamera.new()
	camera.distance = 36.0
	camera.bounds = Rect2(-36, -28, 72, 56)
	add_child(camera)
	camera.world_tapped.connect(_on_tap)
	_hud()


func _hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.apply(root)
	hud.add_child(root)
	var bar := ResourceBar.new()
	root.add_child(bar)
	var back := UIKit.gold_button(Loc.t("back"), 110)
	back.position = Vector2(16, 70)
	back.pressed.connect(func(): App.go_kingdom())
	root.add_child(back)
	var title := UIKit.title(Loc.t("world"))
	title.position = Vector2(140, 72)
	root.add_child(title)
	modal = Control.new()
	modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal.visible = false
	root.add_child(modal)


func _on_tap(point: Vector3) -> void:
	var best := ""
	var best_d := 3.2
	for node in Catalog.world_nodes:
		var pos: Vector2 = node["pos"]
		var d := Vector2(pos.x, pos.y).distance_to(Vector2(point.x, point.z))
		if d < best_d:
			best_d = d
			best = str(node["id"])
	if best != "":
		AudioManager.play_click()
		_open_node(best)


func _open_node(id: String) -> void:
	var node := {}
	for n in Catalog.world_nodes:
		if str(n["id"]) == id:
			node = n
			break
	if node.is_empty():
		return
	for c in modal.get_children():
		c.queue_free()
	modal.visible = true
	modal.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := UIKit.dimmer()
	dim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed:
			modal.visible = false
			modal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	)
	modal.add_child(dim)
	var panel := UIKit.panel()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -240
	panel.offset_right = 240
	panel.offset_top = -180
	panel.offset_bottom = 180
	modal.add_child(panel)
	var v := UIKit.vbox(8)
	panel.add_child(v)
	v.add_child(UIKit.title(str(node.get("name_%s" % Loc.lang, id))))
	v.add_child(UIKit.label(str(node.get("kind", "")), 14))
	var stage_id := str(node.get("stage", ""))
	if stage_id != "" and Catalog.stages.has(stage_id):
		var go := UIKit.gold_button(Loc.t("march"))
		go.pressed.connect(func():
			AudioManager.play_click()
			GameState.occupied[id] = true
			SaveSystem.save_game()
			App.go_battle({"stage_id": stage_id})
		)
		v.add_child(go)
	elif node.has("reward"):
		var collect := UIKit.gold_button(Loc.t("gold"))
		collect.pressed.connect(func():
			var rw: Dictionary = node["reward"]
			EconomyMath.add_res(GameState.resources, rw)
			GameState.resources_changed.emit()
			SaveSystem.save_game()
			modal.visible = false
		)
		v.add_child(collect)
	var close := UIKit.gold_button(Loc.t("close"))
	close.pressed.connect(func():
		modal.visible = false
		modal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	)
	v.add_child(close)
