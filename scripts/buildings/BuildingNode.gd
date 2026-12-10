class_name BuildingNode
extends Node3D

var building_id: String = ""
var level: int = 0


func configure(id: String, lv: int, busy: bool) -> void:
	building_id = id
	level = lv
	set_meta("building_id", id)
	var vis := MeshFactory.make_building(id, lv)
	add_child(vis)
	if busy:
		var sc := MeshFactory.make_scaffold()
		sc.position.y = 0.05
		add_child(sc)
	var torch := MeshFactory.make_torch()
	torch.position = Vector3(1.4, 0, 1.2)
	add_child(torch)
	if lv > 0:
		var plate := MeshFactory.make_nameplate("%s  %d" % [Loc.building_name(id), lv])
		plate.position = Vector3(0, 3.4, 0)
		add_child(plate)
