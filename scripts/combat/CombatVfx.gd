class_name CombatVfx
extends RefCounted

## Compatibility-safe combat spectacle: unshaded emissive meshes + tweens.
## No extra Omni lights. Counts drop on low quality.


static func _quality() -> String:
	var main_loop := Engine.get_main_loop()
	if main_loop is SceneTree:
		var state := (main_loop as SceneTree).root.get_node_or_null("GameState")
		if state != null and state.has_method("quality"):
			return str(state.call("quality"))
	return "med"


static func _budget() -> int:
	var q := _quality()
	if q == "low":
		return 4
	if q == "high":
		return 12
	return 8


static func _fx_mat(color: Color, energy := 1.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = energy > 0.05
	if m.emission_enabled:
		m.emission = Color(color.r, color.g, color.b)
		m.emission_energy_multiplier = energy
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _fade(parent: Node3D, mi: MeshInstance3D, mat: StandardMaterial3D, sec: float, scale_to: Vector3, rise := Vector3.ZERO, recycle := false) -> void:
	if parent == null or mi == null:
		return
	var tw := parent.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", scale_to, sec)
	if rise != Vector3.ZERO:
		tw.tween_property(mi, "position", mi.position + rise, sec)
	var faded := Color(mat.albedo_color.r, mat.albedo_color.g, mat.albedo_color.b, 0.0)
	tw.tween_property(mat, "albedo_color", faded, sec)
	tw.set_parallel(false)
	tw.tween_callback(func() -> void:
		if is_instance_valid(mi):
			if recycle:
				mi.visible = false
				mi.set_meta("fx_busy", false)
			else:
				mi.queue_free()
	)


static func _acquire_pool(parent: Node3D, key: String, cap: int, mesh: Mesh, mat: Material) -> MeshInstance3D:
	if parent == null:
		return null
	var pool: Array = parent.get_meta(key, [])
	for i in range(pool.size() - 1, -1, -1):
		if not is_instance_valid(pool[i]):
			pool.remove_at(i)
	var mi: MeshInstance3D = null
	for candidate in pool:
		var item := candidate as MeshInstance3D
		if is_instance_valid(item) and not bool(item.get_meta("fx_busy", false)):
			mi = item
			break
	if mi == null:
		if pool.size() >= cap:
			return null
		mi = _mesh(parent, mesh, Vector3.ZERO, mat)
		mi.set_meta("fx_busy", false)
		pool.append(mi)
		parent.set_meta(key, pool)
	else:
		mi.mesh = mesh
		mi.material_override = mat
	mi.visible = true
	mi.scale = Vector3.ONE
	mi.set_meta("fx_busy", true)
	return mi


static func skill_burst(parent: Node3D, pos: Vector3, color: Color, kind := "aoe", direction := Vector3.RIGHT) -> void:
	if parent == null:
		return
	var flat_direction := direction
	flat_direction.y = 0.0
	if flat_direction.length() < 0.05:
		flat_direction = Vector3.RIGHT
	flat_direction = flat_direction.normalized()
	_shock_ring(parent, pos, color, 9.2 if kind == "aoe" else 6.4)
	_core_flash(parent, pos + Vector3(0, 1.05, 0), color)
	match kind:
		"heal":
			_rising_wisps(parent, pos, color)
			_soft_dome(parent, pos, color, 1.15)
		"shield":
			_soft_dome(parent, pos, color, 1.55)
			_shock_ring(parent, pos + Vector3(0, 0.55, 0), color.lightened(0.2), 4.2)
		"buff":
			_orbit_motes(parent, pos, color)
			_rising_wisps(parent, pos, color)
		"charge":
			_dash_streak(parent, pos, color, flat_direction)
			_spray(parent, pos + Vector3(0, 0.7, 0), color, _budget())
		_:
			_pillars(parent, pos, color)
			_crater(parent, pos)
			_spray(parent, pos + Vector3(0, 0.85, 0), color, _budget() + 2)


static func boulder_impact(parent: Node3D, pos: Vector3) -> void:
	if parent == null:
		return
	var ring := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.34
	ring_mesh.outer_radius = 0.62
	ring.mesh = ring_mesh
	ring.position = pos + Vector3(0, 0.07, 0)
	var ring_mat := _fx_mat(Color(0.92, 0.62, 0.22, 0.78), 2.1)
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ring)
	_fade(parent, ring, ring_mat, 0.52, Vector3(5.4, 1.2, 5.4))
	var inner := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.18
	cyl.bottom_radius = 0.55
	cyl.height = 0.08
	inner.mesh = cyl
	inner.position = pos + Vector3(0, 0.05, 0)
	var inner_mat := _fx_mat(Color(1.0, 0.78, 0.28, 0.7), 2.4)
	inner.material_override = inner_mat
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inner)
	_fade(parent, inner, inner_mat, 0.28, Vector3(3.6, 1.0, 3.6))
	var puff_count := 3 if _quality() == "low" else (5 if _quality() == "med" else 8)
	for i in range(puff_count):
		var angle := TAU * float(i) / float(puff_count)
		var puff := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.18
		sphere.height = 0.36
		puff.mesh = sphere
		puff.position = pos + Vector3(cos(angle) * 0.46, 0.18, sin(angle) * 0.46)
		var dust_mat := _fx_mat(Color(0.52, 0.42, 0.30, 0.58), 0.0)
		puff.material_override = dust_mat
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(puff)
		_fade(parent, puff, dust_mat, 0.7, Vector3(2.4, 1.7, 2.4), Vector3(cos(angle) * 0.7, 0.55, sin(angle) * 0.7))
	_spray(parent, pos + Vector3(0, 0.4, 0), Color(0.95, 0.55, 0.18, 0.9), _budget())
	_crater(parent, pos)


static func melee_hit(parent: Node3D, from: Vector3, to: Vector3, color: Color) -> void:
	if parent == null:
		return
	var mid := from.lerp(to, 0.62) + Vector3(0, 0.98, 0)
	var sm := _fx_mat(Color(color.r, color.g, color.b, 0.94), 2.8)
	var slash := _acquire_pool(parent, "combat_vfx_slash_pool", 6, _make_slash_arc(1.12, 0.14, 20), sm)
	if slash == null:
		_spray(parent, to + Vector3(0, 0.9, 0), color, maxi(4, _budget() - 2))
		return
	slash.position = mid
	var facing := to - from
	facing.y = 0.0
	if facing.length() > 0.04:
		slash.look_at(mid + facing, Vector3.UP)
	slash.rotation_degrees.z = 22.0
	_fade(parent, slash, sm, 0.2, Vector3(1.3, 1.3, 1.0), Vector3.ZERO, true)
	_spray(parent, to + Vector3(0, 0.9, 0), color, maxi(4, _budget() - 2))


static func _make_slash_arc(radius: float, width: float, segments: int) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner := maxf(0.05, radius - width)
	for i in range(segments):
		var a0 := lerpf(-1.12, 1.12, float(i) / float(segments))
		var a1 := lerpf(-1.12, 1.12, float(i + 1) / float(segments))
		var outer0 := Vector3(cos(a0) * radius, sin(a0) * radius, 0)
		var inner0 := Vector3(cos(a0) * inner, sin(a0) * inner, 0)
		var outer1 := Vector3(cos(a1) * radius, sin(a1) * radius, 0)
		var inner1 := Vector3(cos(a1) * inner, sin(a1) * inner, 0)
		surface.add_vertex(outer0)
		surface.add_vertex(inner0)
		surface.add_vertex(outer1)
		surface.add_vertex(inner0)
		surface.add_vertex(inner1)
		surface.add_vertex(outer1)
	surface.generate_normals()
	return surface.commit()


static func unit_hit(unit: Node3D) -> void:
	if unit == null or not unit.is_inside_tree():
		return
	var parent := unit.get_parent()
	if not (parent is Node3D):
		return
	var col := Color(1.0, 0.72, 0.28, 0.9)
	if unit is UnitActor and (unit as UnitActor).team != 0:
		col = Color(0.95, 0.28, 0.18, 0.9)
	_spray(parent as Node3D, unit.global_position + Vector3(0, 0.95, 0), col, maxi(3, _budget() - 4))
	var sph := SphereMesh.new()
	sph.radius = 0.22
	sph.height = 0.44
	var fm := _fx_mat(Color(1.0, 0.92, 0.75, 0.55), 2.8)
	var flash := _acquire_pool(parent as Node3D, "combat_vfx_flash_pool", 8, sph, fm)
	if flash == null:
		return
	flash.position = unit.global_position + Vector3(0, 1.0, 0)
	_fade(parent as Node3D, flash, fm, 0.16, Vector3(2.2, 2.2, 2.2), Vector3.ZERO, true)


static func death_burst(parent: Node3D, pos: Vector3, team: int) -> void:
	if parent == null:
		return
	var col := Color(0.18, 0.62, 0.58, 0.85) if team == 0 else Color(0.72, 0.14, 0.12, 0.85)
	_shock_ring(parent, pos, col, 3.4)
	_core_flash(parent, pos + Vector3(0, 0.85, 0), col)
	_spray(parent, pos + Vector3(0, 0.8, 0), col, _budget())
	if _quality() != "low":
		_rising_wisps(parent, pos, col)


static func trail_interval() -> float:
	var q := _quality()
	if q == "low":
		return 1000.0
	return 0.045 if q == "high" else 0.085


static func trail_ghost(parent: Node3D, pos: Vector3, kind: String) -> void:
	if parent == null:
		return
	var quality := _quality()
	if quality == "low":
		return
	var trail_cap := 28 if quality == "high" else 14
	var pool: Array = parent.get_meta("combat_vfx_trail_pool", [])
	# Remove freed references in place; never scan the parent's full child list.
	for i in range(pool.size() - 1, -1, -1):
		if not is_instance_valid(pool[i]):
			pool.remove_at(i)
	var mi: MeshInstance3D = null
	for candidate in pool:
		var trail := candidate as MeshInstance3D
		if is_instance_valid(trail) and not bool(trail.get_meta("combat_vfx_trail_busy", false)):
			mi = trail
			break
	if mi == null:
		if pool.size() >= trail_cap:
			return
		var sphere := SphereMesh.new()
		var material := _fx_mat(Color(0.72, 0.52, 0.22, 0.42), 1.8)
		mi = _mesh(parent, sphere, pos, material)
		mi.add_to_group("combat_vfx_trail")
		mi.set_meta("combat_vfx_trail_busy", false)
		pool.append(mi)
		parent.set_meta("combat_vfx_trail_pool", pool)
	var col := Color(0.72, 0.52, 0.22, 0.42)
	var radius := 0.06
	if kind == "magic":
		col = Color(0.45, 0.72, 1.0, 0.55)
		radius = 0.09
	elif kind == "boulder":
		col = Color(1.0, 0.55, 0.18, 0.5)
		radius = 0.14
	var sphere_mesh := mi.mesh as SphereMesh
	sphere_mesh.radius = radius
	sphere_mesh.height = radius * 2.0
	var mat := mi.material_override as StandardMaterial3D
	mat.albedo_color = col
	mat.emission = Color(col.r, col.g, col.b)
	mat.emission_energy_multiplier = 1.8
	mi.position = pos
	mi.scale = Vector3.ONE
	mi.visible = true
	mi.set_meta("combat_vfx_trail_busy", true)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(0.15, 0.15, 0.15), 0.22)
	tw.tween_property(mat, "albedo_color", Color(col.r, col.g, col.b, 0.0), 0.22)
	tw.set_parallel(false)
	tw.tween_callback(func() -> void:
		if is_instance_valid(mi):
			mi.visible = false
			mi.set_meta("combat_vfx_trail_busy", false)
	)


static func projectile_impact(parent: Node3D, pos: Vector3, kind: String) -> void:
	if parent == null:
		return
	if kind == "boulder":
		boulder_impact(parent, pos)
		return
	if kind == "magic":
		_shock_ring(parent, pos, Color(0.45, 0.75, 1.0), 3.8)
		_core_flash(parent, pos + Vector3(0, 0.7, 0), Color(0.55, 0.82, 1.0))
		_spray(parent, pos + Vector3(0, 0.8, 0), Color(0.5, 0.8, 1.0, 0.95), _budget())
		_soft_dome(parent, pos, Color(0.42, 0.72, 1.0, 0.55), 0.85)
		return
	_spray(parent, pos + Vector3(0, 0.85, 0), Color(0.95, 0.82, 0.35, 0.9), maxi(3, _budget() - 3))
	var dust := MeshInstance3D.new()
	var puff := SphereMesh.new()
	puff.radius = 0.22
	puff.height = 0.36
	dust.mesh = puff
	dust.position = pos + Vector3(0, 0.18, 0)
	var dust_mat := _fx_mat(Color(0.48, 0.40, 0.28, 0.55), 0.0)
	dust.material_override = dust_mat
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(dust)
	_fade(parent, dust, dust_mat, 0.55, Vector3(2.2, 1.4, 2.2), Vector3(0, 0.35, 0))
	var spark := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.05, 0.05, 0.42)
	spark.mesh = box
	spark.position = pos + Vector3(0, 0.9, 0)
	var sm := _fx_mat(Color(1.0, 0.92, 0.55, 0.9), 2.4)
	spark.material_override = sm
	spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(spark)
	_fade(parent, spark, sm, 0.14, Vector3(0.2, 0.2, 1.8))


static func _shock_ring(parent: Node3D, pos: Vector3, color: Color, grow: float) -> void:
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.48
	torus.outer_radius = 0.62
	torus.rings = 10
	torus.ring_segments = 24
	mi.mesh = torus
	mi.position = pos + Vector3(0, 0.075, 0)
	var m := _fx_mat(Color(color.r, color.g, color.b, 0.78), 2.5)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	_fade(parent, mi, m, 0.54, Vector3(grow, 1.0, grow))


static func _core_flash(parent: Node3D, pos: Vector3, color: Color) -> void:
	var glow := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.32
	sph.height = 0.64
	glow.mesh = sph
	glow.position = pos
	var m := _fx_mat(Color(color.r, color.g, color.b, 0.85), 2.8)
	glow.material_override = m
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(glow)
	_fade(parent, glow, m, 0.38, Vector3(2.8, 2.8, 2.8), Vector3(0, 0.35, 0))


static func _crater(parent: Node3D, pos: Vector3) -> void:
	var crater := MeshInstance3D.new()
	var cq := QuadMesh.new()
	cq.size = Vector2(1.85, 1.85)
	crater.mesh = cq
	crater.rotation_degrees = Vector3(-90, 0, 0)
	crater.position = pos + Vector3(0, 0.03, 0)
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.16, 0.13, 0.11, 0.42)
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var iron := ArtMaterials.texture(ArtMaterials.METAL_TEX)
	if iron:
		cm.albedo_texture = iron
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	crater.material_override = cm
	crater.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(crater)
	var ctw := parent.create_tween()
	ctw.tween_property(cm, "albedo_color", Color(0.16, 0.13, 0.11, 0.0), 3.6)
	ctw.tween_callback(func() -> void:
		if is_instance_valid(crater):
			crater.queue_free()
	)


static func _pooled_sphere(parent: Node3D, pos: Vector3, color: Color, duration: float, end_scale: Vector3, rise: Vector3, energy: float) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var pool: Array = parent.get_meta("combat_vfx_particle_pool", [])
	for i in range(pool.size() - 1, -1, -1):
		if not is_instance_valid(pool[i]):
			pool.remove_at(i)
	var mi: MeshInstance3D = null
	for candidate in pool:
		var pooled := candidate as MeshInstance3D
		if is_instance_valid(pooled) and not bool(pooled.get_meta("combat_vfx_busy", false)):
			mi = pooled
			break
	var cap := 48 if _quality() == "high" else 28
	if mi == null:
		if pool.size() >= cap:
			return
		var sphere := SphereMesh.new()
		sphere.radius = 0.07
		sphere.height = 0.14
		var material := _fx_mat(Color.WHITE, energy)
		mi = _mesh(parent, sphere, pos, material)
		pool.append(mi)
		parent.set_meta("combat_vfx_particle_pool", pool)
	var mat := mi.material_override as StandardMaterial3D
	var active_color := color
	mat.albedo_color = active_color
	mat.emission = Color(active_color.r, active_color.g, active_color.b)
	mat.emission_energy_multiplier = energy
	mi.position = pos
	mi.scale = Vector3.ONE
	mi.visible = true
	mi.set_meta("combat_vfx_busy", true)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", end_scale, duration)
	if rise != Vector3.ZERO:
		tw.tween_property(mi, "position", pos + rise, duration)
	var faded := Color(active_color.r, active_color.g, active_color.b, 0.0)
	tw.tween_property(mat, "albedo_color", faded, duration)
	tw.set_parallel(false)
	tw.tween_callback(func() -> void:
		if not is_instance_valid(mi):
			return
		mi.visible = false
		mi.scale = Vector3.ONE
		mi.set_meta("combat_vfx_busy", false)
	)


static func _spray(parent: Node3D, pos: Vector3, color: Color, count: int) -> void:
	var cap := 24 if _quality() == "high" else (16 if _quality() == "med" else 8)
	for i in range(count):
		var a := TAU * float(i) / float(maxi(1, count)) + float(i) * 0.17
		if i >= cap:
			break
		var fly := Vector3(cos(a) * 0.85, 0.35 + float(i % 3) * 0.18, sin(a) * 0.85)
		_pooled_sphere(parent, pos, Color(color.r, color.g, color.b, 0.92), 0.34, Vector3(0.15, 0.15, 0.15), fly, 2.0)


static func _rising_wisps(parent: Node3D, pos: Vector3, color: Color) -> void:
	var n := _budget()
	for i in range(n):
		var a := TAU * float(i) / float(n)
		var offset := Vector3(cos(a) * 0.45, 0.2, sin(a) * 0.45)
		_pooled_sphere(parent, pos + offset, Color(color.r, color.g, color.b, 0.8), 0.85, Vector3(0.2, 1.6, 0.2), Vector3(0, 1.8, 0), 1.8)


static func _soft_dome(parent: Node3D, pos: Vector3, color: Color, size: float) -> void:
	var sph := SphereMesh.new()
	sph.radius = 0.85
	sph.height = 1.7
	var mat := _fx_mat(Color(color.r, color.g, color.b, 0.38), 1.4)
	var mi := _mesh(parent, sph, pos + Vector3(0, 0.9, 0), mat)
	_fade(parent, mi, mat, 0.7, Vector3(size, size, size))


static func _orbit_motes(parent: Node3D, pos: Vector3, color: Color) -> void:
	var n := maxi(5, _budget())
	var orbit := Node3D.new()
	orbit.name = "buff_orbit"
	orbit.position = pos
	parent.add_child(orbit)
	for i in range(n):
		var a := TAU * float(i) / float(n)
		var sph := SphereMesh.new()
		sph.radius = 0.06
		sph.height = 0.12
		var mat := _fx_mat(Color(color.r, color.g, color.b, 0.94), 2.4)
		var mi := _mesh(orbit, sph, Vector3(cos(a) * 0.78, 1.05 + sin(a * 2.0) * 0.16, sin(a) * 0.78), mat)
		_fade(orbit, mi, mat, 0.82, Vector3(0.18, 0.18, 0.18), Vector3(0, 0.28, 0))
	var tw := parent.create_tween()
	tw.tween_property(orbit, "rotation:y", TAU, 0.82).from(0.0)
	tw.tween_callback(func() -> void:
		if is_instance_valid(orbit):
			orbit.queue_free()
	)


static func _dash_streak(parent: Node3D, pos: Vector3, color: Color, direction: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(0.22, 0.12, 2.4)
	var mat := _fx_mat(Color(color.r, color.g, color.b, 0.9), 2.7)
	var origin := pos + direction * 0.9 + Vector3(0, 0.9, 0)
	var mi := _mesh(parent, box, origin, mat)
	mi.look_at(origin + direction, Vector3.UP)
	_fade(parent, mi, mat, 0.32, Vector3(0.2, 0.2, 1.65), direction * 1.4)


static func _pillars(parent: Node3D, pos: Vector3, color: Color) -> void:
	var n := 5 if _quality() == "low" else 8
	for i in range(n):
		var a := TAU * float(i) / float(n)
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.04
		cyl.bottom_radius = 0.09
		cyl.height = 1.6
		var mat := _fx_mat(Color(color.r, color.g, color.b, 0.72), 2.0)
		var mi := _mesh(parent, cyl, pos + Vector3(cos(a) * 0.9, 0.85, sin(a) * 0.9), mat)
		_fade(parent, mi, mat, 0.45, Vector3(0.2, 2.2, 0.2), Vector3(0, 0.6, 0))


static func structure_collapse(parent: Node3D, pos: Vector3, kind: String) -> void:
	if parent == null:
		return
	var dust := Color(0.55, 0.46, 0.34, 0.7)
	_shock_ring(parent, pos, Color(0.72, 0.58, 0.32), 6.2 if kind == "tower" else 5.0)
	_spray(parent, pos + Vector3(0, 0.7, 0), Color(0.82, 0.68, 0.42, 0.9), _budget())
	var puff_n := 3 if _quality() == "low" else 6
	for i in range(puff_n):
		var a := TAU * float(i) / float(puff_n)
		var sph := SphereMesh.new()
		sph.radius = 0.22 if kind == "tower" else 0.18
		sph.height = sph.radius * 2.0
		var mat := _fx_mat(dust, 0.0)
		var mi := _mesh(parent, sph, pos + Vector3(cos(a) * 0.4, 0.22, sin(a) * 0.4), mat)
		_fade(parent, mi, mat, 0.85, Vector3(2.6, 1.8, 2.6), Vector3(cos(a) * 0.8, 0.7, sin(a) * 0.8))
	_crater(parent, pos)


static func tumble_debris(root: Node3D) -> void:
	if root == null or not root.is_inside_tree():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 331907
	for child in root.get_children():
		if not (child is Node3D):
			continue
		var n := child as Node3D
		var rest := n.position
		n.position = rest + Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(0.9, 2.2), rng.randf_range(-0.12, 0.12))
		var rest_rot := n.rotation_degrees
		n.rotation_degrees = rest_rot + Vector3(rng.randf_range(-40.0, 40.0), 0.0, rng.randf_range(-25.0, 25.0))
		var tw := root.create_tween()
		tw.set_parallel(true)
		tw.tween_property(n, "position", rest, 0.55).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_property(n, "rotation_degrees", rest_rot, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
