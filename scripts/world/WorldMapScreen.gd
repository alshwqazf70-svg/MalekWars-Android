extends Node3D

var camera: IsoCamera
var hud: CanvasLayer
var modal: Control
var rng := RandomNumberGenerator.new()
var status_lbl: Label


func _ready() -> void:
	rng.randomize()
	MeshFactory.set_quality(GameState.quality())
	var world := Node3D.new()
	add_child(world)
	EnvironmentBuilder.build(world, "meadow", Vector2(48, 40), GameState.quality(), rng)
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
		var occ := bool(GameState.occupied.get(node["id"], false))
		var flag := MeshFactory.make_flag(MeshFactory.PLAYER if occ else MeshFactory.ENEMY)
		flag.position = vis.position + Vector3(1.2, 0, 0)
		world.add_child(flag)
	camera = IsoCamera.new()
	camera.distance = 40.0
	camera.bounds = Rect2(-44, -36, 88, 72)
	add_child(camera)
	camera.world_tapped.connect(_on_tap)
	_hud()
	GameState.marches_changed.connect(_refresh_status)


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
	back.pressed.connect(_go_kingdom)
	root.add_child(back)
	var title := UIKit.title(Loc.t("world"))
	title.position = Vector2(140, 72)
	root.add_child(title)
	status_lbl = UIKit.label("", 16, UIKit.GOLD)
	status_lbl.position = Vector2(20, 130)
	root.add_child(status_lbl)
	modal = Control.new()
	modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal.visible = false
	root.add_child(modal)
	_refresh_status()


func _go_kingdom() -> void:
	App.go_kingdom()


func _refresh_status() -> void:
	if status_lbl == null:
		return
	if GameState.has_active_march():
		for m in GameState.marches:
			var st := str(m.get("status", ""))
			if st == "marching":
				var left := int(float(m.get("arrive", 0)) - GameState.now())
				status_lbl.text = "%s — %s %d%s" % [Loc.t("marching"), Loc.t("eta"), maxi(0, left), Loc.t("seconds")]
				return
			if st == "arrived":
				status_lbl.text = Loc.t("arrived")
				return
			if st == "in_battle":
				status_lbl.text = Loc.t("start_battle")
				return
	status_lbl.text = Loc.t("idle")


func _process(_d: float) -> void:
	_refresh_status()


func _on_tap(point: Vector3) -> void:
	var best := ""
	var best_d := 3.4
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
	if id == "home":
		return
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
	dim.gui_input.connect(_on_dim)
	modal.add_child(dim)
	var panel := UIKit.panel()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -260
	panel.offset_right = 260
	panel.offset_top = -240
	panel.offset_bottom = 240
	modal.add_child(panel)
	var v := UIKit.vbox(8)
	panel.add_child(v)
	v.add_child(UIKit.title(str(node.get("name_ar", id))))
	var occ := bool(GameState.occupied.get(id, false))
	v.add_child(UIKit.label(Loc.t("occupied") if occ else Loc.t("neutral"), 14))
	var m := GameState.active_march_for_node(id)
	if not m.is_empty():
		var st := str(m.get("status", ""))
		if st == "marching":
			var left := int(float(m.get("arrive", 0)) - GameState.now())
			v.add_child(UIKit.label("%s %d%s" % [Loc.t("eta"), maxi(0, left), Loc.t("seconds")], 15, UIKit.GOLD))
		elif st == "arrived":
			var fight := UIKit.gold_button(Loc.t("start_battle"))
			fight.pressed.connect(_start_arrived.bind(str(m.get("id", ""))))
			v.add_child(fight)
		elif st == "in_battle":
			v.add_child(UIKit.label(Loc.t("wait_arrive"), 14))
	else:
		var stage_id := str(node.get("stage", ""))
		if stage_id != "" and Catalog.stages.has(stage_id):
			if not GameState.is_stage_unlocked(stage_id) and not occ:
				v.add_child(UIKit.label(Loc.t("locked"), 15))
			var send := UIKit.gold_button(Loc.t("send"))
			send.pressed.connect(_send_to.bind(id))
			v.add_child(send)
		elif node.has("reward") and occ:
			v.add_child(UIKit.label(Loc.t("occupied"), 14))
	var close := UIKit.gold_button(Loc.t("close"))
	close.pressed.connect(_close_modal)
	v.add_child(close)


func _on_dim(_ev: InputEvent) -> void:
	if _ev is InputEventMouseButton and _ev.pressed:
		_close_modal()
	elif _ev is InputEventScreenTouch and _ev.pressed:
		_close_modal()


func _close_modal() -> void:
	modal.visible = false
	modal.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _send_to(node_id: String) -> void:
	AudioManager.play_click()
	if GameState.has_active_march():
		_toast(Loc.t("no_march"))
		return
	if GameState.total_army() <= 0:
		_toast(Loc.t("no_army"))
		return
	var comp := {}
	for k in GameState.army.keys():
		var n := GameState.available_army(str(k))
		if n > 0:
			comp[k] = n
	var mid := GameState.start_march(node_id, comp, GameState.selected_heroes.duplicate())
	if mid == "":
		_toast(Loc.t("no_march"))
		return
	_close_modal()
	_toast(Loc.t("marching"))


func _start_arrived(mid: String) -> void:
	var m := GameState.begin_march_battle(mid)
	if m.is_empty():
		_toast(Loc.t("wait_arrive"))
		return
	App.go_battle({
		"stage_id": str(m.get("stage_id", "c1s1")),
		"player": m.get("army", {}),
		"heroes": m.get("heroes", []),
		"march_id": mid,
	})


func _toast(msg: String) -> void:
	var l := UIKit.label(msg, 16, UIKit.GOLD)
	l.position = Vector2(24, 180)
	hud.add_child(l)
	var tw := create_tween()
	tw.tween_interval(1.4)
	tw.tween_property(l, "modulate:a", 0.0, 0.3)
	tw.tween_callback(l.queue_free)
