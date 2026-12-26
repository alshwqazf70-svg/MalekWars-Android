extends SceneTree
## Repeatable crowd stress test of the battle simulation (CPU only, no
## rendering). Usage:
##   godot --headless --path MobArena --script res://tests/bench_crowd.gd [-- --sizes=100,500]
## Prints tick time per army size and a hash of the final state, so an
## optimisation can be shown to change speed without changing the fight.

const Sim := preload("res://src/gameplay/battle_sim.gd")
const LevelData := preload("res://src/levels/level_data.gd")
const UT := preload("res://src/units/unit_types.gd")
const CrowdView := preload("res://src/units/crowd_view.gd")

const TICKS := 240

func _initialize() -> void:
	var sizes := [100, 300, 500, 1000, 1500, 2000]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sizes="):
			sizes = Array(a.trim_prefix("--sizes=").split(",")).map(func(s): return int(s))
	print("soldiers | agents | sim avg | sim p99 | crowd avg | frame avg | budget | mem MB | state hash")
	for n in sizes:
		_run(n)
	quit(0)

func _run(n: int) -> void:
	var load_t0 := Time.get_ticks_usec()
	var sim := Sim.new()
	sim.setup({"id": 1, "length": 26.0, "lane": [[0.0, 4.8], [26.0, 4.8]], "player_hp": 100000, "mode": "siege",
		"towers": [{"x": 0.0, "z": 25.0, "hp": 1000000}],
		"gates": [{"x": -2.4, "z": 7.0, "w": 2.0, "effects": [{"type": "add", "value": 1}]},
			{"x": 2.4, "z": 12.0, "w": 2.0, "effects": [{"type": "shield"}]}],
		"obstacles": [{"kind": "wall", "x": 0.0, "z": 9.0, "w": 0.6, "d": 3.0},
			{"kind": "post", "x": 2.0, "z": 16.0, "r": 0.5}]})
	# Two armies, already facing each other, the worst case for targeting.
	for k in n / 2:
		var x := -4.2 + float(k % 24) * 0.36
		sim.store.spawn(UT.id_of("sprite"), x, 2.0 + float(k / 24 % 30) * 0.3)
		sim.store.spawn(UT.id_of("imp"), x, 23.0 - float(k / 24 % 30) * 0.3)
	# The renderer is a no-op headless, so this is the CPU half of a frame:
	# simulation plus writing the instance buffers the GPU would consume.
	var crowd = CrowdView.new()
	crowd.setup(Color(0.3, 0.6, 1.0), false, null)
	var load_ms := (Time.get_ticks_usec() - load_t0) / 1000.0
	var times := PackedFloat32Array()
	var crowd_times := PackedFloat32Array()
	var peak := 0
	for t in TICKS:
		var t0 := Time.get_ticks_usec()
		crowd.update_from(sim.store, 1.0 / 30.0, 0.0)
		crowd_times.append((Time.get_ticks_usec() - t0) / 1000.0)
		var t1 := Time.get_ticks_usec()
		sim.step(1.0 / 30.0)
		times.append((Time.get_ticks_usec() - t1) / 1000.0)
		sim.events.clear()
		peak = maxi(peak, sim.store.alive_agents[0] + sim.store.alive_agents[1])
	crowd.free()
	var total := 0.0
	for v in times:
		total += v
	var crowd_total := 0.0
	for v in crowd_times:
		crowd_total += v
	var frame := (total + crowd_total) / times.size()
	var crowd_avg := crowd_total / crowd_times.size()
	times.sort()
	var avg := total / times.size()
	var state := [sim.store.x, sim.store.z, sim.store.hp, sim.store.flags, sim.store.count, sim.player_hp,
		sim.stats["kills"], sim.stats["losses"]]
	var mem := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	print("%8d | %6d | %6.2f | %6.2f | %9.2f | %9.2f | %6.0f%% | %6.1f | %d" % [n, peak, avg,
		times[int(times.size() * 0.99)], crowd_avg, frame, frame / 33.3 * 100.0, mem, hash(var_to_bytes(state))])
	# The report line the playtest reads: load time, frame percentiles
	# and the fps they imply, at full-quality buffers (LOD still thins
	# the crowd past 260, exactly as on a phone). CI numbers are a
	# regression tripwire, never a claim about real hardware.
	var frames := PackedFloat32Array()
	var worst_frame := 0.0
	for t in times.size():
		var f: float = times[t] + crowd_times[t]
		frames.append(f)
		worst_frame = maxf(worst_frame, f)
	frames.sort()
	print("  setup %.1f ms | frame p95 %.2f ms p99 %.2f ms worst %.2f ms | fps avg %.0f min %.0f | buffers full, LOD on | mem %.1f MB" % [
		load_ms, frames[int(frames.size() * 0.95)], frames[int(frames.size() * 0.99)], worst_frame,
		1000.0 / maxf(0.01, frame), 1000.0 / maxf(0.01, worst_frame), mem])
