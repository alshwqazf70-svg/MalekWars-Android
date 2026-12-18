class_name KingdomGrowth
extends RefCounted

# Civic buildings are derived scenery, never economic producers or saved slots.
# A relocated production building takes precedence over a civic site. The same
# hulls and navigation footprints exist at all quality presets.
const SITES := [
	Vector3(-19, 0, -2), Vector3(-18, 0, -13), Vector3(-13, 0, -13), Vector3(-8, 0, -13),
	Vector3(-19, 0, 11), Vector3(-14, 0, 12), Vector3(-9, 0, 12), Vector3(-5, 0, -16),
	Vector3(5, 0, 14), Vector3(9, 0, 14), Vector3(13, 0, 14), Vector3(17, 0, 14),
	Vector3(-19, 0, -17), Vector3(-14, 0, -17), Vector3(-9, 0, -17), Vector3(3, 0, -16),
]

static func milestone(level: int) -> int:
	return 10 if level >= 10 else (6 if level >= 6 else (3 if level >= 3 else 1))


static func plan(level: int, occupied: Array, resources: Array) -> Array:
	var stage := milestone(level)
	var count := 16 if stage == 10 else (8 if stage == 6 else (4 if stage == 3 else 0))
	var sites: Array = []
	for i in count:
		var at: Vector3 = SITES[i]
		var rect := Rect2(Vector2(at.x - 1.65, at.z - 1.50), Vector2(3.30, 3.0))
		var clear := true
		for obstacle in occupied:
			if rect.grow(0.8).intersects(obstacle):
				clear = false
		for resource in resources:
			var pos: Vector3 = resource.get("pos", Vector3.ZERO)
			if rect.grow(1.2).has_point(Vector2(pos.x, pos.z)):
				clear = false
		# Existing hamlets and their gates remain usable.
		for home in [Vector2(-20, -8.5), Vector2(-20, 5.5), Vector2(20, -8.5), Vector2(20, 5.5), Vector2(-9.5, -19), Vector2(9.5, -19)]:
			if rect.grow(2.0).has_point(home):
				clear = false
		if not clear:
			continue
		if absf(at.x - TerrainFactory.kingdom_river_x(at.z)) < 6.0 or Vector2(at.x - 12.8, at.z + 8.6).length() < 7.0:
			continue
		var height := TerrainFactory.height_at(at.x, at.z, "kingdom")
		if TerrainFactory.slope_at(at.x, at.z, "kingdom") > 0.32:
			continue
		at.y = height
		sites.append({"index": i, "position": at, "rect": rect, "door": at + Vector3(0, 0, 2.3), "stage": stage})
	return sites


static func obstacles(sites: Array) -> Array:
	var result: Array = []
	for site in sites:
		result.append({"rect": site.rect})
	return result


static func build(parent: Node3D, sites: Array, quality: String, planner: KingdomPathPlanner) -> void:
	var district := Node3D.new()
	district.name = "CivicDistricts"
	parent.add_child(district)
	var streets := {}
	for site in sites:
		var route := planner.route(Vector3(0, 0, 8), site.door, 0.4)
		# Only inhabit houses that workers and the king can actually reach.
		if route.is_empty():
			continue
		var home := _house(int(site.index), int(site.stage), quality)
		home.name = "CivicHome_%02d" % int(site.index)
		home.position = site.position
		district.add_child(home)
		home.set_meta("door", site.door)
		# Collapse collinear grid edges before making terrain-following streets.
		var start: Vector3 = route[0]
		for j in range(1, route.size()):
			var finish: Vector3 = route[j]
			if j + 1 < route.size():
				var before: Vector3 = route[j - 1]
				var after: Vector3 = route[j + 1]
				if Vector2(finish.x - before.x, finish.z - before.z).normalized().is_equal_approx(Vector2(after.x - finish.x, after.z - finish.z).normalized()):
					continue
			var key := "%s:%s" % [str(start), str(finish)]
			if not streets.has(key):
				var road := TerrainFactory.make_land_path(start, finish, 1.6, quality)
				road.name = "CivicStreet"
				district.add_child(road)
				streets[key] = true
			start = finish
	# Shared palette merges dozens of houses into a bounded set of draw calls.
	StaticBatcher.batch_static(district)


static func _house(index: int, stage: int, quality: String) -> Node3D:
	var home := Node3D.new()
	var stone := ArtMaterials.stone(Color(0.78, 0.73, 0.61), quality)
	var plaster := MeshFactory.mat(Color(0.82, 0.72, 0.52) if index % 2 == 0 else Color(0.72, 0.76, 0.67), 0.0, 0.95)
	var wood := ArtMaterials.wood(Color(0.58, 0.41, 0.26), quality)
	var roof := ArtMaterials.roof(Color(0.65, 0.44, 0.31) if index % 2 == 0 else Color(0.42, 0.58, 0.61), quality)
	var dark := MeshFactory.mat(Color(0.19, 0.24, 0.22), 0.0, 1.0)
	var height := 2.65 if stage >= 6 else 1.75
	_part(home, Vector3(0, 0.12, 0), Vector3(3.0, 0.32, 2.7), stone)
	_part(home, Vector3(0, height * 0.5 + 0.2, 0), Vector3(2.65, height, 2.35), plaster)
	var pitch := MeshFactory.add_prism(home, Vector3(0, height + 0.58, 0), Vector3(3.05, 1.05, 2.8), Color.WHITE)
	pitch.material_override = roof
	_part(home, Vector3(0, height + 1.12, 0), Vector3(0.12, 0.12, 2.85), wood)
	for x in [-1.27, 1.27]:
		_part(home, Vector3(x, height * 0.5 + 0.2, 1.2), Vector3(0.14, height, 0.12), wood)
	_part(home, Vector3(0, 0.82, 1.20), Vector3(0.62, 1.25, 0.08), dark)
	for x in [-0.87, 0.87]:
		_part(home, Vector3(x, 1.23, 1.22), Vector3(0.42, 0.52, 0.09), dark)
		_part(home, Vector3(x, 0.94, 1.3), Vector3(0.52, 0.1, 0.23), wood)
	if stage >= 6:
		_part(home, Vector3(0, 1.9, 1.21), Vector3(2.65, 0.14, 0.12), wood)
		for x in [-0.72, 0.72]:
			_part(home, Vector3(x, 2.35, 1.23), Vector3(0.44, 0.48, 0.09), dark)
		_part(home, Vector3(0.86, height + 0.8, -0.6), Vector3(0.38, 1.1, 0.42), stone)
	if stage >= 10:
		# Street-facing covered arcade replaces loose stacked rooftop props.
		_part(home, Vector3(0, 1.75, 1.57), Vector3(2.7, 0.16, 0.6), roof)
		for x in [-1.22, 1.22]:
			_part(home, Vector3(x, 0.9, 1.65), Vector3(0.12, 1.75, 0.12), wood)
	if quality != "low":
		_part(home, Vector3(-1.1, 0.25, 1.53), Vector3(0.5, 0.35, 0.4), wood)
	return home


static func _part(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> void:
	var part := MeshFactory.add_box(parent, at, size, Color.WHITE)
	part.material_override = material
