class_name StaticBatcher
extends RefCounted

## Merges static MeshInstance3D decor that shares a material into one ArrayMesh.
##
## Why not MeshFactory.merge_sibling_meshes: SurfaceTool.append_from on
## PrimitiveMeshes emits renderer errors in the Godot 4.3 gl_compatibility
## headless dummy renderer, which fails CI. Reading surface arrays and calling
## ArrayMesh.add_surface_from_arrays is safe, and the "empty arrays" guard makes
## the whole pass a no-op on the dummy renderer (arrays come back empty there).
##
## Never call this on roots whose children are asserted by tests by node name
## (hamlet paths, village fences, ridge spurs, gate cobbles) and never on nodes
## with scripts, visibility ranges or metadata hints.


## Node names that tests/test_kingdom_progression.gd and tests/runtime_tests.gd
## assert on live building instances. They must survive merging by name, so they
## are tagged no_batch before a building is batched.
const PROTECTED_BUILDING_NODES := [
	"starter_keep_foundation", "starter_keep_timber_post", "starter_keep_warm_window",
	"starter_keep_roof_ridge", "starter_keep_roof_eave", "starter_keep_timber_brace",
	"starter_keep_corner_stone", "starter_keep_chimney", "starter_keep_corner_tower",
	"starter_keep_body", "starter_keep_roof", "starter_keep_banner", "castle_tower_roof",
	"starter_keep_lookout",
	"castle_outer_tower", "castle_keep_upper_storey", "castle_royal_banner",
	"castle_golden_dome", "castle_marble_column",
	# tests/runtime_tests.gd._scan_kingdom_art counts these three prefixes on the
	# live developed castle (castle_corner_roofs, castle_arrow_slits and
	# castle_tower_bands), so they stay as individual nodes too.
	"castle_tower_roof", "castle_arrow_slit", "castle_wall_arrow_slit", "castle_tower_stone_band",
	"barracks_stone_extension", "barracks_regiment_banner_large",
	# Keep authored architectural contract pieces individually addressable.
	"farm_barn_front_timber_post", "farm_barn_roof_ridge",
	"barracks_hall_front_timber_post", "barracks_hall_roof_fascia",
	"warehouse_stone_plinth",
]


static func _is_protected_name(node_name: String) -> bool:
	for protected in PROTECTED_BUILDING_NODES:
		if node_name.begins_with(str(protected)):
			return true
	return false


static func protect_building_nodes(root: Node3D) -> int:
	# Contract geometry is asserted by name on the live building, so it can never
	# be merged away. Returns how many nodes were protected.
	var tagged := 0
	if root == null:
		return 0
	for entry in root.find_children("*", "MeshInstance3D", true, false):
		var mi := entry as MeshInstance3D
		if mi == null:
			continue
		if _is_protected_name(String(mi.name)):
			mi.set_meta("no_batch", true)
			tagged += 1
	return tagged


static func batch_building(root: Node3D) -> int:
	# Buildings are subtrees of a scripted BuildingNode, which batch_static()
	# deliberately skips, so each building is batched from its model root instead.
	if root == null:
		return 0
	protect_building_nodes(root)
	return batch_static(root, true)


static func relative_transform(node: Node3D, ancestor: Node3D) -> Transform3D:
	return _rel(node, ancestor)


static func extract_meshes(root: Node3D) -> Array:
	# Flattens a batched model into reusable mesh entries: geometry plus the
	# transform relative to the model root (the root's own scale included, so a
	# fresh instance only has to copy it). Used by BuildingNode's template cache.
	var entries: Array = []
	if root == null:
		return entries
	# PrimitiveMesh resources do not have a surface RID on the headless dummy
	# renderer until they enter a live rendering backend. Keep their mesh
	# references in the template, but do not query surface metadata here.
	var dummy_renderer := DisplayServer.get_name() == "headless" or RenderingServer.get_video_adapter_name().to_lower().contains("dummy")
	for entry in root.find_children("*", "MeshInstance3D", true, false):
		var mi := entry as MeshInstance3D
		if mi == null or mi.mesh == null or mi.is_queued_for_deletion():
			continue
		if not dummy_renderer and mi.mesh.get_surface_count() == 0:
			continue
		var mat: Material = mi.material_override
		entries.append({
			"name": String(mi.name),
			"mesh": mi.mesh,
			"material": mat,
			"transform": root.transform * _rel(mi, root),
			"shadow": mi.cast_shadow,
			"detail": String(mi.name).begins_with("micro_detail"),
		})
	# Hollow named hulls. A keep body is a plain Node3D holding wall slabs: the
	# batcher merges those slabs into the shared mesh, which would delete the hull
	# itself. The name is a contract (the kingdom smoke test, the scene tests and
	# the progression swaps look it up on the live building), so it is emitted as
	# an anchor entry and re-created per instance as an empty Node3D.
	for entry in root.find_children("*", "Node3D", true, false):
		var holder := entry as Node3D
		if holder == null or holder is MeshInstance3D or holder is OmniLight3D:
			continue
		var holder_name := String(holder.name)
		if not _is_protected_name(holder_name):
			continue
		entries.append({
			"kind": "anchor",
			"name": holder_name,
			"transform": root.transform * _rel(holder, root),
		})
	# Torches carry an OmniLight3D. The merged geometry is shared between every
	# instance, but a light cannot be, so it is extracted as its own entry and
	# re-created per building (hidden until the camera is close, see BuildingNode).
	for entry in root.find_children("*", "OmniLight3D", true, false):
		var lamp := entry as OmniLight3D
		if lamp == null:
			continue
		entries.append({
			"kind": "light",
			"name": String(lamp.name),
			"transform": root.transform * _rel(lamp, root),
			"color": lamp.light_color,
			"energy": lamp.light_energy,
			"range": lamp.omni_range,
		})
	return entries


static func batch_static(root: Node3D, free_now := false) -> int:
	# free_now is for models that are not inside the SceneTree yet (a building
	# template): queue_free() there depends on a main loop, free() does not.
	if root == null:
		return 0
	# The dummy renderer cannot answer PrimitiveMesh surface queries before a
	# scene is rendered. Batching is visual-only, so preserve source nodes in
	# headless tests and let extract_meshes retain their mesh references.
	if DisplayServer.get_name() == "headless" or RenderingServer.get_video_adapter_name().to_lower().contains("dummy"):
		return 0
	var groups := {}
	_collect(root, root, groups)
	var saved := 0
	for key in groups:
		var g: Dictionary = groups[key]
		var nodes: Array = g["nodes"]
		if nodes.size() < 4:
			continue
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var uvs := PackedVector2Array()
		var cols := PackedColorArray()
		var idx := PackedInt32Array()
		var ok := true
		for n in nodes:
			if not is_instance_valid(n) or (n as MeshInstance3D).mesh == null:
				ok = false
				break
			var mi: MeshInstance3D = n
			var xf := _rel(mi, root)
			var nrm_xf: Basis = xf.basis.inverse().transposed()
			for s in mi.mesh.get_surface_count():
				var a := mi.mesh.surface_get_arrays(s)
				if a == null or a.size() <= Mesh.ARRAY_VERTEX or a[Mesh.ARRAY_VERTEX] == null:
					ok = false
					break
				var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				if v.is_empty():
					ok = false
					break
				var raw_n = a[Mesh.ARRAY_NORMAL]
				var raw_u = a[Mesh.ARRAY_TEX_UV]
				var raw_c = a[Mesh.ARRAY_COLOR]
				var raw_i = a[Mesh.ARRAY_INDEX]
				var base := verts.size()
				for i in v.size():
					verts.append(xf * v[i])
					var nrm := Vector3.UP
					if raw_n != null and i < (raw_n as PackedVector3Array).size():
						nrm = (raw_n as PackedVector3Array)[i]
					norms.append((nrm_xf * nrm).normalized())
					var uv := Vector2.ZERO
					if raw_u != null and i < (raw_u as PackedVector2Array).size():
						uv = (raw_u as PackedVector2Array)[i]
					uvs.append(uv)
					var col := Color.WHITE
					if raw_c != null and i < (raw_c as PackedColorArray).size():
						col = (raw_c as PackedColorArray)[i]
					cols.append(col)
				if raw_i == null or (raw_i as PackedInt32Array).is_empty():
					for i in v.size():
						idx.append(base + i)
				else:
					for i in (raw_i as PackedInt32Array):
						idx.append(base + i)
			if not ok:
				break
		if not ok or verts.is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_TEX_UV] = uvs
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_INDEX] = idx
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mat: Material = g["mat"]
		if mat != null and am.get_surface_count() > 0:
			am.surface_set_material(0, mat)
		var batched := MeshInstance3D.new()
		batched.name = "batched_%s" % str(key).replace("/", "_").replace(":", "_")
		batched.mesh = am
		batched.material_override = mat
		batched.cast_shadow = g["shadow"]
		root.add_child(batched)
		for n in nodes:
			if not is_instance_valid(n):
				continue
			if free_now:
				n.free()
			else:
				n.queue_free()
		saved += nodes.size() - 1
	return saved


static func _rel(mi: Node3D, ancestor: Node3D) -> Transform3D:
	var t := mi.transform
	var p := mi.get_parent()
	while p != null and p != ancestor:
		t = p.transform * t
		p = p.get_parent()
	return t


static func _collect(node: Node, root: Node3D, groups: Dictionary) -> void:
	# A nested batch can still have source meshes awaiting queue_free(). Merging
	# those again duplicates triangles and defeats the draw-call saving.
	if node.is_queued_for_deletion():
		return
	if node is MeshInstance3D and not (node is MultiMeshInstance3D):
		var mi := node as MeshInstance3D
		var skip := mi.get_script() != null or mi.visibility_range_end > 0.0 or mi.has_meta("no_batch")
		var p := mi.get_parent()
		while p != null and p != root and not skip:
			if p.get_script() != null:
				skip = true
			p = p.get_parent()
		var mat: Material = null
		if not skip and mi.skin != null:
			# A skinned mesh merged into a static buffer loses its skeleton.
			skip = true
		if not skip and mi.mesh != null and mi.mesh.get_surface_count() > 0:
			mat = mi.material_override
			if mat == null:
				mat = mi.mesh.surface_get_material(0)
				# One merged surface carries one material: a multi-surface mesh whose
				# surfaces differ would lose every material but the first.
				for s in range(1, mi.mesh.get_surface_count()):
					if mi.mesh.surface_get_material(s) != mat:
						skip = true
						break
			if mat == null:
				# Unmaterialed meshes cannot be merged without changing their look.
				skip = true
		if not skip:
			var rid_id := 0
			if mat != null:
				rid_id = mat.get_rid().get_id()
			var key := "%d|%d" % [rid_id, mi.cast_shadow]
			if not groups.has(key):
				groups[key] = {"nodes": [], "mat": mat, "shadow": mi.cast_shadow}
			groups[key]["nodes"].append(mi)
	for c in node.get_children():
		_collect(c, root, groups)
