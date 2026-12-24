extends SceneTree
## Renders the real game and saves screenshots of every screen plus battles
## played by the bot. Needs a display (CI uses xvfb + Mesa):
##   godot --rendering-driver opengl3 --path MobArena --resolution 540x960 \
##     --script res://tests/screenshot_tour.gd -- --out=/tmp/shots
## With --clip=LEVEL,START,SECONDS[,dragon] it records numbered JPEG frames of one battle
## instead; run it with --fixed-fps 30 so the video plays at true speed.

const Bot := preload("res://tests/bot.gd")

var _out := "user://shots"
var _main: Node
var _clip := PackedStringArray()

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		elif a.begins_with("--clip="):
			_clip = a.trim_prefix("--clip=").split(",")
	DirAccess.make_dir_recursive_absolute(_out)
	_tour.call_deferred()

func _tour() -> void:
	var save: Node = root.get_node("SaveSystem")
	save.path = "user://tour_save.json"
	save.erase()
	var profile: Node = root.get_node("Profile")
	profile.load_profile()
	profile.add_coins(1500)
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)
	await _wait(1.0)
	if _clip.size() >= 3:
		await _record(int(_clip[0]), float(_clip[1]), float(_clip[2]), _clip.size() > 3)
		save.erase()
		print("TOUR_DONE")
		quit(0)
		return
	await _shot("menu")
	for screen in ["levels", "base", "armory", "missions", "settings"]:
		_main.goto(screen)
		await _wait(0.5)
		await _shot(screen)
	for spec in [[1, [3.0, 10.0, 30.0]], [4, [12.0]], [7, [12.0]], [10, [12.0]], [13, [12.0]], [16, [14.0]], [22, [12.0]], [28, [10.0]], [5, [8.0]], [8, [6.0, 16.0]], [12, [8.0]], [19, [10.0]], [23, [12.0]], [24, [8.0, 16.0]], [25, [9.0]], [31, [10.0]], [6, [7.0]], [9, [11.0]], [11, [6.0]], [14, [9.0]], [15, [8.0]], [17, [9.0]], [18, [9.0]], [19, [18.0]], [20, [9.0]], [21, [9.0]], [36, [8.0]], [0, [20.0]], [-1, [12.0]]]:
		await _battle(spec[0], spec[1])
	await _dragon_shot(30)
	profile.set_setting("lang", "en")
	_main.goto("menu")
	await _wait(0.8)
	await _shot("menu_en")
	save.erase()
	print("TOUR_DONE")
	quit(0)

## The dragon mid-flight (its charge is granted so the picture is repeatable).
func _dragon_shot(level: int) -> void:
	_main.goto("battle", level)
	await _wait(0.2)
	var battle: Node = _main.get("_battle")
	RenderingServer.render_loop_enabled = false
	while battle.sim.time < 7.0 and battle.sim.result == "":
		_play(battle)
		await process_frame
	battle.sim.ult_charge = battle.sim.ult_cost()
	battle.use_ultimate()
	for i in 45:
		_play(battle)
		await process_frame
	await _shot("dragon")

func _record(level: int, start: float, seconds: float, dragon: bool) -> void:
	_main.goto("battle", level)
	await _wait(0.2)
	var battle: Node = _main.get("_battle")
	RenderingServer.render_loop_enabled = false
	while battle.sim.time < start and battle.sim.result == "":
		_play(battle)
		await process_frame
	for i in int(seconds * 30.0):
		if dragon and i == 30:
			battle.sim.ult_charge = battle.sim.ult_cost()
			battle.use_ultimate()
		_play(battle)
		RenderingServer.render_loop_enabled = i % 2 == 0 # 15 fps video
		await process_frame
		if i % 2 == 0:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("%s/f%04d.jpg" % [_out, i / 2], 0.92)

func _play(battle: Node) -> void:
	if battle.sim.result != "":
		return
	battle.sim.set_cannon_target(Bot.choose_x(battle.sim))
	battle.sim.set_firing(true)
	if battle.sim.champion_ready():
		battle.release_champion()
	if battle.sim.ult_ready():
		battle.use_ultimate()

func _battle(level: int, times: Array) -> void:
	# Software rendering is slow: only draw the frames that become pictures.
	_main.goto("raid" if level < 0 else "battle", level)
	await _wait(0.2)
	var battle: Node = _main.get("_battle")
	var frames := 0
	var t0 := Time.get_ticks_usec()
	for until in times:
		RenderingServer.render_loop_enabled = false
		while battle.sim.time < until and battle.sim.result == "":
			battle.sim.set_cannon_target(Bot.choose_x(battle.sim))
			battle.sim.set_firing(true)
			if battle.sim.champion_ready():
				battle.release_champion()
			if battle.sim.ult_ready():
				battle.use_ultimate()
			await process_frame
			frames += 1
		await _shot("level%02d_t%02d" % [level, int(until)])
	var secs := (Time.get_ticks_usec() - t0) / 1000000.0
	print("PERF level=%d frames=%d avg_fps=%.1f draw_calls=%d objects=%d mem_mb=%.1f soldiers=%d" % [
		level, frames, frames / maxf(0.001, secs),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.OBJECT_COUNT),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		battle.sim.store.logical[0] + battle.sim.store.logical[1]])
	if level == 5:
		_main.call("_pause")
		await _wait(0.4)
		await _shot("pause")
	if level == 1:
		RenderingServer.render_loop_enabled = false
		while battle.sim.result == "" and battle.sim.time < 90.0:
			battle.sim.set_cannon_target(Bot.choose_x(battle.sim))
			battle.sim.set_firing(true)
			await process_frame
		await _wait(2.6)
		await _shot("victory")

func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout

func _shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, name])
	print("SHOT ", name)
