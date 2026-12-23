extends RefCounted
## Original soldier design, built in code and animated as a vertex-animation
## texture like every other unit: big head, shiny eyes, swinging feet and fists.
## Blue legionaries wear a helmet with a white plume, enemies grow horns.
## Colour alpha is the team-tint weight.

const RUN_FRAMES := 8
const ATTACK_FRAMES := 8
const TEX_W := 1024

const TEAM := Color(1, 1, 1, 1)
const TEAM_DARK := Color(0.45, 0.45, 0.5, 1)
const SKIN := Color(1.0, 0.82, 0.62, 0)
const WHITE := Color(1, 1, 1, 0)
const INK := Color(0.05, 0.05, 0.1, 0)
const GOLD := Color(1.0, 0.8, 0.2, 0)
const STEEL := Color(0.85, 0.9, 1.0, 0)
const BONE := Color(1.0, 0.93, 0.75, 0)

const KINDS := ["sprite", "guardian", "dasher", "imp", "brute", "sprinter"]

## Model faces -Z. Each part: centre, radii, colour, motion, segments, rings.
static func _parts(kind: String) -> Array:
	var foe := kind == "imp" or kind == "brute" or kind == "sprinter"
	var p := [
		[Vector3(0, 0.17, 0), Vector3(0.115, 0.12, 0.095), TEAM, "body", 9, 6],
		[Vector3(0, 0.355, 0), Vector3(0.15, 0.135, 0.14), TEAM if foe else SKIN, "head", 10, 7],
		[Vector3(-0.07, 0.04, 0), Vector3(0.05, 0.045, 0.07), TEAM_DARK, "foot_l", 6, 4],
		[Vector3(0.07, 0.04, 0), Vector3(0.05, 0.045, 0.07), TEAM_DARK, "foot_r", 6, 4],
		[Vector3(-0.145, 0.18, 0), Vector3(0.042, 0.042, 0.042), TEAM if foe else SKIN, "hand_l", 5, 4],
		[Vector3(0.145, 0.18, 0), Vector3(0.042, 0.042, 0.042), TEAM if foe else SKIN, "hand_r", 5, 4],
	]
	for side: float in [-1.0, 1.0]:
		p.append([Vector3(side * 0.058, 0.36, -0.122), Vector3(0.043, 0.052, 0.025), Color(1.0, 0.95, 0.35, 0) if foe else WHITE, "head", 6, 4])
		p.append([Vector3(side * 0.052, 0.355, -0.145), Vector3(0.019, 0.027, 0.012), INK, "head", 5, 4])
	if foe:
		for side: float in [-1.0, 1.0]:
			p.append([Vector3(side * 0.095, 0.475, 0), Vector3(0.036, 0.075, 0.036), BONE, "head", 5, 4])
			p.append([Vector3(side * 0.125, 0.535, -0.01), Vector3(0.019, 0.04, 0.019), BONE, "head", 4, 3])
			# Angry brows.
			p.append([Vector3(side * 0.06, 0.415, -0.128), Vector3(0.05, 0.014, 0.015), INK, "head", 4, 3])
	else:
		p.append([Vector3(0, 0.43, 0.012), Vector3(0.165, 0.095, 0.158), TEAM, "head", 10, 5])
		p.append([Vector3(0, 0.53, 0.04), Vector3(0.032, 0.062, 0.095), WHITE, "head", 6, 4])
		p.append([Vector3(0, 0.2, 0.1), Vector3(0.075, 0.075, 0.035), GOLD, "body", 6, 4])
	match kind:
		"guardian":
			p.append([Vector3(-0.17, 0.2, -0.08), Vector3(0.095, 0.125, 0.028), GOLD, "hand_l", 8, 5])
			p.append([Vector3(0.0, 0.53, 0.0), Vector3(0.05, 0.05, 0.05), GOLD, "head", 6, 4])
		"brute":
			p.append([Vector3(0.19, 0.27, -0.04), Vector3(0.062, 0.1, 0.062), STEEL, "hand_r", 6, 4])
		"dasher", "sprinter":
			p.append([Vector3(0, 0.26, 0.13), Vector3(0.09, 0.028, 0.09), WHITE if kind == "dasher" else GOLD, "body", 6, 3])
		_:
			if not foe:
				p.append([Vector3(0.155, 0.29, -0.035), Vector3(0.02, 0.115, 0.014), STEEL, "hand_r", 5, 4])
	return p

static func _offset(motion: String, attack: bool, k: float) -> Vector3:
	var s := sin(k * TAU)
	var bob := Vector3(0, absf(s) * (0.012 if attack else 0.035), 0)
	var lunge := Vector3(0, 0, -maxf(0.0, s) * 0.05) if attack else Vector3.ZERO
	match motion:
		"foot_l":
			return Vector3.ZERO if attack else Vector3(0, maxf(0.0, s) * 0.06, -s * 0.085)
		"foot_r":
			return Vector3.ZERO if attack else Vector3(0, maxf(0.0, -s) * 0.06, s * 0.085)
		"hand_r":
			if attack:
				return Vector3(0, maxf(0.0, -s) * 0.13, -maxf(0.0, s) * 0.16) + lunge
			return bob + Vector3(0, 0, -s * 0.07)
		"hand_l":
			return bob + lunge + (Vector3.ZERO if attack else Vector3(0, 0, s * 0.07))
		"head":
			return bob * 1.25 + lunge * 1.3
	return bob + lunge

## Same dictionary layout as ModelLibrary.unit().
static func build(kind: String) -> Dictionary:
	var parts := _parts(kind)
	var colours := PackedColorArray()
	var index := PackedInt32Array()
	var base := PackedVector3Array()
	var normals := PackedVector3Array()
	var owner := PackedInt32Array()
	for n in parts.size():
		var part: Array = parts[n]
		var centre: Vector3 = part[0]
		var r: Vector3 = part[1]
		var segs: int = part[4]
		var rings: int = part[5]
		var first := base.size()
		for j in rings + 1:
			var v := PI * j / rings
			for i in segs:
				var u := TAU * i / segs
				var d := Vector3(sin(v) * cos(u), cos(v), sin(v) * sin(u))
				base.append(centre + d * r)
				normals.append(Vector3(d.x / r.x, d.y / r.y, d.z / r.z).normalized())
				colours.append(part[2])
				owner.append(n)
		for j in rings:
			for i in segs:
				var a := first + j * segs + i
				var b := first + j * segs + (i + 1) % segs
				var c := a + segs
				var d := b + segs
				index.append_array(PackedInt32Array([a, c, b, b, c, d]))
	var verts := base.size()
	var rows := ceili(float(verts) / TEX_W)
	var frames := RUN_FRAMES + ATTACK_FRAMES
	var pos_img := Image.create(TEX_W, rows * frames, false, Image.FORMAT_RGBH)
	var nrm_img := Image.create(TEX_W, rows * frames, false, Image.FORMAT_RGBH)
	var rest := PackedVector3Array()
	for f in frames:
		var attack := f >= RUN_FRAMES
		var k := float(f % RUN_FRAMES) / RUN_FRAMES
		for i in verts:
			var p := base[i] + _offset(parts[owner[i]][3], attack, k)
			if f == 0:
				rest.append(p)
			var nr := normals[i]
			var x := i % TEX_W
			var y := f * rows + i / TEX_W
			pos_img.set_pixel(x, y, Color(p.x, p.y, p.z))
			nrm_img.set_pixel(x, y, Color(nr.x, nr.y, nr.z))
	var ids := PackedVector2Array()
	for i in verts:
		ids.append(Vector2(i, 0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = rest
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV2] = ids
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return {
		"mesh": mesh,
		"pos": ImageTexture.create_from_image(pos_img), "nrm": ImageTexture.create_from_image(nrm_img),
		"rows": rows, "run_frames": RUN_FRAMES, "attack_frames": ATTACK_FRAMES,
		"run_seconds": 0.5, "attack_seconds": 0.5,
	}
