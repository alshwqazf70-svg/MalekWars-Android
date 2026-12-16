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


static func batch_static(root: Node3D) -> int:
	if root == null:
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
			if is_instance_valid(n):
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
	if node is MeshInstance3D and not (node is MultiMeshInstance3D):
		var mi := node as MeshInstance3D
		var skip := mi.get_script() != null or mi.visibility_range_end > 0.0 or mi.has_meta("no_batch")
		var p := mi.get_parent()
		while p != null and p != root and not skip:
			if p.get_script() != null:
				skip = true
			p = p.get_parent()
		var mat: Material = null
		if not skip and mi.mesh != null and mi.mesh.get_surface_count() > 0:
			mat = mi.material_override
			if mat == null:
				mat = mi.mesh.surface_get_material(0)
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
