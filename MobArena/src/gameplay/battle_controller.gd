extends Node3D
## Glue between the node-free BattleSim and everything the player sees, hears
## and touches. The sim steps at the fixed physics rate; rendering interpolates.

signal announce(text: String, color: Color)
signal finished(result: String, stars: int, stats: Dictionary, bonus_score: int)

const BattleSim := preload("res://src/gameplay/battle_sim.gd")
const SimFactory := preload("res://src/gameplay/sim_factory.gd")
const LadderView := preload("res://src/levels/ladder_view.gd")
const LevelView := preload("res://src/levels/level_view.gd")
const CrowdView := preload("res://src/units/crowd_view.gd")
const CannonView := preload("res://src/units/cannon_view.gd")
const Fx := preload("res://src/effects/fx.gd")
const MagicFx := preload("res://src/effects/magic_fx.gd")
const Dragon := preload("res://src/effects/dragon.gd")
const UIKit := preload("res://src/ui/ui_kit.gd")
const LevelData := preload("res://src/levels/level_data.gd")
const UT := preload("res://src/units/unit_types.gd")

const CAM_PITCH := deg_to_rad(53.0)
const END_DELAY := 1.8

var sim = BattleSim.new()
var _ladder: Node3D
var level: Dictionary
var paused := false
var boss_max_hp := 1.0

var _view: Node3D
var _crowd: Node3D
var _cannon: Node3D
var _fx: Node3D
var _magic: Node3D
var _dragon: Node3D
var _aura_t := 0.0
var _show_t := 0.0
var _shots := 0
var _fire_t := 0.0
var _foe: Node3D # the dragon boss
var _combo := 0
var _warned := false
var _combo_t := 0.0
var _dmg := {}
var _dmg_t := 0.0
var _showcase := false
var _showcase_t := 0.0
var _camera: Camera3D
var _cam_base: Transform3D
var _shake := 0.0
var _end_timer := -1.0
var _reported := false
var _boss_named := false
var _drag_id := -1
var _drag_start := 0.0
var _cannon_start := 0.0
var _units_per_px := 0.02
var _gate_gain := {}
var _gate_next := {}

func setup(level_data: Dictionary) -> void:
	level = level_data
	sim = SimFactory.make(level)
	sim.setup(level, Profile.loadout())
	var quality: int = Profile.setting("quality")
	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_4X if quality > 0 else Viewport.MSAA_DISABLED
	vp.scaling_3d_scale = 1.0 if quality > 0 else 0.75
	_view = LevelView.new()
	_view.gate_words = Loc.gate_words()
	add_child(_view)
	_view.build(level, sim, UIKit.font(), quality > 0)
	if level.get("mode", "") == "ladder":
		_ladder = LadderView.new()
		add_child(_ladder)
		_ladder.build(sim, UIKit.font())
	_crowd = CrowdView.new()
	add_child(_crowd)
	# Troop form: the player's tier follows the troop upgrades, the enemy's the
	# depth of the campaign, so the army visibly grows up as the game goes on.
	var tier: int = clampi(Profile.upgrade_level("mob_power") / 5, 0, 2)
	var stage := int(level.get("id", 1))
	var foe_tier: int = 0 if stage < 15 else (1 if stage < 35 else 2)
	_crowd.setup(Profile.skin_color(), quality > 0, UIKit.font(), tier, foe_tier)
	_crowd.set_livery(Profile.livery_colors())
	# The culling box comes from the stage itself: the open battlefields are
	# wider than any fixed box, and a culled MultiMesh takes the army with it.
	_crowd.set_bounds(sim.length, LevelData.max_half_width(sim.lane))
	if _ladder:
		_crowd.giant_slot = sim.boss_slot
		_crowd.set_giant_color(LadderView.BOSSES.get(sim.boss_name, LadderView.BOSSES["colossus"]))
	elif level.get("mode", "siege") != "bonus":
		_crowd.set_reserve(LevelData.max_half_width(sim.lane), sim.towers, sim.length + 14.0)
		_crowd.boss_slot = sim.boss_index
	_cannon = CannonView.new()
	add_child(_cannon)
	_cannon.setup(str(sim.loadout["cannon"]), Profile.skin_color())
	_cannon.position.z = -sim.CANNON_Z + 0.55
	# The ladder siege leaves room around the barrel for the squad. The cannon is
	# the one thing the player always sees, so it is now about a fifth bigger.
	_cannon.scale = Vector3.ONE * (1.28 if _ladder else 1.9)
	_fx = Fx.new()
	add_child(_fx)
	_fx.setup(UIKit.font(), quality)
	_magic = MagicFx.new()
	add_child(_magic)
	_magic.set_ambient(_view.ambient(), sim.length)
	_dragon = Dragon.new()
	_dragon.visible = false
	_dragon.scale = Vector3.ONE * 0.62
	add_child(_dragon)
	if sim.boss_index >= 0 and sim.boss_kind == "dragon":
		_foe = Dragon.new(true)
		_foe.scale = Vector3.ONE * 2.5
		_foe.rotation.y = PI
		add_child(_foe)
		_crowd.hidden_slot = sim.boss_index
	_camera = Camera3D.new()
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.far = 120.0
	add_child(_camera)
	_camera.current = true
	_fit_camera()
	get_viewport().size_changed.connect(_fit_camera)
	if sim.boss_index >= 0:
		boss_max_hp = sim.store.hp[sim.boss_index]
		Audio.play("boss")
	_crowd.update_from(sim.store, 1.0, 0.0)

## Place the camera so the cannon sits near the bottom of the screen and the
## far end of the lane stays below the HUD, on any aspect ratio.
func _fit_camera() -> void:
	var size := get_viewport().get_visible_rect().size
	# Frame from the cannon to the keep behind its defence line, so the
	# castle reads as the far goal of the lane on every screen shape.
	var far_extra := 1.5 + (LadderView.CASTLE_PUSH if str(sim.level.get("mode", "")) == "ladder" else LevelView.castle_push(int(sim.level.get("id", 1))))
	var fit := camera_fit(LevelData.max_half_width(sim.lane) + 1.45, sim.length + far_extra,
		size.y / maxf(1.0, size.x))
	_camera.fov = fit["fov"]
	_cam_base = fit["transform"]
	_camera.transform = _cam_base
	_units_per_px = 2.0 * float(fit["depth"]) * tan(deg_to_rad(_camera.fov) * 0.5) / size.x

## Frames the lane from the cannon to the enemy keep on any phone shape.
static func camera_fit(half_width: float, far_z: float, aspect: float) -> Dictionary:
	const FOV := 30.0
	var near_z := -0.5
	var tan_h := tan(deg_to_rad(FOV) * 0.5)
	var tan_v := tan_h * aspect
	var ta := tan(CAM_PITCH - atan(-0.58 * tan_v))
	var tb := maxf(tan(CAM_PITCH - atan(0.6 * tan_v)), 0.12)
	var cz := (ta * near_z + 1.5 - tb * far_z) / (tb - ta)
	var cy := ta * (cz + near_z)
	var depth := Vector2(cz + near_z, cy).length() * cos(atan(0.58 * tan_v))
	var pos := Vector3(0, cy, cz)
	# Too narrow for the lane: pull straight back (never widen the lens, that
	# drops the camera onto the cannon) and keep the cannon low on the screen.
	var extra := maxf(0.0, half_width / tan_h - depth)
	pos += Vector3(0, sin(CAM_PITCH), cos(CAM_PITCH)) * extra
	pos += Vector3(0, cos(CAM_PITCH), -sin(CAM_PITCH)) * (0.58 * tan_v * extra)
	return {"fov": FOV, "depth": depth + extra,
		"transform": Transform3D(Basis(Vector3.RIGHT, -CAM_PITCH), pos)}

func _unhandled_input(event: InputEvent) -> void:
	if paused or sim.result != "":
		return
	if event is InputEventScreenTouch:
		if event.pressed and _drag_id < 0:
			_drag_id = event.index
			_drag_start = event.position.x
			_cannon_start = sim.cannon_target_x
			sim.set_firing(true)
		elif not event.pressed and event.index == _drag_id:
			release()
	elif event is InputEventScreenDrag and event.index == _drag_id:
		var hw := LevelData.half_width(sim.lane, sim.CANNON_Z) - 0.6
		var wanted: float = _cannon_start + (event.position.x - _drag_start) * _units_per_px * 1.25
		# Re-anchor at the edges so reversing direction responds immediately.
		if absf(wanted) > hw:
			_drag_start = event.position.x
			_cannon_start = clampf(wanted, -hw, hw)
		sim.set_cannon_target(wanted)

## Main-menu backdrop: the dragon patrols the battlefield.
func showcase() -> void:
	_showcase = true
	_dragon.visible = true
	_patrol(0.0)

func _patrol(delta: float) -> void:
	_showcase_t += delta
	var a := _showcase_t * 0.55
	var centre := Vector3(0, 2.6, -sim.length * 0.6)
	_dragon.position = centre + Vector3(sin(a) * 3.6, sin(a * 2.0) * 0.5, cos(a) * 2.6)
	# Face the flight direction.
	_dragon.rotation = Vector3(0, atan2(-cos(a) * 3.6, sin(a) * 2.6), -0.25)

func release() -> void:
	_drag_id = -1
	sim.set_firing(false)

func set_paused(v: bool) -> void:
	paused = v
	release()
	var mode := Node.PROCESS_MODE_DISABLED if v else Node.PROCESS_MODE_INHERIT
	_fx.process_mode = mode
	_magic.process_mode = mode
	_dragon.process_mode = mode
	if _foe:
		_foe.process_mode = mode

func release_champion() -> void:
	if not paused and sim.release_champion():
		Platform.vibrate(30)

func use_ultimate() -> void:
	if not paused and sim.use_ultimate():
		Platform.vibrate(50)

func _physics_process(delta: float) -> void:
	if paused:
		return
	if sim.result == "":
		sim.step(delta)
		_handle_events()

## Anti-aliasing steps down on its own if the phone cannot hold the frame:
## 4x -> 2x -> off, and 3D scaling drops once at the last step. It never steps
## back up inside a battle, so the picture cannot flicker.
var _frame_sum := 0.0
var _frame_n := 0
var _msaa_step := 0
var _auto_quality := true

func _watch_frame_rate(delta: float) -> void:
	if not _auto_quality or sim == null or sim.result != "":
		return
	_frame_sum += delta
	_frame_n += 1
	if _frame_sum < 2.5:
		return
	var avg := _frame_sum / float(_frame_n)
	_frame_sum = 0.0
	_frame_n = 0
	if avg < 0.030 or _msaa_step >= 2:
		return
	_msaa_step += 1
	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_2X if _msaa_step == 1 else Viewport.MSAA_DISABLED
	if _msaa_step == 2:
		vp.scaling_3d_scale = minf(vp.scaling_3d_scale, 0.85)
	print("SURGE_AA_STEP: ", _msaa_step, " avg_ms=", snappedf(avg * 1000.0, 0.1))

func _process(delta: float) -> void:
	if paused:
		return
	_watch_frame_rate(delta)
	var alpha := Engine.get_physics_interpolation_fraction() if sim.result == "" else 1.0
	_crowd.update_from(sim.store, alpha, delta)
	var keep_hp := 0.0
	var keep_max := 0.0
	for t in sim.towers:
		keep_hp += maxf(0.0, t["hp"])
		keep_max += t["max_hp"]
	_crowd.set_reserve_strength(keep_hp / maxf(1.0, keep_max))
	# The keep is down: the surviving army raises its weapons.
	if sim.result == "win" and not _crowd._victory:
		_crowd.set_victory(true)
	_view.sync(sim, delta)
	_cannon.update(sim.cannon_x, delta)
	if _ladder:
		_ladder.sync(sim, delta)
	if _showcase:
		_patrol(delta)
	else:
		_fly_dragon(delta)
	_auras(delta)
	_feel(delta)
	if _end_timer > 0.0 and sim.result == "win":
		_celebrate(delta)
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 2.2)
		_camera.transform = _cam_base.translated(Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * 0.3)
	if _end_timer > 0.0:
		_end_timer -= delta
		if _end_timer <= 0.0 and not _reported:
			_reported = true
			finished.emit(sim.result, sim.stars(), sim.stats.duplicate(), sim.bonus_score)

## The dragon sweeps in from behind the cannon; its fire lands on the same
## depth the simulation is burning.
func _fly_dragon(delta: float) -> void:
	if sim.dragon_t < 0.0:
		if _dragon.visible:
			# Climb away and vanish.
			_dragon.position += Vector3(0, 9.0, -9.0) * delta
			_dragon.visible = _dragon.position.y < 12.0
		return
	_dragon.visible = true
	var front: float = sim.dragon_front()
	_dragon.position = Vector3(sin(sim.dragon_t * 2.3) * 1.3, 3.6 + sin(sim.dragon_t * 3.0) * 0.25, -front + 3.6)
	var mouth: Vector3 = _dragon.mouth()
	var aim := Vector3(_dragon.position.x, 0.2, -front)
	var reach := 0.34
	# Emission is per second so the fire looks the same at any frame rate.
	_fire_t += delta * (260.0 if Profile.setting("quality") > 0 else 120.0)
	while _fire_t >= 1.0:
		_fire_t -= 1.0
		var hot: Color = [Color(1.0, 0.85, 0.3), Color(1.0, 0.5, 0.08), Color(0.95, 0.18, 0.05)][randi() % 3]
		if randf() < 0.55:
			var spread := Vector3(randf_range(-2.4, 2.4), 0, randf_range(-0.9, 0.9))
			_magic.flame(mouth, (aim + spread - mouth) / reach, hot, 0.8, reach)
		else:
			var at := Vector3(randf_range(-4.0, 4.0), 0.15, -front + randf_range(-0.3, 1.4))
			_magic.flame(at, Vector3(0, randf_range(1.2, 3.2), 0), hot, 1.0, 0.75, -0.35)
	if randf() < delta * 18.0:
		_magic.smoke(Vector3(randf_range(-3.0, 3.0), 0.3, -front + 2.0), 1, 1.0)
	_shake_by(0.12)

## Golden light under friendly champions so they stand out in the crowd.
func _auras(delta: float) -> void:
	_aura_t += delta
	if _aura_t < 0.07:
		return
	_aura_t = 0.0
	var range_blue: Vector2i = sim.store.team_range(0)
	for i in range(range_blue.x, range_blue.y):
		if (sim.store.flags[i] & 1) and UT.is_champion(sim.store.type[i]):
			var at := Vector3(sim.store.x[i], 0.15, -sim.store.z[i])
			_magic.flame(at + Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.4, 0.4)),
				Vector3(0, 2.2, 0), Color(1.0, 0.78, 0.2), 0.34, 0.6, -0.5)

## Running commentary of the fight: damage numbers, kill streaks, boss auras.
func _feel(delta: float) -> void:
	_dmg_t -= delta
	if _dmg_t <= 0.0:
		_dmg_t = 0.45
		for k in _dmg:
			var t: Dictionary = sim.towers[k]
			_fx.floating(Vector3(t["x"] + randf_range(-0.8, 0.8), 2.6, -t["z"] + 1.0), "-%d" % int(_dmg[k]), Color(1.0, 0.85, 0.25))
		_dmg.clear()
	_combo_t -= delta
	if _combo_t <= 0.0 and _combo > 0:
		if _combo >= 25:
			var key := "combo_3" if _combo >= 90 else ("combo_2" if _combo >= 50 else "combo_1")
			announce.emit(Loc.tf(key, _combo), Color(1.0, 0.8, 0.15))
			_shake_by(0.3)
			Platform.vibrate(40)
		_combo = 0
	if sim.boss_index < 0 or not sim.boss_alive():
		if _foe and _foe.visible:
			_foe.visible = false
		return
	var i: int = sim.boss_index
	var at := Vector3(sim.store.x[i], 0.2, -sim.store.z[i])
	if _foe:
		_foe.position = at + Vector3(sin(sim.time * 1.4) * 0.3, 2.6 + sin(sim.time * 3.0) * 0.25, 0)
	var glow := Color(1.0, 0.2, 0.05) if sim.boss_enraged else (Color(0.65, 0.25, 1.0) if sim.boss_kind == "necro" else Color(1.0, 0.5, 0.1))
	if randf() < delta * (40.0 if sim.boss_enraged else 18.0):
		_magic.flame(at + Vector3(randf_range(-1.2, 1.2), 0, randf_range(-0.8, 0.8)), Vector3(0, 2.6, 0), glow, 0.6, 0.8, -0.4)

func _slow_motion(seconds: float) -> void:
	Engine.time_scale = 0.3
	await get_tree().create_timer(seconds, true, false, true).timeout
	Engine.time_scale = 1.0

func _exit_tree() -> void:
	Engine.time_scale = 1.0

## The shell telegraph: a ring that closes on the mark, a rune floor that
## brightens, tick pulses that count the last second, and a light column. The
## timing is the simulation's warning time; only the picture changed.
func _shell_fx(x: float, warning: float) -> void:
	var spot := Vector3(x, 0.09, -1.0)
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(1.0, 0.22, 0.08, 0.9)
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.86
	ring_mesh.outer_radius = 1.0
	ring_mesh.rings = 40
	ring_mesh.ring_segments = 6
	# The closing ring: it starts wide and lands exactly on the blast radius, so
	# the player can read where the shell will fall before it falls.
	var closer := MeshInstance3D.new()
	closer.mesh = ring_mesh
	closer.material_override = ring_mat
	closer.position = spot
	closer.scale = Vector3(BattleSim.SHELL_RADIUS * 2.2, 0.5, BattleSim.SHELL_RADIUS * 2.2)
	add_child(closer)
	# The steady ring: the true radius, pulsing while the shell is in the air.
	var edge := MeshInstance3D.new()
	edge.mesh = ring_mesh
	edge.material_override = ring_mat.duplicate()
	edge.position = spot
	edge.scale = Vector3(BattleSim.SHELL_RADIUS * 1.02, 0.4, BattleSim.SHELL_RADIUS * 1.02)
	add_child(edge)
	# A faint rune floor between the two rings.
	var floor_mat := StandardMaterial3D.new()
	floor_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	floor_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	floor_mat.albedo_color = Color(1.0, 0.16, 0.05, 0.18)
	var disc := CylinderMesh.new()
	disc.top_radius = BattleSim.SHELL_RADIUS
	disc.bottom_radius = BattleSim.SHELL_RADIUS
	disc.height = 0.01
	var floor_pad := MeshInstance3D.new()
	floor_pad.mesh = disc
	floor_pad.material_override = floor_mat
	floor_pad.position = spot
	add_child(floor_pad)
	# The light column and the falling ball.
	_magic.pillar(spot + Vector3(0, 0.05, 0), Color(1.0, 0.18, 0.06))
	var ball_mat := StandardMaterial3D.new()
	ball_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ball_mat.albedo_color = Color(1.0, 0.55, 0.1)
	var sphere := SphereMesh.new()
	sphere.radius = 0.4
	sphere.height = 0.8
	var ball := MeshInstance3D.new()
	ball.mesh = sphere
	ball.material_override = ball_mat
	ball.position = Vector3(x * 0.3, 10.0, -12.0)
	add_child(ball)
	var from := ball.position
	var to := Vector3(x, 0.3, -1.0)
	# Three pulses spread over the final second, so the last moments count down.
	for i in 3:
		var pulse: float = warning * (0.55 + 0.15 * float(i))
		var range_px: float = 1.0 + float(i) * 0.7
		var tick := create_tween()
		tick.tween_interval(pulse)
		tick.tween_callback(func() -> void: _fx.ring(spot, range_px, Color(1.0, 0.45, 0.15)))
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(closer, "scale", Vector3(BattleSim.SHELL_RADIUS, 0.5, BattleSim.SHELL_RADIUS), warning)
	tw.tween_property(floor_mat, "albedo_color", Color(1.0, 0.3, 0.06, 0.55), warning)
	tw.tween_property(edge, "scale", Vector3(BattleSim.SHELL_RADIUS * 1.14, 0.4, BattleSim.SHELL_RADIUS * 1.14), warning * 0.5)
	tw.tween_method(func(k: float) -> void:
		ball.position = from.lerp(to, k) + Vector3(0, sin(k * PI) * 3.0, 0)
		_magic.flame(ball.position, Vector3(0, 0.6, 0), Color(1.0, 0.35, 0.05), 0.7, 0.35, -0.4)
	, 0.0, 1.0, warning)
	tw.set_parallel(false)
	tw.tween_callback(closer.queue_free)
	tw.tween_callback(edge.queue_free)
	tw.tween_callback(floor_pad.queue_free)
	tw.tween_callback(ball.queue_free)
	Audio.play("boss", 2.0)

func _special(e: Array) -> void:
	var at := Vector3(e[2], 0.15, -e[3])
	match e[1]:
		"slam":
			_fx.ring(at, 3.0, Color(1.0, 0.85, 0.3))
			_fx.burst(at, Color(0.8, 0.65, 0.45), 26, 5.0, 1.6)
			_magic.spark(at, Color(1.0, 0.75, 0.2), 45, 7.0, 0.45, 0.7)
			_magic.smoke(at, 8, 1.1, Color(0.6, 0.5, 0.4, 0.5))
			_shake_by(0.5)
			Audio.play("tower_hit", 0.55)
		"laser":
			for k in 44:
				_magic.flame(at + Vector3(0, 1.1, -k * 0.23), Vector3(0, 0.3, -4.0), Color(0.25, 0.95, 1.0), 0.75, 0.35, -0.6)
			_magic.spark(at + Vector3(0, 0.3, -9.0), Color(0.5, 1.0, 1.0), 24, 6.0, 0.35, 0.5)
			_shake_by(0.3)
			Audio.play("ult", 1.7)
		"rain":
			for k in 30:
				var from := at + Vector3(randf_range(-2.0, 2.0), randf_range(5.0, 8.0), randf_range(-2.0, 2.0))
				_magic.flame(from, Vector3(0, -17.0, 0), Color(1.0, 0.9, 0.35), 0.45, 0.45, -0.5)
			_fx.ring(at, 2.4, Color(1.0, 0.9, 0.35))
			Audio.play("tower_hit", 1.4)
		"inferno":
			for k in 40:
				_magic.flame(at + Vector3(randf_range(-2.4, 2.4), 0, randf_range(-2.4, 2.4)), Vector3(0, randf_range(2.0, 4.5), 0),
					Color(0.85, 0.3, 1.0) if k % 2 else Color(1.0, 0.4, 0.7), 0.9, 0.7, -0.4)
			_fx.ring(at, 2.8, Color(0.85, 0.35, 1.0))
			_shake_by(0.35)
			Audio.play("ult", 1.3)

func _celebrate(delta: float) -> void:
	_show_t -= delta
	if _show_t > 0.0:
		return
	_show_t = 0.16
	var colors := [Color(1.0, 0.8, 0.2), Color(0.25, 0.7, 1.0), Color(1.0, 0.3, 0.6), Color(0.4, 1.0, 0.45)]
	_magic.firework(Vector3(randf_range(-4.5, 4.5), randf_range(2.5, 6.0), -randf_range(sim.length * 0.35, sim.length)),
		colors[randi() % colors.size()])

func _shake_by(v: float) -> void:
	_shake = maxf(_shake, v)

func _handle_events() -> void:
	for e in sim.events:
		match e[0]:
			"fire":
				_cannon.fired()
				_shots += 1
				_shake_by(0.035)
				if _shots % 3 == 0:
					_magic.spark(Vector3(sim.cannon_x, 0.9, -sim.CANNON_Z - 1.1), Color(1.0, 0.75, 0.25), 3, 2.5, 0.22, 0.25)
				Audio.play("fire", randf_range(0.92, 1.08))
			"champion":
				Audio.play("champion")
				_fx.ring(Vector3(e[1], 0.1, -e[2]), 2.0, Color(0.4, 0.85, 1.0))
				_fx.burst(Vector3(e[1], 0.5, -e[2]), Color(0.5, 0.85, 1.0), 18, 4.0, 1.3)
				_magic.pillar(Vector3(e[1], 0.1, -e[2]), Color(0.35, 0.75, 1.0))
				_magic.spark(Vector3(e[1], 0.6, -e[2]), Color(1.0, 0.85, 0.35), 30, 6.0, 0.3, 0.8)
				_shake_by(0.45)
			"ult":
				_on_ult(e)
			"pipe":
				if randf() < 0.12:
					_magic.spark(Vector3(e[3], 0.6, -e[4]), Color(0.35, 1.0, 0.7), 8, 4.0, 0.3, 0.5)
					Audio.play("gate", 1.6)
			"loot":
				announce.emit(Loc.tf("loot_open", int(e[2])), Color(1.0, 0.9, 0.35))
				_magic.pillar(Vector3(sim.cannon_x, 0.1, -sim.CANNON_Z), Color(1.0, 0.9, 0.35))
				Audio.play("coin", 1.3)
			"incoming":
				_shell_fx(float(e[1]), float(e[2]))
				if not _warned:
					_warned = true
					announce.emit(Loc.t("shell_warning"), Color(1.0, 0.35, 0.2))
			"impact":
				var at := Vector3(e[1], 0.15, -1.0)
				_fx.ring(at, 2.0, Color(1.0, 0.45, 0.1))
				_magic.spark(at, Color(1.0, 0.6, 0.15), 34, 7.0, 0.45, 0.7)
				_magic.smoke(at, 6, 1.0, Color(0.25, 0.2, 0.2, 0.6))
				_shake_by(0.8 if e[2] else 0.25)
				Audio.play("tower_hit", 0.6)
				if e[2]:
					Platform.vibrate(120)
			"meteor_warn", "rockfall_warn":
				var at := Vector3(e[1], 0.15, -e[2])
				_fx.ring(at, 2.2 if e[0] == "meteor_warn" else 1.6, Color(1.0, 0.45, 0.1))
				_magic.pillar(at, Color(1.0, 0.5, 0.12))
				announce.emit(Loc.t(str(e[0])), Color(1.0, 0.55, 0.2))
				Audio.play("gate", 0.55)
			"meteor_hit":
				var at := Vector3(e[1], 0.3, -e[2])
				_fx.burst(at, Color(1.0, 0.5, 0.12), 34, 6.0, 1.8)
				_fx.ring(at, 2.4, Color(1.0, 0.5, 0.15))
				_magic.smoke(at, 8, 1.0, Color(0.3, 0.22, 0.2, 0.6))
				_shake_by(0.55)
				Audio.play("tower_hit", 0.6)
			"rockfall_hit":
				var at := Vector3(e[1], 0.3, -e[2])
				_fx.burst(at, Color(0.72, 0.66, 0.6), 30, 5.0, 1.7)
				_fx.ring(at, 1.8, Color(0.8, 0.72, 0.62))
				_magic.smoke(at, 8, 1.1, Color(0.35, 0.3, 0.26, 0.6))
				_shake_by(0.45)
				Audio.play("tower_hit", 0.75)
			"storm":
				announce.emit(Loc.t("storm_now"), Color(0.65, 0.85, 1.0))
				Audio.play("ult", 0.7)
			"rescue":
				var at := Vector3(e[1], 0.6, -e[2])
				_fx.ring(at, 2.0, Color(1.0, 0.5, 0.78))
				_magic.spark(at, Color(1.0, 0.6, 0.85), 26, 5.0, 0.35, 0.7)
				Audio.play("champion", 1.25)
			"crit":
				_fx.burst(Vector3(e[1], 0.7, -e[2]), Color(1.0, 0.85, 0.3), 7, 3.5, 1.1)
			"streak":
				announce.emit(Loc.tf("streak", int(e[1])), Color(1.0, 0.62, 0.2))
				Audio.play("gate", 1.5)
			"second_wind":
				_fx.ring(Vector3(sim.cannon_x, 0.12, -sim.CANNON_Z), 2.4, Color(0.45, 1.0, 0.6))
				announce.emit(Loc.t("second_wind_now"), Color(0.45, 1.0, 0.6))
			"fork":
				var side_col := Color(0.45, 0.9, 0.5) if e[2] == "left" else Color(0.95, 0.5, 0.25)
				_fx.ring(Vector3(e[3], 0.12, -e[4]), 2.2, side_col)
				_fx.burst(Vector3(e[3], 0.6, -e[4]), side_col, 16, 4.0, 1.2)
				announce.emit(Loc.t("fork_took_" + str(e[2])), side_col.lightened(0.25))
				Audio.play("coin" if e[2] == "left" else "gate", 1.2)
			"special":
				_special(e)
			"boss_breath":
				var mouth: Vector3 = _foe.mouth() if _foe else Vector3(e[1], 2.0, -e[2])
				for k in 46:
					var to := Vector3(e[1] + randf_range(-1.7, 1.7), 0.2, -e[2] + randf_range(1.0, 8.0))
					_magic.flame(mouth, (to - mouth) / 0.5, Color(1.0, 0.3 + randf() * 0.4, 0.03), 0.95, 0.5)
				_shake_by(0.5)
				Audio.play("boss", 1.4)
			"boss_aim":
				# The marked spot on the road where the next blow will land.
				var at := Vector3(e[2], 0.12, -sim.CANNON_Z - 0.6)
				_fx.ring(at, 2.4, Color(1.0, 0.25, 0.1))
				_magic.spark(at, Color(1.0, 0.35, 0.1), 16, 3.0, 0.22, 0.5)
				announce.emit(Loc.t("boss_aimed"), Color(1.0, 0.45, 0.3))
			"boss_land":
				var at := Vector3(e[2], 0.12, -sim.CANNON_Z - 0.6)
				_fx.ring(at, 3.0, Color(1.0, 0.4, 0.1))
				_fx.burst(at, Color(0.6, 0.35, 0.2), 26, 5.0, 1.6)
				_magic.smoke(at, 10, 1.1, Color(0.3, 0.22, 0.18, 0.6))
				_shake_by(0.9 if e[3] else 0.3)
				Audio.play("tower_hit", 0.7 if e[3] else 1.2)
				if not e[3]:
					_fx.floating(at + Vector3(0, 1.4, 0), Loc.t("dodged"), Color(0.55, 1.0, 0.7))
			"boss_stomp":
				var at := Vector3(e[1], 0.15, -e[2])
				_fx.ring(at, 3.6, Color(1.0, 0.3, 0.2))
				_fx.burst(at, Color(0.55, 0.4, 0.35), 30, 5.0, 1.8)
				_magic.smoke(at, 12, 1.3, Color(0.4, 0.3, 0.28, 0.55))
				_shake_by(0.7)
				Audio.play("tower_down", 1.4)
			"boss_frost":
				var at := Vector3(e[1], 0.4, -e[2])
				_fx.ring(at, 2.0, Color(0.55, 0.9, 1.0))
				_magic.spark(at, Color(0.65, 0.95, 1.0), 30, 4.0, 0.4, 0.8)
				_fx.floating(at + Vector3(0, 1.8, 0), Loc.t("frozen"), Color(0.65, 0.95, 1.0))
				Audio.play("gate", 0.5)
			"boss_guard":
				var at := Vector3(e[1], 0.5, -e[2])
				_fx.ring(at, 2.6, Color(0.95, 0.75, 0.35))
				_magic.smoke(at, 8, 1.0, Color(0.55, 0.45, 0.3, 0.55))
				_shake_by(0.3)
				Audio.play("tower_hit", 0.9)
			"boss_dash":
				var at := Vector3(e[1], 0.4, -e[2])
				_fx.burst(at, Color(1.0, 0.35, 0.2), 22, 4.5, 1.4)
				_fx.ring(at, 2.2, Color(1.0, 0.4, 0.2))
				_shake_by(0.45)
				Audio.play("boss", 1.6)
			"boss_raise":
				_magic.pillar(Vector3(e[1], 0.1, -e[2]), Color(0.6, 0.2, 1.0))
				_magic.spark(Vector3(e[1], 1.0, -e[2]), Color(0.45, 1.0, 0.5), 40, 6.0, 0.4, 0.9, 1.0)
				Audio.play("boss", 0.8)
			"enrage":
				announce.emit(Loc.t("enrage"), Color(1.0, 0.2, 0.1))
				_magic.pillar(Vector3(e[1], 0.1, -e[2]), Color(1.0, 0.15, 0.05))
				_shake_by(0.8)
				Audio.play("boss", 1.2)
			"clash":
				_ladder.clash(e[1], e[2])
				if randf() < 0.35:
					_fx.burst(Vector3(e[1], 0.4, -e[2]), Color(0.95, 0.28, 0.22), 4, 3.0, 1.0)
					Audio.play("pop", randf_range(0.85, 1.2))
			"tile":
				var gold: bool = e[1] > 0.0
				var at := Vector3(e[1] + randf_range(-0.4, 0.4), 1.2, -sim.CANNON_Z)
				_fx.floating(at, "+%d" % e[2], Color(1.0, 0.82, 0.15) if gold else Color(0.6, 0.95, 1.0))
				_magic.spark(Vector3(e[1], 0.5, -sim.CANNON_Z), Color(1.0, 0.8, 0.2), 8 if gold else 4, 3.5, 0.22, 0.5, 2.0)
				Audio.play("coin" if gold else "gate", randf_range(1.0, 1.25))
				if LadderView.CARDS.has(e[3]):
					var card: Color = LadderView.CARDS[e[3]][1]
					announce.emit(Loc.t("tile_" + str(e[3])), card.lightened(0.35))
					_magic.spark(Vector3(e[1], 0.6, -sim.CANNON_Z), card.lightened(0.2), 22, 5.0, 0.3, 0.6)
					_fx.ring(Vector3(sim.cannon_x, 0.1, -sim.CANNON_Z), 2.0, card.lightened(0.2))
			"boss_warn":
				if not _boss_named and not _ladder:
					_boss_named = true
					announce.emit(Loc.t("bossname_" + sim.boss_kind), Color(1.0, 0.4, 0.25))
				# Telegraph: a ring closes on the tyrant before its blow lands.
				var x: float = 0.0 if _ladder else float(e[3])
				var at := Vector3(x, 0.15, -float(e[2]))
				if not _ladder and e[1] in ["drake", "frost"]:
					# Mark the whole strip that is about to burn.
					for k in range(1, 4):
						_fx.ring(at + Vector3(0, 0, k * 2.6), 1.8, Color(1.0, 0.4, 0.05))
				_fx.ring(at, 3.4, Color(1.0, 0.1, 0.05))
				_magic.pillar(at, Color(1.0, 0.12, 0.05))
				announce.emit(Loc.t("warn_" + str(e[1])), Color(1.0, 0.5, 0.35))
			"boss_phase":
				announce.emit(Loc.t("boss_phase") % int(e[1]), Color(1.0, 0.45, 0.2))
				_magic.pillar(Vector3(e[2], 0.1, -float(e[3])), Color(1.0, 0.3, 0.05))
				_shake = maxf(_shake, 0.45)
				Audio.play("boss", 1.3)
			"boss_exposed":
				# The open moment after a blow: shoot now.
				var open_at := Vector3(e[1], 1.3, -float(e[2]))
				_fx.ring(open_at, 1.6, Color(1.0, 0.9, 0.2))
				_fx.floating(open_at + Vector3(0, 1.6, 0), Loc.t("weak_point"), Color(1.0, 0.92, 0.3))
			"ambush":
				announce.emit(Loc.t("warn_ambush"), Color(1.0, 0.55, 0.25))
				_fx.ring(Vector3(e[1] + LevelData.center(sim.lane, e[2]), 0.15, -float(e[2])), 2.2, Color(1.0, 0.2, 0.05))
			"barricade_down":
				announce.emit(Loc.t("barricade_down"), Color(0.6, 1.0, 0.6))
				_magic.pillar(Vector3(e[1], 0.1, -float(e[2])), Color(1.0, 0.75, 0.3))
				_shake = maxf(_shake, 0.35)
			"shield_down":
				announce.emit(Loc.t("shield_down"), Color(0.5, 0.95, 1.0))
				_fx.ring(Vector3(e[1], 0.15, -float(e[2])), 3.5, Color(0.4, 0.9, 1.0))
			"elite":
				announce.emit(Loc.t("elite_" + str(e[1])), Color(1.0, 0.45, 0.3))
				_magic.pillar(Vector3(0, 0.1, -e[2]), Color(1.0, 0.2, 0.1))
				Audio.play("boss", 1.5)
			"elite_down":
				var at := Vector3(e[1], 0.5, -e[2])
				_fx.ring(at, 1.8, Color(1.0, 0.85, 0.3))
				_magic.spark(at, Color(1.0, 0.7, 0.2), 30, 6.0, 0.35, 0.7)
				_shake_by(0.3)
				Audio.play("tower_hit", 1.3)
			"freeze":
				announce.emit(Loc.t("frozen"), Color(0.6, 0.92, 1.0))
				var at := Vector3(e[1], 0.3, -sim.CANNON_Z)
				_magic.spark(at, Color(0.7, 0.95, 1.0), 45, 4.0, 0.35, 1.1, 1.0)
				_fx.ring(at, 2.2, Color(0.6, 0.9, 1.0))
				Audio.play("gate", 0.5)
			"block_hit":
				_ladder.hit_block(e[1], e[2])
			"block_down":
				_ladder.drop_block(e[1])
				var p := Vector3(e[2], 0.6, -e[3])
				_fx.burst(p, Color(1.0, 0.75, 0.2), 40, 6.0, 1.7)
				_fx.ring(p, 2.4, Color(1.0, 0.85, 0.3))
				_magic.smoke(p, 10, 1.1)
				_shake_by(0.6)
				Audio.play("tower_down", 1.2)
				if e[1] >= 1:
					announce.emit(Loc.t("jackpot"), Color(1.0, 0.8, 0.15))
					_magic.pillar(p, Color(1.0, 0.75, 0.15))
				Platform.vibrate(80)
			"gate":
				_on_gate(e[1], e[2], e[3], e[4])
			"shot":
				_fx.tracer(Vector3(e[1], 1.0, -e[2]), Vector3(e[3], 0.35, -e[4]))
			"smash":
				_fx.ring(Vector3(e[1], 0.1, -e[2]), 1.3, Color(1, 1, 1))
				_fx.burst(Vector3(e[1], 0.2, -e[2]), Color(0.9, 0.85, 0.7), 6, 3.0)
				_shake_by(0.18)
				Audio.play("hit")
			"shield_block":
				# The boards ate the blow: a ring tells the player to go round.
				if randf() < 0.35:
					_fx.ring(Vector3(e[1], 0.12, -e[2]), 0.7, Color(0.65, 0.55, 1.0))
			"split":
				_fx.burst(Vector3(e[1], 0.35, -e[2]), Color(0.95, 0.45, 0.6), 16, 3.4, 0.9)
			"die":
				_crowd.pop(e[1], e[2], e[4])
				if e[3] == 1:
					_combo += 1
					_combo_t = 0.5
				var col: Color = Profile.skin_color() if e[3] == 0 else Color(0.95, 0.28, 0.22)
				_fx.burst(Vector3(e[1], 0.35, -e[2]), col, 3, 2.2, 0.8)
				Audio.play("pop", randf_range(0.85, 1.2))
			"boss_down":
				_fx.burst(Vector3(e[1], 1.5, -e[2]), Color(1.0, 0.8, 0.2), 60, 7.0, 2.0)
				_fx.ring(Vector3(e[1], 0.1, -e[2]), 3.5, Color(1.0, 0.85, 0.3))
				_shake_by(1.0)
				Audio.play("tower_down", 0.8)
				_slow_motion(0.6)
				for k in 4:
					_magic.firework(Vector3(e[1] + randf_range(-2, 2), 2.0 + k, -e[2]), Color(1.0, 0.75, 0.2))
				Platform.vibrate(200)
			"tower_hit":
				_view.shake_tower(e[1])
				# Stone comes off a keep as it takes hits, so damage reads in the
				# air as well as on the health bar.
				if randf() < 0.3:
					var at: Vector3 = _view.tower_pos(e[1]) + Vector3(randf_range(-0.5, 0.5), randf_range(0.6, 1.6), randf_range(-0.3, 0.3))
					_fx.burst(at, Color(0.62, 0.58, 0.54), 7, 2.0, 0.7)
				_dmg[e[1]] = float(_dmg.get(e[1], 0.0)) + float(e[2])
				Audio.play("tower_hit", randf_range(0.9, 1.1))
				var t: Dictionary = sim.towers[e[1]]
				_fx.burst(Vector3(t["x"] + randf_range(-0.7, 0.7), randf_range(0.4, 1.8), -t["z"] + 0.7), Color(0.75, 0.55, 0.45), 2, 2.5)
				if randf() < 0.3:
					_magic.spark(Vector3(t["x"] + randf_range(-0.8, 0.8), randf_range(0.4, 2.2), -t["z"] + 0.9),
						Color(1.0, 0.7, 0.2), 4, 3.0, 0.2, 0.4)
			"tower_down":
				_fx.burst(Vector3(e[2], 1.0, -e[3]), Color(0.55, 0.22, 0.22), 50, 6.0, 2.2)
				_fx.burst(Vector3(e[2], 1.4, -e[3]), Color(1.0, 0.65, 0.2), 30, 5.0, 1.4)
				_fx.ring(Vector3(e[2], 0.1, -e[3]), 3.0, Color(1.0, 0.75, 0.3))
				_shake_by(0.8)
				Audio.play("tower_down")
				_slow_motion(0.35)
				var at := Vector3(e[2], 0.6, -e[3])
				_magic.spark(at, Color(1.0, 0.55, 0.1), 90, 9.0, 0.45, 1.1)
				_magic.smoke(at, 24, 1.5)
				_magic.firework(at + Vector3(0, 3.0, 0), Color(1.0, 0.8, 0.3))
				Platform.vibrate(120)
			"turret_down":
				_fx.burst(Vector3(e[1], 0.9, -e[2]), Color(1.0, 0.35, 0.6), 24, 4.0, 1.4)
				Audio.play("tower_hit", 0.7)
			"base_hit":
				_shake_by(0.25)
				Audio.play("base_hit")
				Platform.vibrate(40)
				_fx.burst(Vector3(randf_range(-2, 2), 0.3, 0.4), Color(1.0, 0.3, 0.25), 6, 3.0)
			"blast":
				var p := Vector3(e[1], 0.3, -e[2])
				_fx.burst(p, Color(1.0, 0.55, 0.1), 20, 5.0, 1.5)
				_magic.spark(p, Color(1.0, 0.5, 0.1), 16, 5.0, 0.4, 0.6)
				_magic.smoke(p, 4, 0.8)
				_fx.ring(p, 1.5, Color(1.0, 0.6, 0.2))
				_shake_by(0.35)
				Audio.play("tower_hit", 0.6)
				Platform.vibrate(40)
			"giant":
				_fx.ring(Vector3(e[1], 0.1, -sim.CANNON_Z), 1.2, Color(1.0, 0.8, 0.2))
				Audio.play("champion", 1.5)
			"summon":
				_fx.ring(Vector3(e[1], 0.1, -e[2]), 1.0, Color(0.4, 1.0, 0.6))
			"charge":
				announce.emit(Loc.t("charge"), Color(1.0, 0.3, 0.22))
				Audio.play("boss")
				_shake = maxf(_shake, 0.35)
			"fever":
				announce.emit(Loc.t("fever"), Color(1.0, 0.65, 0.15))
				Audio.play("champion", 1.3)
				Platform.vibrate(80)
			"crate":
				var p := Vector3(e[2], 0.6, -e[3])
				_fx.burst(p, Color(0.85, 0.6, 0.3), 30, 5.0, 1.5)
				_fx.ring(p, 1.8, Color(1.0, 0.85, 0.3))
				Audio.play("coin")
				var key := "crate_" + str(e[4])
				announce.emit(Loc.tf(key, e[5]) if "%d" in Loc.t(key) else Loc.t(key), Color(1.0, 0.85, 0.3))
			"wave":
				announce.emit(Loc.tf("wave", e[1]), Color(1.0, 0.55, 0.45))
			"boss_in":
				announce.emit(Loc.t("boss_" + sim.boss_name) if _ladder else Loc.t("warn_boss"), Color(1.0, 0.3, 0.3))
				Audio.play("boss")
			"end":
				release()
				_end_timer = END_DELAY
				Audio.play("win" if e[1] == "win" else "lose")
				if e[1] == "lose":
					_shake_by(1.0)
					Platform.vibrate(250)
					for k in 5:
						_fx.burst(Vector3(randf_range(-3, 3), 0.4, 0.5), Color(0.3, 0.6, 1.0), 14, 5.0, 1.8)
	sim.events.clear()

func _on_ult(e: Array) -> void:
	Audio.play("ult")
	var p := Vector3(e[2], 0.2, -e[3])
	match e[1]:
		"dragon":
			_magic.pillar(Vector3(e[2], 0.1, -e[3]), Color(0.7, 0.35, 1.0))
			announce.emit(Loc.t("ult_dragon") + "!", Color(1.0, 0.55, 0.2))
			_shake_by(0.6)
		"meteor":
			for k in 40:
				_magic.flame(p + Vector3(3, 12, 2) * (k / 40.0), Vector3.ZERO, Color(1.0, 0.45, 0.08), 1.1, 0.35 + k * 0.004)
			_magic.spark(p, Color(1.0, 0.55, 0.1), 110, 11.0, 0.55, 1.0)
			_magic.smoke(p, 26, 1.8)
			_fx.tracer(p + Vector3(3, 12, 2), p)
			_fx.burst(p, Color(1.0, 0.5, 0.1), 70, 7.0, 2.0)
			_fx.ring(p, 3.2, Color(1.0, 0.6, 0.2))
			_shake_by(0.9)
		"sandstorm":
			for k in 8:
				_fx.burst(Vector3(randf_range(-4, 4), 0.6, -randf_range(3, sim.length)), Color(0.93, 0.76, 0.45), 14, 4.0, 1.2)
		"legion":
			for side: float in [-1.0, 1.0]:
				var at := Vector3(e[2] + side * 0.9, 0.15, -e[3] - 12.0)
				_magic.pillar(at, Color(1.0, 0.82, 0.3))
				_fx.ring(at, 2.6, Color(1.0, 0.85, 0.35))
				_fx.burst(at, Color(1.0, 0.9, 0.5), 28, 5.0, 1.4)
			announce.emit(Loc.t("ult_legion") + "!", Color(1.0, 0.85, 0.35))
			_shake_by(0.5)
			Audio.play("champion", 1.2)
		"portal":
			_view.add_runtime_gate(sim.gates[e[4]])
			_fx.ring(p, 2.0, Color(0.6, 0.4, 1.0))

## Accumulate gains per gate and show them a few times a second.
func _on_gate(id: int, gain: int, x: float, z: float) -> void:
	_view.pulse_gate(id)
	_gate_gain[id] = int(_gate_gain.get(id, 0)) + gain
	if sim.time >= float(_gate_next.get(id, 0.0)) and _gate_gain[id] != 0:
		var n: int = _gate_gain[id]
		_gate_gain[id] = 0
		_gate_next[id] = sim.time + 0.6 # longer than a number lives: no stacking
		var good := n > 0
		_magic.spark(Vector3(x, 1.0, -z), Color(0.4, 0.85, 1.0) if good else Color(1.0, 0.25, 0.2),
			mini(14, 3 + absi(n) / 2), 3.5, 0.24, 0.55, 2.0)
		# Bigger merges read bigger: a ring at the foot and a larger number.
		if absi(n) >= 8:
			_fx.ring(Vector3(x, 0.14, -z), 1.0 + minf(1.6, absi(n) / 40.0), Color(0.45, 0.9, 1.0) if good else Color(1.0, 0.25, 0.2))
		if absi(n) >= 3:
			_fx.floating(Vector3(x, 2.7, -z), ("+%d" % n) if good else str(n), Color(0.55, 0.95, 1.0) if good else Color(1.0, 0.4, 0.35),
				1.0 + clampf((absi(n) - 8) / 120.0, 0.0, 0.35))
		Audio.play("gate" if good else "gate_bad", randf_range(0.95, 1.1))
