class_name EnvironmentBuilder
extends RefCounted


static func build(parent: Node3D, biome: String, half: Vector2, quality: String, rng: RandomNumberGenerator) -> void:
	MeshFactory.set_quality(quality)
	var ground_col := Color(0.27, 0.42, 0.22)
	var sky_top := Color(0.45, 0.62, 0.78)
	match biome:
		"forest":
			ground_col = Color(0.16, 0.32, 0.16)
			sky_top = Color(0.32, 0.42, 0.38)
		"desert":
			ground_col = Color(0.72, 0.58, 0.32)
			sky_top = Color(0.78, 0.7, 0.48)
		"snow":
			ground_col = Color(0.82, 0.86, 0.88)
			sky_top = Color(0.7, 0.78, 0.85)
		"fortress":
			ground_col = Color(0.38, 0.36, 0.32)
			sky_top = Color(0.4, 0.42, 0.45)
		"cave":
			ground_col = Color(0.18, 0.16, 0.2)
			sky_top = Color(0.12, 0.1, 0.16)
		"kingdom":
			ground_col = Color(0.30, 0.52, 0.22)
		_:
			pass
	var ground := MeshFactory.make_ground(half * 2.0, ground_col)
	parent.add_child(ground)
	if biome == "kingdom":
		var yard := MeshFactory.make_ground(Vector2(32, 28), Color(0.34, 0.56, 0.24))
		yard.position = Vector3(0, 0.012, 0)
		parent.add_child(yard)
		var plaza := MeshFactory.make_ground(Vector2(10, 10), Color(0.48, 0.40, 0.28))
		plaza.position = Vector3(0, 0.022, 0)
		parent.add_child(plaza)
		var inner := MeshFactory.make_ground(Vector2(4.8, 4.8), Color(0.55, 0.46, 0.32))
		inner.position = Vector3(0, 0.034, 0)
		parent.add_child(inner)
	# river / road
	if biome in ["meadow", "kingdom", "forest"]:
		var road := MeshFactory.make_ground(Vector2(4.2, half.y * 2.0), Color(0.42, 0.34, 0.22))
		road.position = Vector3(0, 0.02, 0)
		parent.add_child(road)
		if biome != "kingdom":
			var water := MeshFactory.make_ground(Vector2(2.2, half.y * 1.4), Color(0.22, 0.42, 0.55))
			water.position = Vector3(half.x * 0.55, 0.03, 2)
			parent.add_child(water)
	if biome == "fortress":
		for x in [-18, 18]:
			var wall := MeshFactory.make_building("walls", 3)
			wall.position = Vector3(x, 0, 0)
			wall.rotation_degrees.y = 90 if x > 0 else -90
			parent.add_child(wall)
	var tree_n := 10
	if quality == "low":
		tree_n = 4
	elif quality == "high":
		tree_n = 18
	if biome == "forest":
		tree_n *= 2
	if biome in ["desert", "cave", "fortress"]:
		tree_n = mini(tree_n, 6)
	for i in tree_n:
		var t: Node3D
		if biome == "kingdom" and i % 3 == 0:
			t = MeshFactory.make_palm(rng)
		else:
			t = MeshFactory.make_tree(biome if biome != "kingdom" else "meadow", rng)
		var ang := rng.randf() * TAU
		var rad := 8.0 + rng.randf() * (mini(half.x, half.y) - 10.0)
		t.position = Vector3(cos(ang) * rad, 0, sin(ang) * rad)
		if t.position.length() < 7.0:
			continue
		parent.add_child(t)
	var rocks := 6 if quality != "low" else 3
	for i in rocks:
		var r := MeshFactory.make_rock(rng)
		r.position = Vector3(rng.randf_range(-half.x + 4, half.x - 4), 0, rng.randf_range(-half.y + 4, half.y - 4))
		parent.add_child(r)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-52, -28, 0)
	light.light_energy = 1.15 if biome != "cave" else 0.7
	light.shadow_enabled = quality == "high"
	parent.add_child(light)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0, 8, 0)
	fill.light_energy = 0.35
	fill.omni_range = 40
	parent.add_child(fill)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = sky_top
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = sky_top.lightened(0.15)
	e.ambient_light_energy = 0.55
	e.fog_enabled = biome == "forest" or biome == "cave"
	if e.fog_enabled:
		e.fog_light_color = sky_top
		e.fog_density = 0.008
	env.environment = e
	parent.add_child(env)
