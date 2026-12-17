class_name ResourceNodes
extends RefCounted

# Live gatherable resource nodes outside the walls: trees, berry bushes, stone
# outcrops and the two rare veins. The node is plain data: the controller owns
# every mesh. Regrowth truth is an absolute wall-clock stamp, so a grove cut
# before the player closed the game is ready again when they come back.
const KINDS := {
	"tree": {"res": "wood", "regrow": 40.0, "yield": 16, "work": 1.6, "count": 22},
	"berry": {"res": "food", "regrow": 28.0, "yield": 14, "work": 1.2, "count": 8},
	"rock": {"res": "stone", "regrow": 55.0, "yield": 15, "work": 1.8, "count": 12},
	"iron_rock": {"res": "iron", "regrow": 70.0, "yield": 11, "work": 2.0, "count": 5},
	"gold_vein": {"res": "gold", "regrow": 90.0, "yield": 8, "work": 2.2, "count": 3},
}

# A fixed seed makes the world identical on every launch: the player's map is
# not reshuffled when they reload a save.
const SEED_TEXT := "malekwars_kingdom_nodes_v1"
const PLAY_RADIUS := 37.0
const KEEP_CLEAR := 18.5
const RIVER_CLEAR := 4.5
const GATE_CLEAR_X := 3.0
const POND_CENTER := Vector2(12.8, -8.6)
const POND_CLEAR := 6.0
const MIN_SPACING := 3.2
# Trunk/outcrop footprint: navigation treats it as solid, so the king stands
# beside the node (NODE_APPROACH in the controller) instead of inside it.
const TRUNK_RADIUS := 0.7
const BIOME := "kingdom"

# Woodland pockets authored by EnvironmentBuilder._add_kingdom_groves: trees grow
# in and around them instead of being sprinkled evenly over the meadow.
const GROVES: Array[Vector2] = [
	Vector2(-23.0, -18.0),
	Vector2(-25.0, 13.0),
	Vector2(8.0, 29.0),
	Vector2(-7.0, 31.0),
	Vector2(23.0, -2.0),
	Vector2(-22.0, -1.0),
]

var nodes: Array = []          # {id, kind, pos, state, regrow_at}
var last_regrown: Array = []
var _by_id: Dictionary = {}
var reservations: Dictionary = {}


func generate() -> void:
	nodes.clear()
	_by_id.clear()
	last_regrown.clear()
	reservations.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(hash(SEED_TEXT))
	for kind in KINDS.keys():
		_place_kind(str(kind), KINDS[kind], rng)
	nodes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["id"]) < str(b["id"]))


func _place_kind(kind: String, spec: Dictionary, rng: RandomNumberGenerator) -> void:
	var want := int(spec.get("count", 0))
	var placed := 0
	var index := 0
	# The strict pass honours the landform preference (rocks on slopes, ore in the
	# high ridges). The relaxed pass keeps the promised count if the terrain turns
	# out flatter than expected, so the world never ships half a forest.
	while placed < want and index < want * 40:
		var point := _candidate(kind, index, rng)
		index += 1
		if _accepts(kind, point, true):
			_add_node(kind, point, placed + 1)
			placed += 1
	var guard := 0
	while placed < want and guard < want * 60:
		guard += 1
		var point := _candidate(kind, index, rng)
		index += 1
		if _accepts(kind, point, false):
			_add_node(kind, point, placed + 1)
			placed += 1


func _candidate(kind: String, index: int, rng: RandomNumberGenerator) -> Vector2:
	if kind == "tree":
		var anchor: Vector2 = GROVES[index % GROVES.size()]
		var angle := rng.randf() * TAU
		var radius := rng.randf_range(1.4, 5.6)
		return anchor + Vector2(cos(angle), sin(angle)) * radius
	match kind:
		"berry":
			# Berry bushes live on the meadow shelf just outside the walls; a band
			# that reached inside KEEP_CLEAR would starve the count.
			return _spread(index, rng, 19.0, 25.0)
		"rock":
			return _spread(index, rng, 19.5, 29.0)
		"iron_rock":
			return _spread(index, rng, 24.0, 33.0)
		"gold_vein":
			return _spread(index, rng, 30.0, 36.5)
	return _spread(index, rng, 20.0, 30.0)


func _spread(index: int, rng: RandomNumberGenerator, inner: float, outer: float) -> Vector2:
	# Golden-angle spiral: even coverage without clumps, and stable because the
	# generator is seeded per run.
	var angle := float(index) * 2.399963 + rng.randf_range(-0.20, 0.20)
	var t := fmod(float(index) * 0.618034 + rng.randf() * 0.11, 1.0)
	var radius := lerpf(inner, outer, t)
	return Vector2(cos(angle), sin(angle)) * radius


func _accepts(kind: String, point: Vector2, strict: bool) -> bool:
	if _blocked(point):
		return false
	if strict and not _slope_ok(kind, point):
		return false
	return _spaced(point)


func _blocked(point: Vector2) -> bool:
	# Keep the river, the gate road, the pond and the settlement itself clear.
	if point.length() > PLAY_RADIUS or point.length() < KEEP_CLEAR:
		return true
	if absf(point.x - TerrainFactory.kingdom_river_x(point.y)) < RIVER_CLEAR:
		return true
	if absf(point.x) < GATE_CLEAR_X and point.y > 6.0:
		return true
	return Vector2(point.x - POND_CENTER.x, point.y - POND_CENTER.y).length() < POND_CLEAR


func _slope_ok(kind: String, point: Vector2) -> bool:
	# Rocks and ore belong on broken ground; the meadow keeps its trees and berries.
	var slope := TerrainFactory.slope_at(point.x, point.y, BIOME)
	match kind:
		"rock":
			return slope >= 0.07
		"iron_rock":
			return slope >= 0.09
		"gold_vein":
			return slope >= 0.05
	return true


func _spaced(point: Vector2) -> bool:
	for node in nodes:
		var at: Vector3 = node["pos"]
		if Vector2(at.x - point.x, at.z - point.y).length() < MIN_SPACING:
			return false
	return true


func _add_node(kind: String, point: Vector2, ordinal: int) -> void:
	var id := "resource_%s_%03d" % [kind, ordinal]
	var node := {
		"id": id,
		"kind": kind,
		"pos": Vector3(point.x, TerrainFactory.height_at(point.x, point.y, BIOME), point.y),
		"origin": Vector3(point.x, TerrainFactory.height_at(point.x, point.y, BIOME), point.y),
		"state": "full",
		"regrow_at": 0.0,
	}
	nodes.append(node)
	_by_id[id] = node


func count_of(kind: String) -> int:
	var total := 0
	for node in nodes:
		if str(node["kind"]) == kind:
			total += 1
	return total


func node_by_id(id: String) -> Dictionary:
	return _by_id.get(id, {})


func spec(id: String) -> Dictionary:
	var node := node_by_id(id)
	if node.is_empty():
		return {}
	return KINDS.get(str(node["kind"]), {})


func can_harvest(id: String) -> bool:
	var node := node_by_id(id)
	return not node.is_empty() and str(node.get("state", "")) == "full"


func seconds_left(id: String, now: float) -> float:
	var node := node_by_id(id)
	if node.is_empty() or str(node.get("state", "")) == "full":
		return 0.0
	return maxf(0.0, float(node.get("regrow_at", 0.0)) - now)


func claim(id: String, owner: String) -> bool:
	if owner == "" or not can_harvest(id) or (reservations.has(id) and str(reservations[id]) != owner):
		return false
	reservations[id] = owner
	return true


func release(owner: String) -> void:
	for id in reservations.keys():
		if str(reservations[id]) == owner:
			reservations.erase(id)


func available(id: String, owner := "") -> bool:
	return can_harvest(id) and (not reservations.has(id) or str(reservations[id]) == owner)


func complete_harvest(id: String, now: float, owner := "") -> Dictionary:
	var node := node_by_id(id)
	if node.is_empty() or not available(id, owner):
		return {}
	var entry: Dictionary = KINDS.get(str(node["kind"]), {})
	if entry.is_empty():
		return {}
	node["state"] = "depleted"
	node["regrow_at"] = now + float(entry.get("regrow", 40.0))
	reservations.erase(id)
	var kind := str(node["kind"])
	return {"res": str(entry.get("res", "wood")), "amount": int(entry.get("yield", 10)), "kind": kind}


func relocate_regrown(id: String, obstacles: Array, occupants: Array, planner) -> bool:
	var node := node_by_id(id)
	if node.is_empty() or str(node.get("kind", "")) not in ["tree", "berry"] or reservations.has(id):
		return false
	var rng := RandomNumberGenerator.new()
	var cycle := int(node.get("cycle", 0)) + 1
	rng.seed = absi(hash(id + ":%d" % cycle))
	for attempt in 32:
		var p := _candidate(str(node["kind"]), attempt, rng)
		if _blocked(p) or TerrainFactory.slope_at(p.x, p.y, BIOME) > 0.48:
			continue
		var clear := true
		for other in nodes:
			var at: Vector3 = other["pos"]
			if str(other["id"]) != id and p.distance_to(Vector2(at.x, at.z)) < MIN_SPACING:
				clear = false
		for obstacle in obstacles:
			var at: Vector3 = obstacle["position"]
			if p.distance_to(Vector2(at.x, at.z)) < float(obstacle.get("radius", 2.0)) + 1.8:
				clear = false
		for at in occupants:
			if p.distance_to(Vector2(at.x, at.z)) < 2.6:
				clear = false
		var target := Vector3(p.x, 0, p.y)
		if not clear or not planner.is_walkable(target) or planner.route(Vector3(0, 0, 8), target, 1.0).is_empty():
			continue
		node["pos"] = Vector3(p.x, TerrainFactory.height_at(p.x, p.y, BIOME), p.y)
		node["cycle"] = cycle
		return true
	# No safe candidate: keep the original site rather than force an overlap.
	return false


func update_regrowth(now: float) -> bool:
	# Idempotent: a node is only ever revived once because the state flips, and a
	# second pass over a full node does nothing.
	last_regrown.clear()
	for node in nodes:
		if str(node.get("state", "")) != "depleted":
			continue
		if now < float(node.get("regrow_at", 0.0)):
			continue
		node["state"] = "full"
		node["regrow_at"] = 0.0
		last_regrown.append(str(node["id"]))
	return not last_regrown.is_empty()


func to_save(now := 0.0) -> Dictionary:
	# Only disturbed nodes are stored: an untouched world costs a few bytes, and a
	# missing id simply means "still full". A record whose regrow stamp has
	# already passed is finished business and is dropped too - it is full again by
	# definition, and writing it would only carry a dead entry forward forever.
	# Depleted nodes with a future stamp are always kept: that is the player's
	# surviving harvest state.
	var out := {}
	for node in nodes:
		var moved := int(node.get("cycle", 0)) > 0
		if str(node.get("state", "full")) == "full" and not moved:
			continue
		var stamp := float(node.get("regrow_at", 0.0))
		if now > 0.0 and stamp > 0.0 and stamp <= now and not moved:
			continue
		out[str(node["id"])] = {"state": "depleted", "regrow_at": stamp}
		if moved:
			var at: Vector3 = node["pos"]
			out[str(node["id"])] = {"state": str(node["state"]), "regrow_at": stamp, "x": at.x, "z": at.z, "cycle": int(node["cycle"])}
	return out


func from_save(states: Variant, now := 0.0) -> void:
	reservations.clear()
	for node in nodes:
		node["state"] = "full"
		node["regrow_at"] = 0.0
		node["pos"] = node.get("origin", node["pos"])
		node.erase("cycle")
	if typeof(states) != TYPE_DICTIONARY:
		return
	var saved: Dictionary = states
	for node in nodes:
		var id := str(node["id"])
		var entry: Variant = saved.get(id, null)
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		if typeof(entry.get("x")) in [TYPE_INT, TYPE_FLOAT] and typeof(entry.get("z")) in [TYPE_INT, TYPE_FLOAT]:
			var p := Vector2(float(entry["x"]), float(entry["z"]))
			# Load all proposed locations before checking spacing: another tree
			# may legitimately have moved into this one's vacated original site.
			if is_finite(p.x) and is_finite(p.y) and not _blocked(p) and TerrainFactory.slope_at(p.x, p.y, BIOME) <= 0.48:
				node["pos"] = Vector3(p.x, TerrainFactory.height_at(p.x, p.y, BIOME), p.y)
				var cycle: Variant = entry.get("cycle", 1)
				node["cycle"] = clampi(int(cycle), 1, 1000000) if typeof(cycle) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(cycle)) else 1
		var raw_stamp: Variant = entry.get("regrow_at", 0.0)
		if typeof(raw_stamp) not in [TYPE_INT, TYPE_FLOAT]:
			continue
		var stamp := float(raw_stamp)
		if not is_finite(stamp) or stamp <= 0.0:
			continue
		# A stamp in the past means the grove finished regrowing while the game was
		# closed: load it standing instead of showing "regrowing 0 seconds".
		if now > 0.0 and stamp <= now:
			continue
		node["state"] = "depleted"
		node["regrow_at"] = stamp
	# Invalid saves fall back to the deterministic, non-overlapping generation.
	# Reverting one proposal may obstruct another, so resolve to a fixed point.
	for pass_index in nodes.size():
		var rejected := {}
		for i in nodes.size():
			for j in range(i + 1, nodes.size()):
				var a: Vector3 = nodes[i]["pos"]
				var b: Vector3 = nodes[j]["pos"]
				if Vector2(a.x - b.x, a.z - b.z).length() >= MIN_SPACING:
					continue
				if nodes[i].has("cycle"):
					rejected[i] = true
				if nodes[j].has("cycle"):
					rejected[j] = true
		if rejected.is_empty():
			break
		for index in rejected:
			nodes[index]["pos"] = nodes[index]["origin"]
			nodes[index].erase("cycle")
	# Unknown ids are ignored on purpose: loading may only restore the world the
	# generator placed, never fabricate nodes that were never there.


func nearest_node(point: Vector3, radius: float, full_only := false) -> String:
	var best := ""
	var best_distance := radius
	for node in nodes:
		if full_only and str(node.get("state", "")) != "full":
			continue
		var at: Vector3 = node["pos"]
		var distance := Vector2(at.x - point.x, at.z - point.z).length()
		if distance <= best_distance:
			best_distance = distance
			best = str(node["id"])
	return best
