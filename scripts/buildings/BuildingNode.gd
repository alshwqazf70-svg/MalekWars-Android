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
		# These progression models also work when optional Kenney assets are absent.
		vis = ModelLibrary.building(id, lv, GameState.quality())
	else:
		vis = MeshFactory.make_building(id, lv)
	add_child(vis)
	if busy:
		var sc := MeshFactory.make_scaffold()
		sc.position.y = 0.05
		add_child(sc)
		var worker := MeshFactory.make_builder()
		worker.position = Vector3(-1.15, 0, 1.05)
		add_child(worker)
		if lv > 0:
			var worker_b := MeshFactory.make_builder()
			worker_b.position = Vector3(1.05, 0, -0.85)
			worker_b.rotation_degrees.y = 140.0
			add_child(worker_b)
	if lv > 0:
		if not starter_mode:
			var torch := MeshFactory.make_torch()
			torch.position = Vector3(1.4, 0, 1.2)
			add_child(torch)
		var plate := MeshFactory.make_nameplate("%s  %d" % [Loc.building_name(id), lv])
		plate.position = Vector3(0, 2.25 if starter_mode and id == "castle" else (3.85 if id == "castle" else 3.15), 0)
		add_child(plate)
