class_name KingdomBridges
extends Node

var scene
var placing := false
var proposal := {}
var request_id := ""
var active_id := ""
var yaw := 0.0
var ghost: Node3D
var panel: VBoxContainer
var label: Label
var action: Button
var visuals := {}
var _stage := {}
var _ui_tick := 0.0
var _save_tick := 0.0
var approaches: Node3D

func setup(controller) -> void:
	scene = controller
	GameState.bridges_changed.connect(_changed)
	var hud_root: Control = scene.hud.get_child(0)
	var button := UIKit.gold_button("جسر", 60)
	button.name = "BuildWoodenBridge"
	button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	button.offset_left = -82
	button.offset_right = -12
	button.offset_top = 304
	button.offset_bottom = 360
	button.pressed.connect(begin)
	hud_root.add_child(button)
	panel = VBoxContainer.new()
	panel.name = "BridgePlacementControls"
	panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	panel.offset_left = 100
	panel.offset_right = -100
	panel.offset_top = 100
	panel.add_theme_constant_override("separation", 4)
	hud_root.add_child(panel)
	label = UIKit.label("", 17, UIKit.CREAM)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(row)
	action = UIKit.gold_button("بناء", 100)
	action.pressed.connect(confirm)
	row.add_child(action)
	var rotate := UIKit.gold_button("تدوير", 80)
	rotate.pressed.connect(func() -> void:
		if placing:
			yaw = -PI / 12.0 if yaw > 0.0 else yaw + PI / 12.0
			select(Vector3(TerrainFactory.kingdom_river_x(float(proposal.get("z", 0))), 0, float(proposal.get("z", 0))))
	)
	row.add_child(rotate)
	var cancel := UIKit.gold_button("إيقاف", 80)
	cancel.pressed.connect(stop)
	row.add_child(cancel)
	panel.hide()
	_changed()

func begin() -> void:
	if scene.modal.visible or TutorialDirector.is_active():
		return
	scene._cancel_king_order()
	var king: Node3D = scene._hero_actor("malik").get("n")
	if not is_instance_valid(king):
		return
	# Interrupted sites retain paid timber and progress, with an explicit resume.
	for id in GameState.bridges:
		var record: Dictionary = GameState.bridges[id]
		if record.state == "building":
			var a := BridgeRules.endpoint(record, -1)
			var b := BridgeRules.endpoint(record, 1)
			if minf(scene._flat_distance(king.position, a), scene._flat_distance(king.position, b)) <= 3.0:
				active_id = str(id)
				panel.show()
				return
	placing = true
	active_id = ""
	request_id = "bridge_%d_%d" % [Time.get_unix_time_from_system(), Time.get_ticks_usec()]
	panel.show()
	select(Vector3(TerrainFactory.kingdom_river_x(king.position.z), 0, king.position.z))
	if BridgeRules.validate(proposal, scene._worker_paths, scene.resource_nodes.nodes, GameState.bridges) != "":
		# Offer a real reachable site on the rugged river rather than leaving a
		# new player in an empty preview at an impossible cliff. Bounded one-shot
		# search; no pathfinding or placement scans run per frame.
		var best := {}
		var distance := INF
		for z in range(-35, 36, 2):
			var candidate := BridgeRules.propose(float(z), yaw, scene._worker_paths)
			if BridgeRules.validate(candidate, scene._worker_paths, scene.resource_nodes.nodes, GameState.bridges) != "":
				continue
			var bank := BridgeRules.endpoint(candidate, -1)
			var separation: float = scene._flat_distance(king.position, bank)
			if separation < distance and not scene._worker_paths.route(king.position, bank, 1.0).is_empty():
				best = candidate
				distance = separation
		if not best.is_empty():
			select(Vector3(float(best.x), 0, float(best.z)))
			scene.camera.focus = Vector3(float(best.x), float(best.deck_y), float(best.z))
			scene.camera.distance = 24.0
			scene.camera._apply()

func select(point: Vector3) -> void:
	if not placing:
		return
	scene._refresh_worker_navigation()
	proposal = BridgeRules.propose(point.z, yaw, scene._worker_paths)
	if absf(point.x - TerrainFactory.kingdom_river_x(point.z)) > 9.0:
		proposal = {}
	if is_instance_valid(ghost):
		ghost.queue_free()
	var reason := BridgeRules.validate(proposal, scene._worker_paths, scene.resource_nodes.nodes, GameState.bridges)
	if not proposal.is_empty():
		ghost = BridgeVisual.make(proposal, true, reason == "")
		scene.world.add_child(ghost)
	label.text = reason if reason != "" else "جسر %.1f م — %d خشب\nاقترب بالملك من الطرف ثم أكد البناء" % [proposal.length, BridgeRules.cost(float(proposal.length))]
	action.text = "بناء"

func confirm() -> void:
	if not placing:
		return
	var king: Node3D = scene._hero_actor("malik").get("n")
	if not is_instance_valid(king):
		return
	var reason := GameState.begin_bridge(request_id, proposal, scene._worker_paths, scene.resource_nodes.nodes, king.position)
	if reason != "":
		if reason == "اقترب بالملك من طرف الجسر للبناء":
			for side in [-1.0, 1.0]:
				var bank := BridgeRules.endpoint(proposal, side)
				if not scene._worker_paths.route(king.position, bank, 1.0).is_empty():
					scene._command_hero(bank)
					scene._toast("الملك يتجه إلى الضفة — أكد البناء بعد وصوله")
					return
		scene._toast(reason)
		return
	active_id = request_id
	placing = false
	if is_instance_valid(ghost):
		ghost.queue_free()
	scene._stop_king_motion()

func stop() -> void:
	placing = false
	active_id = ""
	proposal = {}
	if is_instance_valid(ghost):
		ghost.queue_free()
	if is_instance_valid(panel):
		panel.hide()
	if is_instance_valid(scene):
		scene._stop_harvest_pose(scene._hero_actor("malik"))
	SaveSystem.save_game()

func _changed() -> void:
	for id in visuals.keys():
		if not GameState.bridges.has(id):
			if is_instance_valid(visuals[id]):
				visuals[id].queue_free()
			visuals.erase(id)
			_stage.erase(id)
	for id in GameState.bridges:
		_refresh_visual(str(id))
	scene._worker_path_sig = ""
	scene._refresh_worker_navigation()
	_rebuild_approaches()

func _rebuild_approaches() -> void:
	if is_instance_valid(approaches):
		scene.world.remove_child(approaches)
		approaches.queue_free()
	approaches = Node3D.new()
	approaches.name = "BridgeApproachRoads"
	scene.world.add_child(approaches)
	for record in GameState.bridges.values():
		if record.state != "complete":
			continue
		var route: Array[Vector3] = scene._worker_paths.route(Vector3(0, 0, 8), BridgeRules.endpoint(record, -1), 0.5)
		if route.size() < 2:
			continue
		var start := route[0]
		for i in range(1, route.size()):
			var finish := route[i]
			if i + 1 < route.size() and (finish - route[i - 1]).normalized().is_equal_approx((route[i + 1] - finish).normalized()):
				continue
			approaches.add_child(TerrainFactory.make_land_path(start, finish, 1.65, GameState.quality()))
			start = finish
	StaticBatcher.batch_static(approaches)

func _refresh_visual(id: String) -> void:
	var record: Dictionary = GameState.bridges[id]
	var stage := 6 if record.state == "complete" else mini(5, int(float(record.work) / (float(record.length) * BridgeRules.SECONDS_PER_METRE) * 6))
	if int(_stage.get(id, -1)) == stage:
		return
	_stage[id] = stage
	if is_instance_valid(visuals.get(id)):
		visuals[id].queue_free()
	var model := BridgeVisual.make(record)
	scene.world.add_child(model)
	visuals[id] = model

func _process(delta: float) -> void:
	if active_id == "" or not GameState.bridges.has(active_id):
		return
	var actor: Dictionary = scene._hero_actor("malik")
	var king: Node3D = actor.get("n")
	if not is_instance_valid(king):
		return
	if scene._stick_held or bool(actor.get("commanded", false)) or scene.modal.visible:
		stop()
		return
	var record: Dictionary = GameState.bridges[active_id]
	if record.state == "complete":
		scene._toast("اكتمل الجسر — العبور متاح الآن")
		stop()
		return
	if GameState.work_bridge(active_id, delta, king.position):
		var animator: HarvestAnimator = scene._harvest_animator(actor)
		if animator != null and (not animator.active or animator.kind != HarvestAnimator.KIND_BUILD):
			animator.start(HarvestAnimator.KIND_BUILD)
	else:
		stop()
		return
	_ui_tick -= delta
	_save_tick += delta
	if _ui_tick <= 0:
		_ui_tick = 0.2
		label.text = "بناء الجسر %d٪ — الخشب مدفوع\nالإيقاف يحفظ العمل لاستئنافه قرب الضفة" % int(float(record.work) / (float(record.length) * BridgeRules.SECONDS_PER_METRE) * 100)
		action.text = "جارٍ البناء"
		_refresh_visual(active_id)
	if _save_tick >= 3.0:
		_save_tick = 0.0
		SaveSystem.save_game()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED] and is_instance_valid(scene):
		stop()
