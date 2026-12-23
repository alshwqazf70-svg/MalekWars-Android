extends RefCounted
## Original procedural 3D models (no third-party assets). Meshes are smooth
## lathes/spheres/capsules baked once into a single surface per model.
## Vertex data used by the crowd shader:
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
		for i in profile.size() - 1:
			var a: Vector2 = profile[i]
			var b: Vector2 = profile[i + 1]
			var slope := Vector2(b.y - a.y, a.x - b.x).normalized()
			for s in segments:
				var t0 := TAU * s / segments
				var t1 := TAU * (s + 1) / segments
				var d0 := Vector3(cos(t0), 0, sin(t0))
				var d1 := Vector3(cos(t1), 0, sin(t1))
				var p00 := xf * (d0 * a.x + Vector3(0, a.y, 0))
				var p01 := xf * (d1 * a.x + Vector3(0, a.y, 0))
				var p10 := xf * (d0 * b.x + Vector3(0, b.y, 0))
				var p11 := xf * (d1 * b.x + Vector3(0, b.y, 0))
				var n0 := (nb * (d0 * slope.x + Vector3(0, slope.y, 0))).normalized()
				var n1 := (nb * (d1 * slope.x + Vector3(0, slope.y, 0))).normalized()
				if a.x > 0.001:
					tri(p00, p10, p01, n0, n0, n1)
				if b.x > 0.001:
					tri(p01, p10, p11, n1, n0, n1)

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

static func unit_mesh(t: int) -> ArrayMesh:
	var key := "unit_%d" % t
	if not _cache.has(key):
		_cache[key] = _build_unit(t)
	return _cache[key]

static func _legs(b: Builder, spread: float, h: float, r: float) -> void:
	for side in [-1.0, 1.0]:
		b.style(DARK.lightened(0.1), 0.35, PART_LEG_L if side < 0 else PART_LEG_R)
		b.capsule(Vector3(side * spread, h, 0), Vector3(side * spread, r, -0.02), r, 5)

static func _eyes(b: Builder, y: float, z: float, dx: float, r: float) -> void:
	for side in [-1.0, 1.0]:
		b.style(Color(1, 1, 1, 0.5), 0.0, PART_BODY)
		b.sphere(Vector3(side * dx, y, z), r, 6, 3)
		b.style(DARK, 0.0, PART_BODY)
		b.sphere(Vector3(side * dx, y, z - r * 0.75), r * 0.5, 5, 3)

static func _build_unit(t: int) -> ArrayMesh:
	var b := Builder.new()
	match t:
		UT.SPRITE, UT.DASHER, UT.GUARDIAN:
			# "Dewling": a teardrop-bodied sprite with a leaf crest.
			_legs(b, 0.08, 0.16, 0.05)
			b.style(Color(1, 1, 1), 1.0)
			b.lathe([Vector2(0, 0.1), Vector2(0.14, 0.14), Vector2(0.17, 0.25), Vector2(0.12, 0.38), Vector2(0.05, 0.43), Vector2(0, 0.44)], 8)
			b.sphere(Vector3(0, 0.52, 0), 0.14, 8, 5)
			b.style(Color(0.75, 1.0, 0.9, 0.3), 0.6)
			b.lathe([Vector2(0.04, 0.62), Vector2(0.03, 0.7), Vector2(0, 0.76)], 5, Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(0, 0, -0.02)))
			_eyes(b, 0.54, -0.11, 0.055, 0.04)
			for side in [-1.0, 1.0]:
				b.style(Color(1, 1, 1), 1.0, PART_ARM)
				b.capsule(Vector3(side * 0.15, 0.33, 0), Vector3(side * 0.22, 0.2, -0.05), 0.045, 5)
			if t == UT.GUARDIAN:
				b.style(METAL)
				b.lathe([Vector2(0.165, 0.52), Vector2(0.15, 0.62), Vector2(0.08, 0.69), Vector2(0, 0.7)], 8)
				b.style(GOLD, 0.0, PART_ARM)
				b.lathe([Vector2(0, -0.05), Vector2(0.16, 0), Vector2(0, 0.02)], 10, Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(-0.17, 0.3, -0.17)))
			if t == UT.DASHER:
				b.style(Color(0.4, 1.0, 1.0, 0.6), 0.3)
				for side in [-1.0, 1.0]:
					b.lathe([Vector2(0.05, 0), Vector2(0.02, 0.18), Vector2(0, 0.24)], 4, Transform3D(Basis(Vector3.RIGHT, 1.2), Vector3(side * 0.09, 0.42, 0.12)))
		UT.IMP, UT.SPRINTER, UT.HEXER, UT.BRUTE, UT.BOMBER, UT.SUMMONER:
			# "Cinder imp": squat, horned, with a tail.
			_legs(b, 0.09, 0.15, 0.05)
			b.style(Color(1, 1, 1), 1.0)
			b.lathe([Vector2(0, 0.1), Vector2(0.15, 0.14), Vector2(0.18, 0.26), Vector2(0.15, 0.36), Vector2(0, 0.42)], 8)
			b.sphere(Vector3(0, 0.48, -0.03), 0.145, 8, 5, Vector3(1.1, 0.92, 1.0))
			b.style(Color(1.0, 0.85, 0.55))
			for side in [-1.0, 1.0]:
				b.lathe([Vector2(0.04, 0), Vector2(0.022, 0.1), Vector2(0, 0.16)], 5, Transform3D(Basis(Vector3.BACK, -side * 0.6), Vector3(side * 0.09, 0.56, -0.02)))
			b.style(Color(1.0, 0.9, 0.3, 1.0))
			for side in [-1.0, 1.0]:
				b.sphere(Vector3(side * 0.06, 0.5, -0.17), 0.032, 6, 3, Vector3(1.2, 0.8, 0.8))
			for side in [-1.0, 1.0]:
				b.style(Color(0.82, 0.82, 0.82), 1.0, PART_ARM)
				b.capsule(Vector3(side * 0.16, 0.32, 0), Vector3(side * 0.24, 0.18, -0.08), 0.05, 5)
			b.style(Color(0.7, 0.7, 0.7), 1.0)
			b.capsule(Vector3(0, 0.2, 0.15), Vector3(0.02, 0.34, 0.3), 0.025, 4)
			if t == UT.BRUTE:
				b.style(METAL.darkened(0.25))
				b.lathe([Vector2(0.19, 0.24), Vector2(0.2, 0.31), Vector2(0.16, 0.37)], 8)
				for side in [-1.0, 1.0]:
					b.sphere(Vector3(side * 0.19, 0.39, 0), 0.07, 6, 4)
			if t == UT.BOMBER:
				b.style(Color(0.08, 0.08, 0.1))
				b.sphere(Vector3(0, 0.34, 0.2), 0.19, 9, 6)
				b.style(Color(1.0, 0.85, 0.2, 1.0))
				b.capsule(Vector3(0, 0.52, 0.22), Vector3(0.05, 0.66, 0.26), 0.02, 4)
				b.sphere(Vector3(0.05, 0.68, 0.26), 0.045, 6, 3)
			if t == UT.SUMMONER:
				b.style(Color(0.1, 0.35, 0.25))
				b.lathe([Vector2(0.24, 0.12), Vector2(0.18, 0.36), Vector2(0.0, 0.44)], 8, Transform3D(Basis.from_scale(Vector3(1, 1, 0.6)), Vector3(0, 0, 0.1)))
				b.capsule(Vector3(0.26, 0.05, -0.05), Vector3(0.26, 0.85, -0.05), 0.025, 4)
				b.style(Color(0.4, 1.0, 0.6, 1.0))
				b.sphere(Vector3(0.26, 0.92, -0.05), 0.1, 7, 4)
			if t == UT.HEXER:
				b.style(Color(0.35, 0.18, 0.55))
				b.lathe([Vector2(0.2, 0.55), Vector2(0.1, 0.66), Vector2(0.04, 0.82), Vector2(0, 0.9)], 8)
				b.style(Color(0.8, 0.4, 1.0, 1.0), 0.0, PART_ARM)
				b.sphere(Vector3(0.25, 0.34, -0.14), 0.07, 6, 4)
			if t == UT.SPRINTER:
				b.style(Color(1.0, 0.75, 0.25, 0.7))
				b.lathe([Vector2(0.06, 0), Vector2(0.035, 0.18), Vector2(0, 0.28)], 5, Transform3D(Basis(Vector3.RIGHT, 1.1), Vector3(0, 0.55, 0.08)))
		UT.CHAMP_TITAN:
			# "Sunstone Colossus": broad shoulders, crystal crown.
			_legs(b, 0.13, 0.25, 0.085)
			b.style(Color(1, 1, 1), 1.0)
			b.lathe([Vector2(0, 0.18), Vector2(0.16, 0.22), Vector2(0.23, 0.4), Vector2(0.28, 0.55), Vector2(0.2, 0.66), Vector2(0, 0.68)], 10)
			b.sphere(Vector3(0, 0.76, -0.03), 0.13, 10, 6)
			b.style(GOLD)
			b.lathe([Vector2(0.24, 0.34), Vector2(0.255, 0.4), Vector2(0.22, 0.43)], 10)
			for side in [-1.0, 1.0]:
				b.sphere(Vector3(side * 0.29, 0.6, 0), 0.13, 8, 5)
			b.style(Color(1.0, 0.65, 0.2, 0.9))
			for k in 3:
				b.lathe([Vector2(0.035, 0), Vector2(0, 0.16)], 4, Transform3D(Basis(Vector3.BACK, (k - 1) * -0.45), Vector3((k - 1) * 0.07, 0.86, 0)))
			_eyes(b, 0.78, -0.13, 0.05, 0.028)
			for side in [-1.0, 1.0]:
				b.style(Color(0.9, 0.9, 0.9), 1.0, PART_ARM)
				b.capsule(Vector3(side * 0.3, 0.56, 0), Vector3(side * 0.38, 0.28, -0.08), 0.085, 7)
				b.style(GOLD, 0.0, PART_ARM)
				b.sphere(Vector3(side * 0.39, 0.24, -0.1), 0.11, 8, 5)
		UT.CHAMP_ARCHER:
			# "Skyglass Ranger": hooded marksman with a light bow.
			_legs(b, 0.09, 0.3, 0.055)
			b.style(Color(1, 1, 1), 1.0)
			b.lathe([Vector2(0, 0.28), Vector2(0.15, 0.3), Vector2(0.17, 0.5), Vector2(0.12, 0.64), Vector2(0, 0.66)], 9)
			b.style(SKIN)
			b.sphere(Vector3(0, 0.74, -0.02), 0.11, 9, 6)
			b.style(Color(0.85, 0.95, 1.0), 0.7)
			b.lathe([Vector2(0.15, 0.7), Vector2(0.14, 0.84), Vector2(0.06, 0.93), Vector2(0, 0.95)], 9, Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.035)))
			_eyes(b, 0.75, -0.11, 0.04, 0.022)
			b.style(GOLD, 0.0, PART_ARM)
			for k in 8:
				var a0 := -1.2 + 2.4 * k / 8.0
				var a1 := -1.2 + 2.4 * (k + 1) / 8.0
				b.capsule(Vector3(-0.24, 0.55 + sin(a0) * 0.3, -0.18 - cos(a0) * 0.1), Vector3(-0.24, 0.55 + sin(a1) * 0.3, -0.18 - cos(a1) * 0.1), 0.022, 4)
			b.style(Color(0.6, 1.0, 1.0, 1.0), 0.0, PART_ARM)
			b.capsule(Vector3(-0.24, 0.27, -0.21), Vector3(-0.24, 0.83, -0.21), 0.008, 3)
			for side in [-1.0, 1.0]:
				b.style(Color(1, 1, 1), 1.0, PART_ARM)
				b.capsule(Vector3(side * 0.16, 0.56, 0), Vector3(-0.22, 0.52, -0.22), 0.045, 5)
		UT.GOLEM:
			# "Slag golem": lumpy molten rock.
			_legs(b, 0.16, 0.22, 0.1)
			b.style(Color(0.33, 0.24, 0.24), 0.25)
			b.sphere(Vector3(0, 0.45, 0), 0.3, 9, 6, Vector3(1.15, 0.95, 0.95))
			b.sphere(Vector3(0, 0.74, -0.08), 0.15, 8, 5, Vector3(1.1, 0.85, 1))
			for side in [-1.0, 1.0]:
				b.sphere(Vector3(side * 0.3, 0.62, 0), 0.15, 7, 4)
				b.style(Color(0.33, 0.24, 0.24), 0.25, PART_ARM)
				b.capsule(Vector3(side * 0.36, 0.56, 0), Vector3(side * 0.45, 0.24, -0.08), 0.09, 6)
				b.sphere(Vector3(side * 0.46, 0.2, -0.1), 0.14, 7, 4)
				b.style(Color(0.33, 0.24, 0.24), 0.25)
			b.style(Color(1.0, 0.5, 0.1, 1.0))
			for p in [Vector3(0.08, 0.5, -0.29), Vector3(-0.13, 0.38, -0.27), Vector3(0.0, 0.33, -0.29), Vector3(-0.05, 0.75, -0.22), Vector3(0.07, 0.75, -0.22)]:
				b.sphere(p, 0.035, 5, 3)
		UT.WARLORD:
			# "Ash Warlord": horned, armoured, with a burning core and cape.
			_legs(b, 0.14, 0.28, 0.095)
			b.style(Color(1, 1, 1), 1.0)
			b.lathe([Vector2(0, 0.2), Vector2(0.2, 0.24), Vector2(0.27, 0.45), Vector2(0.3, 0.6), Vector2(0.2, 0.72), Vector2(0, 0.74)], 12)
			b.style(DARK)
			b.lathe([Vector2(0.29, 0.34), Vector2(0.3, 0.42), Vector2(0.27, 0.46)], 12)
			b.sphere(Vector3(0, 0.82, -0.04), 0.15, 10, 6)
			b.style(Color(1.0, 0.8, 0.2, 1.0))
			for side in [-1.0, 1.0]:
				b.sphere(Vector3(side * 0.055, 0.83, -0.18), 0.028, 5, 3)
			b.sphere(Vector3(0, 0.52, -0.27), 0.07, 8, 5)
			b.style(Color(0.95, 0.88, 0.7))
			for side in [-1.0, 1.0]:
				b.lathe([Vector2(0.065, 0), Vector2(0.045, 0.14), Vector2(0, 0.3)], 6, Transform3D(Basis(Vector3.BACK, -side * 0.75), Vector3(side * 0.11, 0.9, 0)))
			b.style(Color(0.28, 0.05, 0.12))
			b.lathe([Vector2(0.24, 0.66), Vector2(0.34, 0.36), Vector2(0.4, 0.06)], 10, Transform3D(Basis.from_scale(Vector3(1, 1, 0.45)), Vector3(0, 0, 0.18)))
			for side in [-1.0, 1.0]:
				b.style(GOLD.darkened(0.2))
				b.sphere(Vector3(side * 0.31, 0.66, 0), 0.13, 8, 5)
				b.style(Color(0.9, 0.9, 0.9), 1.0, PART_ARM)
				b.capsule(Vector3(side * 0.34, 0.6, 0), Vector3(side * 0.42, 0.3, -0.1), 0.09, 7)
			b.style(DARK, 0.0, PART_ARM)
			b.capsule(Vector3(0.43, 0.28, -0.1), Vector3(0.43, 0.75, -0.3), 0.035, 5)
			b.style(Color(1.0, 0.35, 0.1, 0.9), 0.0, PART_ARM)
			b.sphere(Vector3(0.43, 0.82, -0.33), 0.11, 7, 4)
		UT.GIANT:
			# Big golden brawler.
			var gold := Color(1.0, 0.74, 0.08)
			for side in [-1.0, 1.0]:
				b.style(gold.darkened(0.2), 0.0, PART_LEG_L if side < 0 else PART_LEG_R)
				b.capsule(Vector3(side * 0.12, 0.26, 0), Vector3(side * 0.12, 0.08, -0.02), 0.085, 6)
			b.style(gold)
			b.sphere(Vector3(0, 0.45, 0), 0.25, 10, 7, Vector3(1.15, 1.05, 0.95))
			b.sphere(Vector3(0, 0.76, -0.03), 0.16, 10, 6)
			_eyes(b, 0.78, -0.16, 0.055, 0.032)
			for side in [-1.0, 1.0]:
				b.style(gold, 0.0, PART_ARM)
				b.capsule(Vector3(side * 0.27, 0.54, 0), Vector3(side * 0.36, 0.24, -0.08), 0.095, 7)
		UT.CHAMP_DINO:
			# Flame-breathing lizard.
			_legs(b, 0.14, 0.24, 0.085)
			b.style(Color(1, 1, 1), 1.0)
			b.sphere(Vector3(0, 0.42, 0.04), 0.24, 10, 7, Vector3(1.0, 0.95, 1.2))
			b.capsule(Vector3(0, 0.55, -0.08), Vector3(0, 0.78, -0.2), 0.12, 8)
			b.sphere(Vector3(0, 0.84, -0.3), 0.16, 10, 6, Vector3(0.95, 0.85, 1.35))
			b.capsule(Vector3(0, 0.34, 0.24), Vector3(0, 0.14, 0.58), 0.09, 6)
			_eyes(b, 0.92, -0.42, 0.07, 0.032)
			b.style(Color(1.0, 0.8, 0.2, 0.6))
			for k in 6:
				var at := Vector3(0, 0.98 - k * 0.11, -0.2 + k * 0.11)
				b.lathe([Vector2(0.045, 0), Vector2(0, 0.14)], 4, Transform3D(Basis(Vector3.RIGHT, 0.5), at))
			b.style(Color(1.0, 0.4, 0.05, 1.0))
			b.sphere(Vector3(0, 0.78, -0.5), 0.05, 6, 4)
			for side in [-1.0, 1.0]:
				b.style(Color(0.9, 0.9, 0.9), 1.0, PART_ARM)
				b.capsule(Vector3(side * 0.2, 0.48, -0.1), Vector3(side * 0.26, 0.36, -0.3), 0.05, 5)
		UT.CHAMP_MECHA:
			# Plated war machine with twin blades.
			_legs(b, 0.14, 0.3, 0.075)
			b.style(METAL)
			b.rbox(Vector3(0, 0.48, 0), Vector3(0.46, 0.34, 0.3), 0.07)
			b.style(Color(1, 1, 1), 1.0)
			b.rbox(Vector3(0, 0.74, -0.03), Vector3(0.24, 0.18, 0.22), 0.06)
			for side in [-1.0, 1.0]:
				b.rbox(Vector3(side * 0.31, 0.6, 0), Vector3(0.2, 0.18, 0.28), 0.06)
			b.style(Color(0.4, 1.0, 1.0, 1.0))
			b.rbox(Vector3(0, 0.75, -0.145), Vector3(0.19, 0.04, 0.02), 0.008)
			b.sphere(Vector3(0, 0.5, -0.16), 0.06, 8, 5)
			for side in [-1.0, 1.0]:
				b.style(DARK, 0.0, PART_ARM)
				b.capsule(Vector3(side * 0.33, 0.54, 0), Vector3(side * 0.37, 0.3, -0.06), 0.065, 6)
				b.style(Color(0.5, 0.95, 1.0, 0.9), 0.0, PART_ARM)
				b.rbox(Vector3(side * 0.38, 0.28, -0.28), Vector3(0.04, 0.09, 0.42), 0.015)
	return b.commit()

## Copy of a unit mesh with the team colour multiplied into the tintable parts.
static func tinted(t: int, team: Color) -> ArrayMesh:
	var key := "tint_%d_%s" % [t, team.to_html()]
	if not _cache.has(key):
		var arrays := unit_mesh(t).surface_get_arrays(0)
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		for i in colors.size():
			var c := colors[i]
			var w := uv[i].x
			colors[i] = Color(lerpf(c.r, c.r * team.r, w), lerpf(c.g, c.g * team.g, w), lerpf(c.b, c.b * team.b, w), c.a)
		arrays[Mesh.ARRAY_COLOR] = colors
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_cache[key] = m
	return _cache[key]

# ------------------------------------------------------------------ props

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
