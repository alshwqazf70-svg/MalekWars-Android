extends RefCounted
## Small procedural meshes for the cannon, gates, obstacles and effects.
## Vertex data:
##   COLOR.rgb = albedo, COLOR.a = emission amount
##   UV.x = team tint weight (1 = take the skin/team colour)
##   UV.y = animation part: 0 body, 1 left leg, 2 right leg, 3 arms

const UT := preload("res://src/units/unit_types.gd")

const PART_BODY := 0.0
const PART_LEG_L := 1.0
const PART_LEG_R := 2.0
const PART_ARM := 3.0

static var _cache := {}

class Builder:
	var st := SurfaceTool.new()
	var tint := 0.0
	var part := 0.0
	var color := Color.WHITE

	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	func style(c: Color, p_tint := 0.0, p_part := 0.0) -> void:
		color = c
		tint = p_tint
		part = p_part

	func v(p: Vector3, n: Vector3) -> void:
		st.set_color(color)
		st.set_uv(Vector2(tint, part))
		st.set_normal(n)
		st.add_vertex(p)

	func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
		v(a, na)
		v(b, nb)
		v(c, nc)

	## Revolve a profile of Vector2(radius, height) around Y.
	func lathe(profile: Array, segments: int, xf := Transform3D.IDENTITY) -> void:
		var nb := xf.basis.inverse().transposed()
		var slopes := []
		for i in profile.size() - 1:
			var from: Vector2 = profile[i]
			var to: Vector2 = profile[i + 1]
			slopes.append(Vector2(to.y - from.y, from.x - to.x).normalized())
		for i in profile.size() - 1:
			var a: Vector2 = profile[i]
			var b: Vector2 = profile[i + 1]
			# Gentle bends are shaded round, sharp rims stay crisp.
			var sa: Vector2 = slopes[i]
			var sb: Vector2 = slopes[i]
			if i > 0 and sa.dot(slopes[i - 1]) > 0.55:
				sa = (sa + slopes[i - 1]).normalized()
			if i + 1 < slopes.size() and sb.dot(slopes[i + 1]) > 0.55:
				sb = (sb + slopes[i + 1]).normalized()
			for s in segments:
				var t0 := TAU * s / segments
				var t1 := TAU * (s + 1) / segments
				var d0 := Vector3(cos(t0), 0, sin(t0))
				var d1 := Vector3(cos(t1), 0, sin(t1))
				var p00 := xf * (d0 * a.x + Vector3(0, a.y, 0))
				var p01 := xf * (d1 * a.x + Vector3(0, a.y, 0))
				var p10 := xf * (d0 * b.x + Vector3(0, b.y, 0))
				var p11 := xf * (d1 * b.x + Vector3(0, b.y, 0))
				var a0 := (nb * (d0 * sa.x + Vector3(0, sa.y, 0))).normalized()
				var a1 := (nb * (d1 * sa.x + Vector3(0, sa.y, 0))).normalized()
				var b0 := (nb * (d0 * sb.x + Vector3(0, sb.y, 0))).normalized()
				var b1 := (nb * (d1 * sb.x + Vector3(0, sb.y, 0))).normalized()
				# Clockwise seen from outside (Godot's front face).
				if a.x > 0.001:
					tri(p00, p01, p10, a0, a1, b0)
				if b.x > 0.001:
					tri(p01, p11, p10, a1, b1, b0)

	func sphere(center: Vector3, radius: float, segments := 8, rings := 5, squash := Vector3.ONE) -> void:
		var prof := []
		for i in rings + 1:
			var a := -PI / 2 + PI * i / rings
			prof.append(Vector2(cos(a) * radius, sin(a) * radius))
		lathe(prof, segments, Transform3D(Basis.from_scale(squash), center))

	func capsule(a: Vector3, b: Vector3, radius: float, segments := 6) -> void:
		var dir := b - a
		var length := dir.length()
		var up := dir.normalized()
		var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
		var basis := Basis(side, up, side.cross(up).normalized())
		if basis.determinant() < 0:
			basis = Basis(-side, up, side.cross(up).normalized())
		var prof := [Vector2(0, -radius), Vector2(radius * 0.72, -radius * 0.7), Vector2(radius, 0),
			Vector2(radius, length), Vector2(radius * 0.72, length + radius * 0.7), Vector2(0, length + radius)]
		lathe(prof, segments, Transform3D(basis, a))

	## Bevelled block (for architecture and machines).
	func rbox(center: Vector3, size: Vector3, bevel := 0.08, xf := Transform3D.IDENTITY) -> void:
		var h := size * 0.5
		var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.9)
		var pts := []
		for sx in [-1, 1]:
			for sy in [-1, 1]:
				for sz in [-1, 1]:
					pts.append([Vector3(sx * h.x, sy * (h.y - b), sz * (h.z - b)), Vector3(sx, 0, 0)])
					pts.append([Vector3(sx * (h.x - b), sy * h.y, sz * (h.z - b)), Vector3(0, sy, 0)])
					pts.append([Vector3(sx * (h.x - b), sy * (h.y - b), sz * h.z), Vector3(0, 0, sz)])
		var faces := []
		for axis in 3:
			for s in [-1, 1]:
				var n := Vector3.ZERO
				n[axis] = s
				var u := (axis + 1) % 3
				var w := (axis + 2) % 3
				var inner := h - Vector3(b, b, b)
				var q := []
				for c in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
					var p := Vector3.ZERO
					p[axis] = s * h[axis]
					p[u] = c[0] * inner[u]
					p[w] = c[1] * inner[w]
					q.append(p)
				faces.append([q, n])
		# Edge bevels (12) and corners (8).
		for axis in 3:
			var u := (axis + 1) % 3
			var w := (axis + 2) % 3
			var inner := h - Vector3(b, b, b)
			for su in [-1, 1]:
				for sw in [-1, 1]:
					var q := []
					for k in [[-1, u], [1, u], [1, w], [-1, w]]:
						var p := Vector3.ZERO
						p[axis] = k[0] * inner[axis]
						p[u] = su * (h[u] if k[1] == u else inner[u])
						p[w] = sw * (h[w] if k[1] == w else inner[w])
						q.append(p)
					var n := Vector3.ZERO
					n[u] = su
					n[w] = sw
					faces.append([q, n.normalized()])
		for sx in [-1, 1]:
			for sy in [-1, 1]:
				for sz in [-1, 1]:
					var p1 := Vector3(sx * h.x, sy * (h.y - b), sz * (h.z - b))
					var p2 := Vector3(sx * (h.x - b), sy * h.y, sz * (h.z - b))
					var p3 := Vector3(sx * (h.x - b), sy * (h.y - b), sz * h.z)
					faces.append([[p1, p2, p3], Vector3(sx, sy, sz).normalized()])
		for f in faces:
			var q: Array = f[0]
			var n: Vector3 = f[1]
			var world := []
			for p in q:
				world.append(xf * (center + p))
			var wn := (xf.basis * n).normalized()
			for k in range(1, world.size() - 1):
				var a: Vector3 = world[0]
				var c: Vector3 = world[k]
				var d: Vector3 = world[k + 1]
				# Godot front faces are clockwise when seen from outside.
				if (c - a).cross(d - a).dot(wn) > 0:
					tri(a, d, c, wn, wn, wn)
				else:
					tri(a, c, d, wn, wn, wn)

	func commit() -> ArrayMesh:
		st.index()
		return st.commit()

# ------------------------------------------------------------------ characters

const SKIN := Color(0.98, 0.86, 0.72)
const DARK := Color(0.12, 0.12, 0.18)
const WHITE := Color(0.97, 0.97, 1.0)
const GOLD := Color(1.0, 0.78, 0.22)
const METAL := Color(0.62, 0.66, 0.74)

static func disc_mesh(radius := 0.5, segments := 10) -> ArrayMesh:
	var key := "disc_%s" % radius
	if not _cache.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for s in segments:
			var a0 := TAU * s / segments
			var a1 := TAU * (s + 1) / segments
			for p in [Vector3.ZERO, Vector3(cos(a0), 0, sin(a0)) * radius, Vector3(cos(a1), 0, sin(a1)) * radius]:
				st.set_normal(Vector3.UP)
				st.add_vertex(p)
		_cache[key] = st.commit()
	return _cache[key]

static func shard_mesh() -> ArrayMesh:
	if not _cache.has("shard"):
		var b := Builder.new()
		b.style(Color.WHITE)
		b.lathe([Vector2(0, -0.08), Vector2(0.07, 0), Vector2(0, 0.08)], 4)
		_cache["shard"] = b.commit()
	return _cache["shard"]
