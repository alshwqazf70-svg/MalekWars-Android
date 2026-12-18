extends SceneTree

var checks := 0
var failures := 0

func _init() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("ARCHITECTURE_FAILED: " + message)

func _run() -> void:
	var catalog = root.get_node("Catalog")
	for quality in ["low", "med", "high"]:
		MeshFactory.set_quality(quality)
		for id in catalog.buildings:
			var previous := -1
			for level in range(1, 11):
				var model := ModelLibrary.building(str(id), level, quality)
				var pieces := model.find_children("upgrade_architecture_level_*", "MeshInstance3D", true, false)
				var defense := model.find_children("upgrade_defensive_merlon_*", "MeshInstance3D", true, false)
				var count := pieces.size() + defense.size()
				check(count > previous, "%s %s level %d adds structural geometry" % [quality, id, level])
				previous = count
				var bounds := ModelLibrary._mesh_local_bounds((pieces[0] as MeshInstance3D).mesh) if not pieces.is_empty() else AABB(Vector3.ZERO, Vector3.ONE)
				check(bounds.size.is_finite() and bounds.size.length() > 0.0, "finite architecture bounds")
				model.free()
	print("ARCHITECTURE_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("ARCHITECTURE_PASSED")
	quit(0 if failures == 0 else 1)
