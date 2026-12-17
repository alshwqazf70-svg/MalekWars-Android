class_name UnitGrid
extends RefCounted

## Uniform spatial hash over the living units of one battlefield.
##
## Every brain used to scan the whole allied army for the handful of neighbours
## close enough to push it apart: with n soldiers that is n*n distance tests per
## frame, and it was the single largest script cost once a battle filled the
## field. The grid is rebuilt from the same arrays the brains already receive
## (O(n)). Cell bucket arrays are recycled between rebuilds; Dictionary keys are
## refreshed, but per-cell Array allocations stop after the grid has warmed up.
##
## Only the *search* is accelerated. The separation vector, the engagement
## radius and every combat rule stay exactly as they were, so the army behaves
## the same way and only the bookkeeping got cheaper.

const CELL := 2.0

var _cells: Dictionary = {}
# Recycle per-cell arrays. Rebuilding the spatial hash still refreshes Dictionary
# keys, but it no longer creates a fresh Array for every occupied cell each tick.
var _free_buckets: Array = []
var _bucket_allocations := 0
var _count := 0


func clear() -> void:
	# Iterate the dictionary directly; Dictionary.values() would allocate a
	# temporary Array every tick and defeat part of the bucket-reuse benefit.
	for key in _cells:
		var bucket: Array = _cells[key]
		bucket.clear()
		_free_buckets.append(bucket)
	_cells.clear()
	_count = 0


func bucket_allocation_count() -> int:
	return _bucket_allocations


func pooled_bucket_count() -> int:
	return _free_buckets.size()


func size() -> int:
	return _count


func rebuild(units: Array) -> void:
	clear()
	for item in units:
		add(item)


func add(item) -> void:
	if item == null or not is_instance_valid(item):
		return
	var unit := item as Node3D
	if unit == null:
		return
	var key := _key(unit.global_position)
	var found: Variant = _cells.get(key)
	if found == null:
		var bucket: Array
		if not _free_buckets.is_empty():
			bucket = _free_buckets.pop_back()
		else:
			bucket = []
			_bucket_allocations += 1
		bucket.append(unit)
		_cells[key] = bucket
	else:
		(found as Array).append(unit)
	_count += 1


# Fills `out` with the units inside `radius` and returns it. Callers pass a
# scratch array so a marching army allocates nothing per frame.
func query_into(pos: Vector3, radius: float, out: Array) -> Array:
	out.clear()
	if _cells.is_empty():
		return out
	var span := int(ceil(maxf(0.0, radius) / CELL))
	var cx := int(floor(pos.x / CELL))
	var cz := int(floor(pos.z / CELL))
	var radius_sq := radius * radius
	for ix in range(cx - span, cx + span + 1):
		for iz in range(cz - span, cz + span + 1):
			var found: Variant = _cells.get(Vector2i(ix, iz))
			if found == null:
				continue
			for item in (found as Array):
				var unit := item as Node3D
				if unit == null or not is_instance_valid(unit):
					continue
				# Ground-plane distance: two soldiers on a slope are still beside
				# each other even though one stands a metre lower.
				var dx: float = pos.x - unit.global_position.x
				var dz: float = pos.z - unit.global_position.z
				if dx * dx + dz * dz <= radius_sq:
					out.append(unit)
	return out


func _key(pos: Vector3) -> Vector2i:
	return Vector2i(int(floor(pos.x / CELL)), int(floor(pos.z / CELL)))
