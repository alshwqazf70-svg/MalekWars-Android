extends SceneTree
## Micro-benchmark of the two hot paths that were rewritten for performance:
## the curved-road centre lookup and the area-blast query. Both are measured
## against the exact code they replaced, in the same process, so the numbers are
## comparable even on a machine with no GPU.
##   godot --headless --path MobArena --script res://tests/bench_paths.gd

const LevelData := preload("res://src/levels/level_data.gd")
const SimFactory := preload("res://src/gameplay/sim_factory.gd")
const UT := preload("res://src/units/unit_types.gd")

func _init() -> void:
	var data := LevelData.load_level(20) # a curved stage
	var sim = SimFactory.make(data)
	sim.setup(data)
	var lane: Array = data["lane"]
	print("curved: ", LevelData.is_curved(lane))
	# --- road centre -------------------------------------------------------
	var n := 300000
	var acc := 0.0
	var t0 := Time.get_ticks_usec()
	for i in n:
		acc += LevelData.center(lane, float(i % 4000) * 0.01)
	var naive_us := float(Time.get_ticks_usec() - t0)
	acc = 0.0
	t0 = Time.get_ticks_usec()
	for i in n:
		acc += sim.center_at(float(i % 4000) * 0.01)
	var cached_us := float(Time.get_ticks_usec() - t0)
	print("center: naive %.0f us, cached %.0f us, %.0fx faster" % [naive_us, cached_us, naive_us / maxf(1.0, cached_us)])
	# --- blasts ------------------------------------------------------------
	for i in 900:
		sim.store.spawn(UT.IMP, randf_range(-4.0, 4.0), randf_range(2.0, 30.0), 1)
	sim._build_grids()
	var rng: Vector2i = sim.store.team_range(1)
	var radius := 3.0
	var hits := 0
	t0 = Time.get_ticks_usec()
	for k in 3000:
		var cx := float((k * 7) % 9) - 4.0
		var cz := 4.0 + float((k * 13) % 26)
		var r2 := radius * radius
		for j in range(rng.x, rng.y):
			if sim.store.flags[j] & 1:
				var dx: float = sim.store.x[j] - cx
				var dz: float = sim.store.z[j] - cz
				if dx * dx + dz * dz <= r2:
					hits += 1
	var linear_us := float(Time.get_ticks_usec() - t0)
	var hits2 := 0
	var grid = sim._grid_red
	t0 = Time.get_ticks_usec()
	for k in 3000:
		var cx := float((k * 7) % 9) - 4.0
		var cz := 4.0 + float((k * 13) % 26)
		var r2b := radius * radius
		for r in range(grid.row_of(cz - radius), grid.row_of(cz + radius) + 1):
			var base: int = r * grid.cols
			for c in range(grid.col_of(cx - radius), grid.col_of(cx + radius) + 1):
				var j: int = grid.head[base + c]
				while j >= 0:
					var dx: float = sim.store.x[j] - cx
					var dz: float = sim.store.z[j] - cz
					if dx * dx + dz * dz <= r2b:
						hits2 += 1
					j = grid.next[j]
	var grid_us := float(Time.get_ticks_usec() - t0)
	print("blast: linear %.0f us, grid %.0f us, %.1fx faster (%d vs %d hits)" % [linear_us, grid_us, linear_us / maxf(1.0, grid_us), hits, hits2])
	print("PATHS_DONE")
	quit(0)
