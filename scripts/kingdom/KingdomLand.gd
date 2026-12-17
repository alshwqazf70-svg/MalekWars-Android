class_name KingdomLand
extends RefCounted

# Owned shelves grow out from the keep. The river/pond and the gate road remain
# public corridors at every stage; ownership alone is never placement permission.
const SHELVES := [Rect2(-14, -9, 28, 20), Rect2(-18, -12, 36, 26), Rect2(-21, -15, 42, 31), Rect2(-24, -18, 48, 36)]


static func owns(point: Vector3, district: int, margin := 0.0) -> bool:
	return SHELVES[clampi(district - 1, 0, 3)].grow(-margin).has_point(Vector2(point.x, point.z))


static func add_boundary(parent: Node3D, district: int) -> void:
	# Low stone survey marks expose the real placement boundary. One draw call,
	# no transparent territory overlay, physics bodies, lights or tick callbacks.
	var bounds: Rect2 = SHELVES[clampi(district - 1, 0, 3)]
	var points: Array[Vector3] = []
	for side in 4:
		var start := bounds.position
		var finish := bounds.position + Vector2(bounds.size.x, 0)
		match side:
			1:
				start = finish
				finish = bounds.end
			2:
				start = bounds.end
				finish = bounds.position + Vector2(0, bounds.size.y)
			3:
				start = bounds.position + Vector2(0, bounds.size.y)
				finish = bounds.position
		var steps := maxi(1, ceili(start.distance_to(finish) / 3.0))
		for step in steps:
			var p := start.lerp(finish, float(step) / float(steps))
			if absf(p.x) < 2.8 or not suitable(Vector3(p.x, 0, p.y), 0.2):
				continue
			points.append(Vector3(p.x, TerrainFactory.height_at(p.x, p.y, "kingdom") + 0.12, p.y))
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.10
	mesh.bottom_radius = 0.16
	mesh.height = 0.24
	mesh.radial_segments = 5
	mesh.material = MeshFactory.mat(Color(0.72, 0.66, 0.46), 0.0, 1.0)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = points.size()
	for i in points.size():
		batch.set_instance_transform(i, Transform3D(Basis.IDENTITY, points[i]))
	var marks := MultiMeshInstance3D.new()
	marks.name = "OwnedLandBoundary"
	marks.multimesh = batch
	marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(marks)


static func radius(id: String, level: int) -> float:
	return (5.3 if id == "castle" else (2.6 if id == "farm" else 2.0)) * ModelLibrary.building_scale(id, maxi(1, level))


static func suitable(point: Vector3, extent: float) -> bool:
	# Buildings stand on the level shelf; never hide bad placement by floating a
	# foundation above hills. Sample corners/edges as well as the centre.
	for x in [-extent, 0.0, extent]:
		for z in [-extent, 0.0, extent]:
			var p := point + Vector3(x, 0, z)
			if absf(TerrainFactory.height_at(p.x, p.z, "kingdom")) > 0.16 or TerrainFactory.slope_at(p.x, p.z, "kingdom") > 0.16:
				return false
			if absf(p.x - TerrainFactory.kingdom_river_x(p.z)) < 4.5 or Vector2(p.x - 12.8, p.z + 8.6).length() < 5.5:
				return false
	return true
