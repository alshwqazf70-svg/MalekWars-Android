class_name BridgeVisual
extends RefCounted

static func make(record: Dictionary, preview := false, valid := true) -> Node3D:
	var root := Node3D.new()
	root.name = "WoodenBridge_" + str(record.get("id", "preview"))
	root.position = Vector3(float(record.x), 0, float(record.z))
	root.rotation.y = float(record.yaw)
	var length := float(record.length)
	var complete := str(record.get("state", "")) == "complete"
	var share := 1.0 if complete or preview else clampf(float(record.get("work", 0)) / (length * BridgeRules.SECONDS_PER_METRE), 0.0, 0.98)
	var wood := ArtMaterials.wood(Color(0.62, 0.40, 0.21), MeshFactory.current_quality())
	var ghost := StandardMaterial3D.new()
	ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost.albedo_color = Color(0.20, 0.90, 0.55, 0.48) if valid else Color(0.95, 0.16, 0.12, 0.48)
	ghost.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var count := ceili(length / 0.4)
	for i in count:
		# StaticBatcher merges geometry without inheriting per-source visibility.
		# Omit unfinished planks so batching cannot reveal a complete deck early.
		if not preview and float(i) / count > share:
			continue
		var x := -length * 0.5 + (float(i) + 0.5) * length / float(count)
		var point := BridgeRules.endpoint(record, -1) + Vector3.RIGHT.rotated(Vector3.UP, float(record.yaw)) * (x + length * 0.5)
		var y := BridgeRules.surface_height(record, point)
		var plank := MeshFactory.add_box(root, Vector3(x, y - 0.09, 0), Vector3(length / count - 0.012, 0.18, BridgeRules.WIDTH), Color(0.62, 0.40, 0.21))
		plank.material_override = ghost if preview else wood
		plank.rotation.z = atan2(float(record.deck_y) - float(record.bank_a), length * 0.5) if x < 0 else atan2(float(record.bank_b) - float(record.deck_y), length * 0.5)
	# Two ramp colliders per crossing, independent of the plank count.
	if complete:
		var body := StaticBody3D.new()
		body.name = "CompletedBridgeCollision"
		root.add_child(body)
		for side in [-1.0, 1.0]:
			var bank := float(record.bank_a) if side < 0 else float(record.bank_b)
			var rise: float = (float(record.deck_y) - bank) * -float(side)
			var collision := CollisionShape3D.new()
			collision.position = Vector3(side * length * 0.25, (bank + float(record.deck_y)) * 0.5 - 0.09, 0)
			collision.rotation.z = atan2(rise, length * 0.5)
			var box := BoxShape3D.new()
			box.size = Vector3(sqrt(length * length * 0.25 + rise * rise), 0.18, BridgeRules.WIDTH)
			collision.shape = box
			body.add_child(collision)
	for side in [-1.0, 1.0]:
		for i in range(ceili(length / 2.0) + 1):
			var x := minf(length, i * 2.0) - length * 0.5
			var p := Vector3(x, 0, 0).rotated(Vector3.UP, float(record.yaw)) + root.position
			var y := BridgeRules.surface_height(record, p)
			var post := MeshFactory.add_box(root, Vector3(x, y + 0.32, side * (BridgeRules.WIDTH * 0.5 - 0.08)), Vector3(0.15, 1.1, 0.15), Color(0.40, 0.24, 0.12))
			post.material_override = ghost if preview else wood
			if not preview and i % 2 == 0:
				var pile_point := p + Vector3(0, 0, side * 1.5).rotated(Vector3.UP, float(record.yaw))
				var bed := TerrainFactory.visual_height_at(pile_point.x, pile_point.z, "kingdom") - 0.15
				var pile := MeshFactory.add_box(root, Vector3(x, (y + bed) * 0.5 - 0.1, side * 1.5), Vector3(0.23, maxf(0.3, y - bed), 0.23), Color(0.40, 0.24, 0.12))
				pile.material_override = wood
			if i > 0:
				var rail := MeshFactory.add_box(root, Vector3(x - 0.9, y + 0.72, side * (BridgeRules.WIDTH * 0.5 - 0.08)), Vector3(1.9, 0.12, 0.12), Color(0.45, 0.27, 0.14))
				rail.material_override = ghost if preview else wood
	if not preview:
		StaticBatcher.batch_static(root)
	return root
