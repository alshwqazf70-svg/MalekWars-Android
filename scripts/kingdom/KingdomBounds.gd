class_name KingdomBounds
extends RefCounted

## One source of truth for the kingdom's playable footprint.
##
## The navigation grid decides where the king may go, so it owns the numbers.
## The camera pan limits, the tap resolver and the tests all read them back
## through here instead of repeating literals that silently drift apart (the
## camera used to stop two metres short of the northern and southern edge nodes
## because its bounds were typed in by hand).


static func region() -> Rect2i:
	return KingdomPathPlanner.REGION


static func min_cell() -> Vector2i:
	var r := region()
	return r.position


static func max_cell() -> Vector2i:
	var r := region()
	return r.position + r.size - Vector2i.ONE


## AStarGrid2D regions are inclusive on both ends: -38..38 is 77 cells spanning
## 76 metres, which is exactly the span the camera may pan across.
static func camera_bounds() -> Rect2:
	var lo := min_cell()
	var hi := max_cell()
	return Rect2(float(lo.x), float(lo.y), float(hi.x - lo.x), float(hi.y - lo.y))


static func contains(point: Vector3) -> bool:
	var id := Vector2i(roundi(point.x), roundi(point.z))
	return region().has_point(id)


static func clamp_point(point: Vector3) -> Vector3:
	var r := camera_bounds()
	return Vector3(
		clampf(point.x, r.position.x, r.position.x + r.size.x),
		point.y,
		clampf(point.z, r.position.y, r.position.y + r.size.y))
