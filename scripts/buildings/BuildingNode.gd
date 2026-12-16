class_name BuildingNode
extends Node3D

var building_id: String = ""
var level: int = 0


func configure(id: String, lv: int, busy: bool, starter_mode := false) -> void:
	building_id = id
	level = lv
	set_meta("building_id", id)
	var vis: Node3D
	if starter_mode and id == "castle" and lv <= 1:
		vis = ModelLibrary.starter_keep()
	elif id in ["castle", "barracks"] and lv > 0:
		vis = ModelLibrary.building(id, lv, GameState.quality())
	else:
		vis = MeshFactory.make_building(id, lv)
	add_child(vis)
	var lv_scale := ModelLibrary.building_scale(id, maxi(lv, 1))
	if busy:
		var sc := MeshFactory.make_scaffold()
		sc.position.y = 0.05
		sc.scale = Vector3(lv_scale, 1.0, lv_scale)
		add_child(sc)
		var worker := MeshFactory.make_builder()
		worker.position = Vector3(-1.15 * lv_scale, 0, 1.05 * lv_scale)
		add_child(worker)
		if lv > 0:
			var worker_b := MeshFactory.make_builder()
			worker_b.position = Vector3(1.05 * lv_scale, 0, -0.85 * lv_scale)
			worker_b.rotation_degrees.y = 140.0
			add_child(worker_b)
	if lv > 0:
		if not starter_mode:
			var torch := MeshFactory.make_torch()
			torch.position = Vector3(1.4 * lv_scale, 0, 1.2 * lv_scale)
			add_child(torch)
		var plate := MeshFactory.make_nameplate("%s  %d" % [Loc.building_name(id), lv])
		var top_y := _building_top_y(vis, id, lv, starter_mode)
		plate.position = Vector3(0, top_y + 0.65, 0)
		add_child(plate)


func _building_top_y(vis: Node3D, id: String, lv: int, starter_mode: bool) -> float:
	# Measured, not guessed: every level has a different footprint and height, so
	# a fixed 3.15 m plate used to end up buried inside warehouses, hero halls and
	# the academy. Measure the built model and fall back to a per-id estimate only
	# if it has no readable meshes.
	if starter_mode and id == "castle":
		return 2.25
	var top := -INF
	for child in vis.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var xf := _relative_transform(mi, vis)
		var aabb := mi.get_aabb()
		var base := aabb.position
		var size := aabb.size
		for corner in 8:
			var point := base + Vector3(
				size.x * float(corner & 1),
				size.y * float((corner >> 1) & 1),
				size.z * float((corner >> 2) & 1)
			)
			top = maxf(top, (xf * point).y)
	if top <= -INF:
		return _estimated_top_y(id, lv)
	return top


func _relative_transform(node: Node3D, root: Node3D) -> Transform3D:
	var xf := node.transform
	var parent := node.get_parent()
	while parent != null:
		if parent is Node3D:
			xf = (parent as Node3D).transform * xf
		if parent == root:
			break
		parent = parent.get_parent()
	return xf


func _estimated_top_y(id: String, lv: int) -> float:
	var growth := float(mini(maxi(lv, 1), 10))
	match id:
		"castle":
			return 4.2 + 0.30 * growth
		"hero_hall", "academy", "watchtower":
			return 3.6 + 0.22 * growth
		"warehouse", "hospital":
			return 3.2 + 0.18 * growth
		"barracks":
			return 3.0 + 0.20 * growth
		_:
			return 2.8 + 0.12 * growth
