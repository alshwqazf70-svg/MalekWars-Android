class_name KingdomPathPlanner
extends RefCounted

# A bounded navigation grid for the kingdom's workers and the king. It covers the
# whole playable basin (the old 41x37 window stopped at the first woodland, so the
# king could never be ordered out to a tree). Independent of the economy and
# rebuilt only when construction changes.
#
# The grid is terrain aware. Every cell is sampled from the same height field the
# visible hills are built from, so the river, the pond and the cliffs the player
# can see are the ones the king cannot walk over. The terrain layer is sampled
# once per process (the landscape never changes at runtime); rebuilds after a
# building moves only re-stamp the building footprints on top of it.
const REGION := Rect2i(-38, -38, 77, 77)
const BIOME := "kingdom"
const CELL_SENTINEL := Vector2i(9999, 9999)

# A cell is wet when its ground sits this close under the local water surface.
const WATER_MARGIN := 0.18
# Water is only possible inside these distances, so open meadow never pays for a
# water lookup.
const RIVER_INFLUENCE := 7.0
# Keep the king's collision body clear of tree trunks and ore outcrops.
const KING_NODE_CLEARANCE := 0.95

# Walkability comes from the character the grid actually serves. The authored
# king is 1.48 m tall, drawn at 1.55x in the kingdom scene (≈2.3 m), with a
# 0.74 m leg; one stride covers 0.78 m. A 0.66 m rise per stride is the steepest
# gradient the walk cycle can climb before the feet float off the ground, which
# is 0.66 / 0.78 ≈ 0.85 rise over run. Nothing here is a guessed threshold: the
# numbers are the model's own proportions.
const KING_LEG := 0.74
const KING_STRIDE := 0.78
const KING_STEP_UP := 0.66
const MAX_SLOPE := KING_STEP_UP / KING_STRIDE

const STATE_OPEN := "open"
const STATE_WATER := "water"
const STATE_STEEP := "steep"
const STATE_BLOCKED := "blocked"
const STATE_OUTSIDE := "outside"
const STATE_FAR := "far"

# Static caches: terrain is immutable at runtime, so it is sampled once.
static var _heights := PackedFloat32Array()
static var _water_line := PackedFloat32Array()
static var _pond_y := 0.0
static var _lattice_biome := ""

var grid := AStarGrid2D.new()
# Vector2i -> STATE_WATER / STATE_STEEP for every cell that terrain forbids.
var _terrain := {}
var _bridges: Array = []


## `obstacles` are buildings ({position, radius}); `trunks` are resource nodes
## ({pos}), which are solid so the king stands beside a tree instead of inside it.
func configure(obstacles: Array, trunks: Array = [], bridges: Array = []) -> void:
	grid = AStarGrid2D.new()
	grid.region = REGION
	grid.cell_size = Vector2.ONE
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	_ensure_terrain()
	for id in _terrain.keys():
		grid.set_point_solid(id, true)
	_bridges = bridges.filter(func(record: Dictionary) -> bool: return str(record.get("state", "")) == "complete" and BridgeRules.geometry_valid(record))
	# Open only a complete deck. Buildings and trunks are stamped afterwards,
	# so a crossing can never erase a subsequently placed obstacle.
	for record in _bridges:
		var a := BridgeRules.endpoint(record, -1)
		var b := BridgeRules.endpoint(record, 1)
		for x in range(floori(minf(a.x, b.x) - 2), ceili(maxf(a.x, b.x) + 2) + 1):
			for z in range(floori(minf(a.z, b.z) - 2), ceili(maxf(a.z, b.z) + 2) + 1):
				var cell := Vector2i(x, z)
				if REGION.has_point(cell) and BridgeRules.contains(record, Vector3(x, 0, z), 0.4):
					grid.set_point_solid(cell, false)
	for obstacle in obstacles:
		if obstacle.has("rect"):
			_stamp_rect(obstacle["rect"])
		else:
			_stamp(Vector3(obstacle.get("position", Vector3.ZERO)), float(obstacle.get("radius", 1.5)))
	for node in trunks:
		var at: Vector3 = node.get("pos", Vector3.ZERO)
		_stamp(Vector3(at.x, 0.0, at.z), maxf(ResourceNodes.TRUNK_RADIUS, KING_NODE_CLEARANCE))


func _stamp_rect(rect: Rect2) -> void:
	var padded := rect.grow(0.25)
	for x in range(floori(padded.position.x), ceili(padded.end.x) + 1):
		for z in range(floori(padded.position.y), ceili(padded.end.y) + 1):
			var cell := Vector2i(x, z)
			if REGION.has_point(cell) and padded.has_point(Vector2(x, z)):
				grid.set_point_solid(cell, true)


func _stamp(center: Vector3, radius: float) -> void:
	radius = maxf(0.0, radius)
	var limit := ceili(radius)
	for x in range(floori(center.x) - limit, ceili(center.x) + limit + 1):
		for z in range(floori(center.z) - limit, ceili(center.z) + limit + 1):
			var id := Vector2i(x, z)
			if REGION.has_point(id) and Vector2(float(x) - center.x, float(z) - center.z).length_squared() <= radius * radius:
				grid.set_point_solid(id, true)


# ---------------------------------------------------------------- terrain layer

static func _index(x: int, z: int) -> int:
	var cx := clampi(x, REGION.position.x, REGION.position.x + REGION.size.x - 1)
	var cz := clampi(z, REGION.position.y, REGION.position.y + REGION.size.y - 1)
	return (cx - REGION.position.x) + (cz - REGION.position.y) * REGION.size.x


static func _sample_heights() -> void:
	if _lattice_biome == BIOME and _heights.size() == REGION.size.x * REGION.size.y:
		return
	_heights.resize(REGION.size.x * REGION.size.y)
	for z in range(REGION.position.y, REGION.position.y + REGION.size.y):
		for x in range(REGION.position.x, REGION.position.x + REGION.size.x):
			_heights[_index(x, z)] = TerrainFactory.height_at(float(x), float(z), BIOME)
	_water_line.resize(REGION.size.y)
	for z in range(REGION.position.y, REGION.position.y + REGION.size.y):
		_water_line[z - REGION.position.y] = TerrainFactory.river_water_y(float(z))
	_pond_y = TerrainFactory.kingdom_pond_water_y()
	_lattice_biome = BIOME


static func _height_at_cell(x: int, z: int) -> float:
	return _heights[_index(x, z)]


static func _cell_slope(x: int, z: int) -> float:
	# Central difference on the same one-metre lattice: the rise over run of the
	# visible ground, not a per-cell random number.
	var dx := _height_at_cell(x + 1, z) - _height_at_cell(x - 1, z)
	var dz := _height_at_cell(x, z + 1) - _height_at_cell(x, z - 1)
	return sqrt(dx * dx + dz * dz) * 0.5


static func _water_y_at(z: int) -> float:
	return _water_line[clampi(z, REGION.position.y, REGION.position.y + REGION.size.y - 1) - REGION.position.y]


static func _is_wet_river(x: int, z: int, h: float) -> bool:
	if absf(float(x) - TerrainFactory.kingdom_river_x(float(z))) > RIVER_INFLUENCE:
		return false
	return h < _water_y_at(z) + WATER_MARGIN


static func _is_wet_pond(x: int, z: int, h: float) -> bool:
	var pond := Vector2(float(x) - ResourceNodes.POND_CENTER.x, float(z) - ResourceNodes.POND_CENTER.y)
	if pond.length() > ResourceNodes.POND_CLEAR + 1.0:
		return false
	return h < _pond_y + WATER_MARGIN


func _ensure_terrain() -> void:
	if not _terrain.is_empty():
		return
	_sample_heights()
	var river_cells: Array[Vector2i] = []
	for z in range(REGION.position.y, REGION.position.y + REGION.size.y):
		for x in range(REGION.position.x, REGION.position.x + REGION.size.x):
			var h := _height_at_cell(x, z)
			var id := Vector2i(x, z)
			if _is_wet_river(x, z, h):
				river_cells.append(id)
				_terrain[id] = STATE_WATER
				continue
			if _is_wet_pond(x, z, h):
				_terrain[id] = STATE_WATER
				continue
			if _cell_slope(x, z) > MAX_SLOPE:
				_terrain[id] = STATE_STEEP
	# The river is dilated by one cell: a one-metre grid diagonal must not shave
	# the corner of a submerged cell, or the king would clip the current at every
	# bend. The pond is a closed dish whose shore cells are already dry, so it is
	# left undilated and the bushes that grow beside it stay reachable.
	for id in river_cells:
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var near := Vector2i(id.x + dx, id.y + dz)
				if REGION.has_point(near):
					_terrain[near] = STATE_WATER


# ------------------------------------------------------------------- public API

func cell_state(point: Vector3) -> String:
	var id := Vector2i(roundi(point.x), roundi(point.z))
	if not REGION.has_point(id):
		return STATE_OUTSIDE
	if _terrain.has(id) and not _on_bridge(point):
		return str(_terrain[id])
	if grid.is_point_solid(id):
		return STATE_BLOCKED
	return STATE_OPEN


func _on_bridge(point: Vector3) -> bool:
	for record in _bridges:
		if BridgeRules.contains(record, point, 0.35):
			return true
	return false


func ground_height(point: Vector3) -> float:
	for record in _bridges:
		if BridgeRules.contains(record, point):
			return BridgeRules.surface_height(record, point)
	return TerrainFactory.visual_height_at(point.x, point.z, BIOME)


func is_walkable(point: Vector3) -> bool:
	return cell_state(point) == STATE_OPEN


func slide_motion(start: Vector3, motion: Vector3) -> Vector3:
	# Fixed-cost local steering, not one A* request per rendered frame. Substeps
	# and body probes prevent tunnelling and corner cutting, even after a hitch.
	var step := Vector3(motion.x, 0, motion.z).limit_length(0.4)
	var count := maxi(1, ceili(step.length() / 0.12))
	step /= float(count)
	var at := start
	for i in count:
		if _body_open(at + step):
			at += step
		elif _body_open(at + Vector3(step.x, 0, 0)):
			at.x += step.x
		elif _body_open(at + Vector3(0, 0, step.z)):
			at.z += step.z
	return at


func _body_open(at: Vector3) -> bool:
	for offset in [Vector3.ZERO, Vector3(0.22, 0, 0), Vector3(-0.22, 0, 0), Vector3(0, 0, 0.22), Vector3(0, 0, -0.22)]:
		if not is_walkable(at + offset):
			return false
	return true


## Why the king cannot stand on this spot, "" when he can. Used for the Arabic
## message instead of a single generic "unreachable" toast.
func unreachable_reason(from: Vector3, target: Vector3) -> String:
	var id := Vector2i(roundi(target.x), roundi(target.z))
	if not REGION.has_point(id):
		return STATE_OUTSIDE
	var state := cell_state(target)
	if state != STATE_OPEN:
		return state
	if route(from, target).is_empty():
		# No path: name the terrain the straight line would have to cross, so a
		# node on the far bank reads as "the river" and not as "no path".
		var blocking := straight_state(from, target)
		if blocking != "":
			return blocking
		return STATE_BLOCKED
	return ""


## First terrain the straight line between two points would have to cross.
func straight_state(from: Vector3, target: Vector3) -> String:
	var span := Vector2(target.x - from.x, target.z - from.z).length()
	var steps := maxi(1, ceili(span))
	for step in range(steps + 1):
		var t := float(step) / float(steps)
		var point := from.lerp(target, t)
		var state := cell_state(point)
		if state == STATE_WATER or state == STATE_STEEP:
			return state
	return ""


## Validates a whole path, every segment and the stand-by spot. "" means the
## route may be walked; otherwise the reason it may not.
func validate_path(path: Array, target: Vector3, reach := 1.8) -> String:
	if path.is_empty():
		return STATE_BLOCKED
	var end: Vector3 = path.back()
	if Vector2(end.x - target.x, end.z - target.z).length() > reach:
		return STATE_FAR
	for i in range(path.size()):
		var point: Vector3 = path[i]
		var state := cell_state(point)
		if state != STATE_OPEN:
			return state
		if i == 0:
			continue
		var previous: Vector3 = path[i - 1]
		var steps := maxi(1, ceili(previous.distance_to(point) / 0.35))
		for step in range(1, steps):
			var sample := previous.lerp(point, float(step) / float(steps))
			var mid := cell_state(sample)
			# Validate every point between A* waypoints as well. A diagonal can
			# graze a steep cell or a newly stamped obstacle even when both end
			# cells are open; never let the king cut that corner.
			# Grid A* already prevents cutting blocked-cell corners. Fractional
			# samples can round into a neighbouring obstacle cell, so this segment
			# check is specifically for continuous terrain hazards.
			if mid == STATE_WATER or mid == STATE_STEEP:
				return mid
	return ""


func _nearest_open(point: Vector3) -> Vector2i:
	var origin := Vector2i(roundi(point.x), roundi(point.z))
	var best := CELL_SENTINEL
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
		if best != CELL_SENTINEL:
			return best
	return best


func nearest_open(point: Vector3) -> Vector3:
	var id := _nearest_open(point)
	if id == CELL_SENTINEL:
		return point
	return Vector3(float(id.x), 0.0, float(id.y))


## `reach` is the farthest the one-metre grid may snap a destination and still
## call the trip served: a target buried under a wall is not reachable.
func route(start: Vector3, target: Vector3, reach := 3.2) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var first := _nearest_open(start)
	var last := _nearest_open(target)
	if first == CELL_SENTINEL or last == CELL_SENTINEL:
		return result
	var ids := grid.get_id_path(first, last)
	for id in ids:
		result.append(Vector3(float(id.x), 0.0, float(id.y)))
	# The grid is one metre wide and the king is two: a cell path that grazes the
	# river or a cliff between waypoints is rejected rather than walked.
	var landing := Vector3(float(last.x), 0.0, float(last.y))
	if Vector2(landing.x - target.x, landing.z - target.z).length() > reach:
		result.clear()
		return result
	if validate_path(result, landing, 1.0) != "":
		result.clear()
	return result
