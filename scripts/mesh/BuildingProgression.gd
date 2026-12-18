class_name BuildingProgression
extends RefCounted

# Main masses survive low quality and batching. Each upgrade adds a usable
# architectural volume within the existing footprint, rather than a scale-only
# change or another collection of loose props. The original model stays intact.
static func add_architecture(root: Node3D, id: String, level: int, quality: String) -> void:
	if id in ["walls", "training_grounds"]:
		for index in range(1, level):
			var parapet := MeshFactory.add_box(root, Vector3(-1.4 + index * 0.28, 1.0 + index * 0.08, -0.8), Vector3(0.25, 0.55 + index * 0.08, 0.32), Color(0.66, 0.62, 0.52))
			parapet.name = "upgrade_defensive_merlon_%d" % index
		return
	var wood := ArtMaterials.wood(Color(0.47, 0.29, 0.15), quality)
	var stone := ArtMaterials.stone(Color(0.68, 0.62, 0.49), quality)
	var roof := ArtMaterials.roof(Color(0.37, 0.20, 0.17), quality)
	# Front porch -> side aisle -> masonry storey -> roofed rear wing ->
	# corner tower -> loft -> clerestory -> paired tower -> central cupola.
	var phases := [
		[Vector3(0, 0.95, 1.25), Vector3(0.95, 0.16, 0.85)],
		[Vector3(-1.10, 0.62, -0.55), Vector3(0.82, 1.24, 1.25)],
		[Vector3(-1.10, 1.50, -0.55), Vector3(0.82, 0.55, 1.25)],
		[Vector3(0.65, 0.80, -1.10), Vector3(1.30, 1.60, 0.70)],
		[Vector3(1.20, 1.30, -1.10), Vector3(0.56, 2.60, 0.56)],
		[Vector3(-1.05, 2.05, -0.30), Vector3(0.74, 0.60, 0.85)],
		[Vector3(0, 2.50, 0), Vector3(0.75, 0.65, 1.05)],
		[Vector3(-1.20, 1.48, -1.10), Vector3(0.56, 2.96, 0.56)],
		[Vector3(0, 3.15, -0.45), Vector3(0.78, 0.85, 0.78)],
	]
	for index in range(mini(level - 1, phases.size())):
		var at: Vector3 = phases[index][0]
		var size: Vector3 = phases[index][1]
		if id == "castle":
			at.z -= 0.5
			at.y += 1.5 if index >= 5 else 0.0
		var body := MeshFactory.add_box(root, at, size, Color(0.68, 0.62, 0.49))
		body.name = "upgrade_architecture_level_%d" % (index + 2)
		body.material_override = wood if index < 2 else stone
		body.set_meta("upgrade_level", index + 2)
		if index != 2:
			var cap := MeshFactory.add_prism(root, at + Vector3.UP * (size.y * 0.5 + 0.18), Vector3(size.x + 0.16, 0.36, size.z + 0.20), Color(0.37, 0.20, 0.17))
			cap.name = "upgrade_roof_level_%d" % (index + 2)
			cap.material_override = roof
		if index == 0:
			for side in [-1.0, 1.0]:
				var post := MeshFactory.add_box(root, at + Vector3(side * 0.42, -0.42, 0.30), Vector3(0.10, 0.82, 0.10), Color(0.47, 0.29, 0.15))
				post.material_override = wood
