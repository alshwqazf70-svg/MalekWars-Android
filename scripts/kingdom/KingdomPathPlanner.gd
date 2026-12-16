class_name KingdomPathPlanner
extends RefCounted

# A bounded navigation grid for the kingdom's workers and the king. It covers the
# whole playable basin (the old 41x37 window stopped at the first woodland, so the
# king could never be ordered out to a tree). Independent of the economy and
# rebuilt only when construction changes.
const REGION := Rect2i(-38, -38, 77, 77)
var grid := AStarGrid2D.new()


func configure(obstacles: Array) -> void:
	grid = AStarGrid2D.new()
	grid.region = REGION
	grid.cell_size = Vector2.ONE
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for obstacle in obstacles:
		var center: Vector3 = obstacle.get("position", Vector3.ZERO)
		var radius := maxf(0.0, float(obstacle.get("radius", 1.5)))
		var limit := ceili(radius)
		for x in range(floori(center.x) - limit, ceili(center.x) + limit + 1):
			for z in range(floori(center.z) - limit, ceili(center.z) + limit + 1):
				var id := Vector2i(x, z)
				if REGION.has_point(id) and Vector2(float(x) - center.x, float(z) - center.z).length_squared() <= radius * radius:
					grid.set_point_solid(id, true)


func _nearest_open(point: Vector3) -> Vector2i:
	var origin := Vector2i(roundi(point.x), roundi(point.z))
	var best := Vector2i(9999, 9999)
	var best_distance := INF
	# The search is bounded: an unreachable location should not freeze a frame.
	for ring in range(0, 7):
		for x in range(origin.x - ring, origin.x + ring + 1):
			for z in range(origin.y - ring, origin.y + ring + 1):
				if maxi(absi(x - origin.x), absi(z - origin.y)) != ring:
					continue
				var id := Vector2i(x, z)
				if not REGION.has_point(id) or grid.is_point_solid(id):
					continue
				var distance := Vector2(float(x) - point.x, float(z) - point.z).length_squared()
				if distance < best_distance:
					best = id
					best_distance = distance
		if best != Vector2i(9999, 9999):
			return best
	return best


func nearest_open(point: Vector3) -> Vector3:
	var id := _nearest_open(point)
	if id == Vector2i(9999, 9999):
		return point
	return Vector3(float(id.x), 0.0, float(id.y))


func route(start: Vector3, target: Vector3) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var first := _nearest_open(start)
	var last := _nearest_open(target)
	if first == Vector2i(9999, 9999) or last == Vector2i(9999, 9999):
		return result
	var ids := grid.get_id_path(first, last)
	for id in ids:
		result.append(Vector3(float(id.x), 0.0, float(id.y)))
	return result
