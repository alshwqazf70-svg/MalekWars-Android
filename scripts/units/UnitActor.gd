class_name UnitActor
extends Node3D

const ST_IDLE := "idle"
const ST_MOVE := "move"
const ST_ATTACK := "attack"
const ST_DEAD := "dead"

var def_id: String = ""
var role: String = "infantry"
var team: int = 0
var max_hp: float = 100.0
var squad_size: int = 1
var member_max_hp: float = 100.0
var hp: float = 100.0
var atk: float = 10.0
var defense: float = 5.0
var morale: float = 100.0
var move_speed: float = 3.0
var move_velocity := Vector3.ZERO
var move_acceleration: float = 18.0
var move_braking: float = 24.0
var turn_speed: float = 7.5
var attack_range: float = 1.3
var attack_cd: float = 0.9
var attack_timer: float = 0.0
var state: String = ST_IDLE
var target: UnitActor
var rally: Vector3 = Vector3.ZERO
var formation_slot: Vector3 = Vector3.ZERO
var has_formation_slot: bool = false
var boss_phase: int = 1
var is_hero: bool = false
var is_boss: bool = false
var is_structure: bool = false
var is_climbing: bool = false
var climb_progress: float = 0.0
var climb_lane: float = 0.0
var skill: Dictionary = {}
var skill_cd: float = 0.0
var buff_atk: float = 1.0
var buff_time: float = 0.0
var shield: float = 0.0
var visual_kind: String = "swordsman"
var hp_bar: MeshInstance3D
var bob: float = 0.0
var rng: RandomNumberGenerator
var alive: bool = true
var base_scale := Vector3.ONE
var rig: Node3D
var leg_l: Node3D
var leg_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var weapon: Node3D
var attack_pulse: float = 0.0
var anim: AnimationPlayer
var rider_anim: AnimationPlayer
var battle: Node = null
var _clip_lock := 0.0
var _run_gait := false
# Distance LOD: past ~20 m a squad is a few pixels tall, so a card impostor is
# swapped in and the skinned mesh is hidden. 16/20 m hysteresis keeps a unit
# walking along the boundary from flickering between the two representations.
const LOD_FAR := 20.0
const LOD_NEAR := 16.0
# Procedural limb rigs need less script work once they occupy fewer screen
# pixels. Imported AnimationPlayers keep their native playback; this cadence
# only throttles our per-actor procedural pose updates.
const LOD_ANIM_MID_DISTANCE := 6.0
const LOD_ANIM_FAR_DISTANCE := 14.0
const LOD_ANIM_MID_INTERVAL := 1.0 / 30.0
const LOD_ANIM_FAR_INTERVAL := 1.0 / 20.0
var _lod_impostor: Node3D
var _lod_far := false
var _cam_distance := 999.0
var _anim_lod_timer := 0.0
var _anim_lod_delta := 0.0

# Ground sampling. The height field is cached by TerrainFactory, but a squad of
# sixty still does not need sixty full-precision samples every frame: the ground
# under a soldier changes by millimetres between frames. Each unit therefore
# resamples when it has travelled far enough for the change to matter, with a
# time net for units that stand still on a slope. The height is then eased into
# place as before, so the motion stays continuous instead of stepping.
# Even the nearest troops only need a fresh sample every few centimetres of
# travel; standing still they resample on the timer alone, because the field
# under their boots is not going anywhere.
const GROUND_TRAVEL_NEAR := 0.1
const GROUND_TRAVEL_MID := 0.18
const GROUND_TRAVEL_FAR := 0.75
const GROUND_TIMER_MID := 0.12
const GROUND_TIMER_FAR := 0.32
const GROUND_NEAR_DISTANCE := 6.0
const GROUND_MID_DISTANCE := 14.0
const GROUND_LEAN_TRAVEL := 0.35
var _ground_y := 0.0
var _ground_pitch := 0.0
var _ground_roll := 0.0
var _ground_ready := false
var _ground_timer := 0.0
var _ground_epoch := -1
var _ground_ref := Vector2.ZERO
var _lean_ref := Vector2.ZERO
var _lean_ready := false

signal died(unit: UnitActor)
signal struck(unit: UnitActor, amount: float)
signal unit_flashed(unit: UnitActor)


func _catalog_heroes() -> Dictionary:
	var main_loop := Engine.get_main_loop()
	if main_loop is SceneTree:
		var catalog := (main_loop as SceneTree).root.get_node_or_null("Catalog")
		if catalog != null:
			var heroes = catalog.get("heroes")
			if heroes is Dictionary:
				return heroes
	return {}


func setup(p_id: String, p_team: int, stats: Dictionary, p_rng: RandomNumberGenerator) -> void:
	def_id = p_id
	team = p_team
	rng = p_rng
	role = str(stats.get("role", "infantry"))
	max_hp = float(stats.get("hp", 100))
	member_max_hp = maxf(max_hp, 0.001)
	hp = max_hp
	atk = float(stats.get("atk", 10))
	defense = float(stats.get("def", 5))
	move_speed = float(stats.get("speed", 3))
	attack_range = float(stats.get("range", 1.3))
	visual_kind = str(stats.get("visual", p_id))
	is_hero = bool(stats.get("is_hero", false))
	var heroes := _catalog_heroes()
	if is_hero and not visual_kind.begins_with("hero_") and heroes.has(p_id):
		var hero_data: Dictionary = heroes.get(p_id, {})
		visual_kind = str(hero_data.get("visual", "hero_%s" % p_id))
	is_boss = bool(stats.get("is_boss", false))
	is_structure = false
	skill = stats.get("skill", {})
	attack_cd = float(stats.get("cd", 0.75 if attack_range < 2.0 else 1.05))
	if is_hero:
		attack_cd *= 0.9
	# Veteran marks come from the only level axis the battle stats expose: the
	# hero level (Hero.battle_stats supplies "tier"). Troops pass 0 unless a
	# caller provides an explicit tier, so ordinary soldiers never gain trim.
	var rank := clampi(int(stats.get("tier", 0)), 0, 2)
	var vis := MeshFactory.make_unit(visual_kind, team, is_hero, rank)
	vis.name = "visual"
	add_child(vis)
	if is_hero:
		ModelLibrary.apply_hero_prestige(vis, team)
	rig = vis
	leg_l = vis.find_child("leg_l", true, false)
	leg_r = vis.find_child("leg_r", true, false)
	arm_l = vis.find_child("arm_l", true, false)
	arm_r = vis.find_child("arm_r", true, false)
	weapon = vis.find_child("weapon", true, false)
	anim = ModelLibrary.find_anim(vis)
	var rider_visual := vis.find_child("rider_visual", true, false)
	if rider_visual:
		rider_anim = ModelLibrary.find_anim(rider_visual)
	var skel := ModelLibrary.find_skel(vis)
	if skel and anim == null:
		anim = ModelLibrary.find_anim(skel)
	hp_bar = MeshFactory.make_hp_bar()
	hp_bar.material_override = (hp_bar.material_override as StandardMaterial3D).duplicate()
	# Headroom for the taller P1 proportions: a 1.12-scaled troop tops out near
	# 1.88 m with its crest, a 1.32-scaled royal hero with a back banner reaches
	# ~2.16 m and a mounted rider only ~1.72 m. The bar follows the model
	# instead of sitting inside a crest or floating half a metre above a horse.
	var mounted_kind := visual_kind in ["knight", "rider", "hero_faris"]
	if is_boss:
		hp_bar.position.y = 3.4
	elif is_hero:
		hp_bar.position.y = 1.95 if mounted_kind else 2.42
	else:
		hp_bar.position.y = 2.02
	if is_boss:
		scale = Vector3(1.4, 1.4, 1.4)
	base_scale = scale
	add_child(hp_bar)
	bob = rng.randf() * TAU
	# team ring
	var ring := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.42
	cyl.bottom_radius = 0.42
	cyl.height = 0.04
	ring.mesh = cyl
	ring.position.y = 0.02
	var rc := MeshFactory.PLAYER if team == 0 else MeshFactory.ENEMY
	ring.material_override = MeshFactory.mat(Color(rc.r, rc.g, rc.b, 0.55), 0.0, 0.4)
	add_child(ring)
	if is_hero:
		# Team halo: a second, wider and dimmer ring hugging the ring above, so
		# a hero reads as a leader even in a dense formation. No light nodes.
		var halo := MeshInstance3D.new()
		halo.name = "team_halo"
		var halo_mesh := CylinderMesh.new()
		halo_mesh.top_radius = 0.68
		halo_mesh.bottom_radius = 0.68
		halo_mesh.height = 0.025
		halo.mesh = halo_mesh
		halo.position.y = 0.015
		halo.material_override = MeshFactory.mat(Color(rc.r, rc.g, rc.b, 0.28), 0.0, 0.35)
		add_child(halo)
	add_child(MeshFactory.make_blob_shadow(0.5))


func setup_structure(p_id: String, p_hp: float, building_id: String) -> void:
	def_id = p_id
	role = "structure"
	team = 1
	max_hp = p_hp
	hp = p_hp
	atk = 0.0
	defense = 0.0
	move_speed = 0.0
	attack_range = 0.0
	is_structure = true
	is_hero = false
	is_boss = false
	alive = true
	var model := MeshFactory.make_siege_gate() if building_id == "gate" else MeshFactory.make_building(building_id, 2)
	model.name = "structure_visual"
	add_child(model)
	hp_bar = MeshFactory.make_hp_bar()
	hp_bar.material_override = (hp_bar.material_override as StandardMaterial3D).duplicate()
	hp_bar.position.y = 3.4
	add_child(hp_bar)
	base_scale = scale
	_refresh_bar()


func _process(delta: float) -> void:
	if not alive or is_structure:
		return
	if battle != null and is_instance_valid(battle) and battle.has_method("combat_delta"):
		delta = battle.combat_delta(delta)
		if delta <= 0.0:
			return
	_clip_lock = maxf(0.0, _clip_lock - delta)
	attack_timer = maxf(0.0, attack_timer - delta)
	skill_cd = maxf(0.0, skill_cd - delta)
	attack_pulse = maxf(0.0, attack_pulse - delta * 3.0)
	if buff_time > 0.0:
		buff_time -= delta
		if buff_time <= 0.0:
			buff_atk = 1.0
	var moving := state == ST_MOVE
	# The timer must advance at every LOD tier. Far impostors still need periodic
	# ground correction while standing still; only their hidden rig animation is
	# skipped. Movement, combat and terrain alignment remain active.
	_ground_timer -= delta
	_update_distance_lod()
	_ground_to_terrain(delta)
	if _lod_far:
		# The impostor has no limb rig. Keep combat and ground simulation live,
		# but discard accumulated cosmetic animation time while it is hidden.
		_anim_lod_delta = 0.0
		return
	_anim_lod_delta += delta
	_anim_lod_timer -= delta
	var anim_interval := _animation_update_interval()
	if anim_interval <= 0.0 or _anim_lod_timer <= 0.0:
		var visual_delta := _anim_lod_delta
		_anim_lod_delta = 0.0
		_anim_lod_timer = anim_interval
		var speed_ratio := clampf(move_velocity.length() / maxf(0.1, move_speed), 0.0, 1.0)
		bob += visual_delta * (lerpf(2.2, 9.5, speed_ratio) if moving else 2.2)
		_anim_limbs(moving)


func _update_distance_lod() -> void:
	_cam_distance = _camera_distance()
	# Heroes and bosses stay fully modelled: they are the read the player needs.
	if is_hero or is_boss or rig == null or not is_inside_tree():
		return
	var dist := _cam_distance
	if dist > 999.0:
		return
	if not _lod_far and dist > LOD_FAR:
		if _lod_impostor == null:
			_lod_impostor = MeshFactory.make_unit_impostor(visual_kind, team)
			_lod_impostor.name = "lod_impostor"
			_lod_impostor.visible = false
			add_child(_lod_impostor)
		_lod_far = true
		_lod_impostor.visible = true
		rig.visible = false
	elif _lod_far and dist < LOD_NEAR:
		_lod_far = false
		if _lod_impostor != null:
			_lod_impostor.visible = false
		rig.visible = true
		# Resume with a fresh pose immediately; don't replay time spent as an
		# impostor or wait for the next cadence interval.
		_anim_lod_timer = 0.0
		_anim_lod_delta = 0.0
		_anim_limbs(state == ST_MOVE)


func _animation_update_interval() -> float:
	# Heroes and bosses are always focal points and retain full-rate procedural
	# animation regardless of camera distance.
	if is_hero or is_boss:
		return 0.0
	if _cam_distance > LOD_ANIM_FAR_DISTANCE:
		return LOD_ANIM_FAR_INTERVAL
	if _cam_distance > LOD_ANIM_MID_DISTANCE:
		return LOD_ANIM_MID_INTERVAL
	return 0.0


func _camera_distance() -> float:
	if not is_inside_tree():
		return 999.0
	var viewport := get_viewport()
	if viewport == null:
		return 999.0
	var cam := viewport.get_camera_3d()
	if cam == null:
		return 999.0
	return global_position.distance_to(cam.global_position)


func is_lod_far() -> bool:
	return _lod_far


func _ground_to_terrain(delta: float) -> void:
	# Soldiers follow the same procedural height field the terrain mesh was
	# built from, and lean into the local slope. The old code pinned every
	# actor to y = 0, so garrisons hovered over valley floors and sank into
	# every hill they crossed. Ladder climbing keeps its own authored arc.
	if is_climbing or battle == null or not is_instance_valid(battle):
		return
	if not battle.has_method("ground_height_at"):
		return
	var biome_name := str(battle.get("biome"))
	if biome_name == "":
		return
	var gp := global_position
	var travel_band := _ground_travel_threshold()
	var moved := Vector2(gp.x - _ground_ref.x, gp.z - _ground_ref.y).length()
	var epoch := TerrainFactory.visual_epoch()
	var fresh_field := epoch != _ground_epoch
	if not _ground_ready or fresh_field or moved >= travel_band or _ground_timer <= 0.0:
		_ground_epoch = epoch
		_ground_ref = Vector2(gp.x, gp.z)
		_ground_timer = _ground_timer_limit()
		_ground_y = TerrainFactory.visual_height_at(gp.x, gp.z, biome_name)
		_ground_ready = true
		# A respawn, a teleport or a freshly deformed field can move the ground
		# by more than a body height. Easing over that would sink the unit
		# through the surface, so land on it in one step instead.
		if absf(_ground_y - gp.y) > 1.1:
			global_position.y = _ground_y
	if not _lod_far:
		# The lean is a slow, cosmetic value: it is resampled on its own, wider
		# travel threshold than the height, so a soldier crossing a hillside
		# keeps a steady tilt instead of chasing per-frame gradient noise.
		var lean_moved := Vector2(gp.x - _lean_ref.x, gp.z - _lean_ref.y).length()
		if not _lean_ready or fresh_field or lean_moved >= GROUND_LEAN_TRAVEL:
			_lean_ready = true
			_lean_ref = Vector2(gp.x, gp.z)
			var n := TerrainFactory.visual_ground_normal(gp.x, gp.z, biome_name)
			var fwd := -global_transform.basis.z
			var right := global_transform.basis.x
			_ground_pitch = clampf(atan2(-n.dot(fwd), n.y), -0.28, 0.28)
			_ground_roll = clampf(atan2(n.dot(right), n.y), -0.28, 0.28)
	var k := 1.0 - exp(-14.0 * delta)
	if not is_equal_approx(global_position.y, _ground_y):
		global_position.y = lerpf(global_position.y, _ground_y, k)
	if not _lod_far:
		rotation.x = lerpf(rotation.x, _ground_pitch, k)
		rotation.z = lerpf(rotation.z, _ground_roll, k)


func _ground_travel_threshold() -> float:
	if _lod_far or _cam_distance > GROUND_MID_DISTANCE:
		return GROUND_TRAVEL_FAR
	if _cam_distance > GROUND_NEAR_DISTANCE:
		return GROUND_TRAVEL_MID
	return GROUND_TRAVEL_NEAR


func _ground_timer_limit() -> float:
	return GROUND_TIMER_FAR if _ground_travel_threshold() > GROUND_TRAVEL_MID else GROUND_TIMER_MID


func _locomotion_clip() -> String:
	# Do not switch a fast unit to its run cycle as soon as it starts moving.
	# Hysteresis prevents gait flicker when steering speed hovers near the threshold.
	var speed_ratio := clampf(move_velocity.length() / maxf(0.1, move_speed), 0.0, 1.0)
	if move_speed < 4.2:
		_run_gait = false
	elif _run_gait:
		_run_gait = speed_ratio > 0.54
	else:
		_run_gait = speed_ratio >= 0.68
	return "run" if _run_gait else "walk"


func _anim_limbs(moving: bool) -> void:
	# Hidden rigs (impostor LOD, or a body whose visual was switched off) do not
	# need a single bone write or a playback-speed change.
	if _lod_far or (rig != null and not rig.visible):
		return
	var speed_ratio := clampf(move_velocity.length() / maxf(0.1, move_speed), 0.0, 1.0)
	var playback_scale := lerpf(0.82, 1.28, speed_ratio) if moving else 1.0
	# Only touch the mixer when the gait actually changed: writing speed_scale
	# every frame forces the animation player to re-evaluate its blend.
	if anim and not is_equal_approx(anim.speed_scale, playback_scale):
		anim.speed_scale = playback_scale
	if rider_anim and not is_equal_approx(rider_anim.speed_scale, playback_scale):
		rider_anim.speed_scale = playback_scale
	var want := "walk" if is_climbing else "idle"
	if not alive:
		want = "death"
	elif attack_pulse > 0.12:
		want = "attack"
	elif moving:
		want = _locomotion_clip()
	if anim:
		if _clip_lock <= 0.0:
			var clip := _anim_clip(want)
			if clip != "" and (anim.current_animation != clip or not anim.is_playing()):
				anim.play(clip, 0.14)
		_play_rider_animation(want)
		return
	# Some imported mounts expose a separate rider AnimationPlayer while the
	# horse root has no usable player. Keep the rider animated in that case too.
	if rider_anim:
		_play_rider_animation(want)
		return
	var swing := lerpf(4.0, 30.0, clampf(move_velocity.length() / maxf(0.1, move_speed), 0.0, 1.0)) if moving else 4.0
	if is_climbing:
		if arm_l:
			arm_l.rotation_degrees.x = -65.0
		if arm_r:
			arm_r.rotation_degrees.x = -65.0
		if leg_l:
			leg_l.rotation_degrees.x = sin(bob) * 38.0
		if leg_r:
			leg_r.rotation_degrees.x = -sin(bob) * 38.0
		return
	var s := sin(bob)
	if leg_l:
		leg_l.rotation_degrees.x = s * swing
	if leg_r:
		leg_r.rotation_degrees.x = -s * swing
	if arm_l:
		arm_l.rotation_degrees.x = -s * (swing * 0.7)
	if arm_r:
		var atk_x := -attack_pulse * 70.0
		arm_r.rotation_degrees.x = s * (swing * 0.55) + atk_x
	if weapon:
		weapon.rotation_degrees.x = -attack_pulse * 50.0
	if rig and moving:
		rig.position.y = absf(s) * 0.045
	elif rig:
		rig.position.y = 0.0


func _anim_clip(clip: String) -> String:
	if anim == null:
		return ""
	var aliases: Array = [clip, "malek/%s" % clip, clip.capitalize(), clip.to_lower()]
	match clip:
		"idle":
			aliases.append_array(["Idle", "Idle_A", "idle"])
		"walk":
			aliases.append_array(["Walking_A", "Walk", "Trot", "walk"])
		"run":
			aliases.append_array(["Running_A", "Run", "Trot", "run"])
		"attack":
			if visual_kind in ["archer", "crossbow"]:
				aliases.append_array(["1H_Ranged_Shooting", "2H_Ranged_Shooting", "1H_Ranged_Shoot", "2H_Ranged_Shoot", "attack"])
			elif visual_kind == "mage":
				aliases.append_array(["Spellcast_Shoot", "Spellcast_Raise", "Spellcasting", "attack"])
			else:
				aliases.append_array(["1H_Melee_Attack_Chop", "2H_Melee_Attack_Chop", "2H_Melee_Attack_Slice", "1H_Melee_Attack_Slice_Diagonal", "1H_Melee_Attack_Stab", "Head_But", "Kick", "Rear", "attack"])
		"defend":
			aliases.append_array(["Blocking", "Block", "Block_Attack", "Melee_Block", "defend"])
		"hurt":
			aliases.append_array(["Hit_A", "hurt"])
		"death":
			aliases.append_array(["Death_A", "Death", "death"])
		"victory":
			aliases.append_array(["Jump_Idle", "Rear", "victory"])
	for name in aliases:
		if anim.has_animation(str(name)):
			return str(name)
	# glTF importers may namespace clips with the armature/scene name.
	for imported_name in anim.get_animation_list():
		var normalized := str(imported_name).to_lower()
		for alias in aliases:
			var suffix := str(alias).to_lower()
			if normalized.ends_with("|" + suffix) or normalized.ends_with("/" + suffix):
				return str(imported_name)
	return ""


func _play_rider_animation(want: String) -> bool:
	if rider_anim == null:
		return false
	var aliases: Array = []
	match want:
		"idle":
			aliases = ["malek/idle", "idle", "Idle", "Idle_A"]
		"walk":
			aliases = ["malek/walk", "walk", "Walk", "Walking_A", "Trot"]
		"run":
			aliases = ["malek/run", "run", "Run", "Running_A", "Trot"]
		"attack":
			aliases = ["malek/attack", "1H_Melee_Attack_Chop", "2H_Melee_Attack_Chop", "attack"]
		"death":
			aliases = ["malek/death", "Death_A", "Death", "death"]
		"hurt":
			aliases = ["malek/hurt", "Hit_A", "Hit_React", "hurt"]
		"defend":
			aliases = ["malek/defend", "Blocking", "Block", "defend"]
		"victory":
			aliases = ["malek/victory", "Jump_Idle", "Rear", "victory"]
		_:
			aliases = [want]
	for clip in aliases:
		if rider_anim.has_animation(str(clip)):
			if rider_anim.current_animation != str(clip) or not rider_anim.is_playing():
				rider_anim.play(str(clip), 0.12)
			return true
	# Imported glTF scenes may prefix clips with their animation-library name.
	for imported_name in rider_anim.get_animation_list():
		var normalized := str(imported_name).to_lower()
		for alias in aliases:
			var suffix := str(alias).to_lower()
			if normalized.ends_with("|" + suffix) or normalized.ends_with("/" + suffix):
				if rider_anim.current_animation != str(imported_name) or not rider_anim.is_playing():
					rider_anim.play(str(imported_name), 0.12)
				return true
	return false

func set_rally(p: Vector3) -> void:
	rally = p
	if alive and state != ST_ATTACK:
		state = ST_MOVE


func turn_toward(to: Vector3, delta: float) -> void:
	var direction := to - global_position
	direction.y = 0.0
	if direction.length_squared() < 0.0064:
		return
	var target_basis := Basis.looking_at(direction.normalized(), Vector3.UP)
	var blend := clampf(delta * turn_speed, 0.0, 1.0)
	quaternion = quaternion.slerp(target_basis.get_rotation_quaternion(), blend)


func look_flat(to: Vector3) -> void:
	turn_toward(to, get_process_delta_time())


func move_towards_point(destination: Vector3, delta: float, speed_scale: float = 1.0) -> bool:
	if not alive or is_structure or delta <= 0.0:
		return false
	var offset := destination - global_position
	offset.y = 0.0
	var distance := offset.length()
	if distance <= 0.035:
		stop_moving(delta)
		return false
	var direction := offset / distance
	turn_toward(destination, delta)
	var speed_cap := move_speed * maxf(0.0, speed_scale)
	var braking_limit := sqrt(maxf(0.0, 2.0 * move_braking * distance))
	var desired_speed := minf(speed_cap, braking_limit)
	var desired_velocity := direction * desired_speed
	var acceleration := move_acceleration if desired_speed >= move_velocity.length() else move_braking
	move_velocity = move_velocity.move_toward(desired_velocity, acceleration * delta)
	var displacement := move_velocity * delta
	if displacement.length() >= distance:
		global_position += direction * distance
		move_velocity = Vector3.ZERO
	else:
		global_position += displacement
	return true


func stop_moving(delta: float) -> void:
	if delta <= 0.0:
		return
	move_velocity = move_velocity.move_toward(Vector3.ZERO, move_braking * delta)
	if move_velocity.length_squared() < 0.0009:
		move_velocity = Vector3.ZERO


func morale_multiplier() -> float:
	return lerpf(0.72, 1.0, clampf(morale / 100.0, 0.0, 1.0))


func set_squad_size(count: int) -> void:
	# Called once immediately after setup. One actor represents several actual
	# soldiers when the mobile visual budget cannot display them individually.
	squad_size = maxi(1, count)
	member_max_hp = maxf(max_hp, 0.001)
	max_hp = member_max_hp * float(squad_size)
	hp = max_hp
	_refresh_bar()


func living_squad_members() -> int:
	if not alive or hp <= 0.0:
		return 0
	return clampi(ceili(hp / maxf(member_max_hp, 0.001)), 1, squad_size)


func take_damage(amount: float) -> void:
	if not alive:
		return
	if shield > 0.0:
		var use := minf(shield, amount)
		shield -= use
		amount -= use
	if amount <= 0.0:
		_refresh_bar()
		CombatVfx.unit_hit(self)
		return
	hp -= amount
	morale = maxf(0.0, morale - minf(5.0, amount / maxf(1.0, max_hp) * 12.0))
	_refresh_bar()
	struck.emit(self, amount)
	CombatVfx.unit_hit(self)
	if alive:
		play_clip("hurt")
		_clip_lock = maxf(_clip_lock, 0.35)
	var tw := create_tween()
	tw.tween_property(self, "scale", base_scale * 1.08, 0.05)
	tw.tween_property(self, "scale", base_scale, 0.08)
	if hp <= 0.0:
		_die()


func heal(amount: float) -> void:
	if not alive:
		return
	hp = minf(max_hp, hp + amount)
	_refresh_bar()


func _refresh_bar() -> void:
	if hp_bar == null:
		return
	var r := clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
	if rig != null:
		# Progressive battle grime: clean at full strength, bloodied mid-fight,
		# battered before the squad breaks. Four shared material steps only.
		ModelLibrary.apply_battle_grime(rig, r)
	hp_bar.scale = Vector3(r, 1, 1)
	var m := hp_bar.material_override as StandardMaterial3D
	if m:
		m.albedo_color = Color(0.75 - r * 0.5, 0.15 + r * 0.65, 0.12)


func _die() -> void:
	alive = false
	state = ST_DEAD
	move_velocity = Vector3.ZERO
	hp = 0
	if hp_bar:
		hp_bar.visible = false
	if is_structure:
		var vis := find_child("structure_visual", false, false)
		if vis:
			vis.visible = false
		died.emit(self)
		var tw := create_tween()
		tw.tween_interval(0.08)
		tw.tween_callback(queue_free)
		return
	var played_death := false
	var death_clip := _anim_clip("death")
	if anim and death_clip != "":
		anim.play(death_clip)
		played_death = true
	if _play_rider_animation("death"):
		played_death = true
	if not played_death:
		rotation_degrees.z = 82
	died.emit(self)
	var host := get_parent()
	if host is Node3D:
		CombatVfx.death_burst(host as Node3D, global_position, team)
	var sink := position.y - 0.72
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "position:y", sink, 1.2)
	_fade_albedo(1.2)
	tw.set_parallel(false)
	tw.tween_callback(queue_free)


func _squash_flash() -> void:
	unit_flashed.emit(self)
	var tw := create_tween()
	tw.tween_property(self, "scale", base_scale * Vector3(1.12, 0.88, 1.12), 0.06)
	tw.tween_property(self, "scale", base_scale, 0.08)
	_pulse_white(0.12)


func _pulse_white(sec: float) -> void:
	# Keep the original material in per-instance metadata. Every new flash gets
	# its own duplicate; an older tween may restore only if it still owns the
	# visible override, so overlapping flashes cannot restore stale white mats.
	for item in find_children("*", "MeshInstance3D", true, false):
		var mi := item as MeshInstance3D
		var original: StandardMaterial3D = null
		if mi.has_meta("unit_flash_base_material"):
			original = mi.get_meta("unit_flash_base_material") as StandardMaterial3D
		else:
			original = mi.material_override as StandardMaterial3D
			if original == null:
				continue
			mi.set_meta("unit_flash_base_material", original)
		var flash_mat := original.duplicate() as StandardMaterial3D
		flash_mat.albedo_color = Color(1, 1, 1, original.albedo_color.a)
		mi.material_override = flash_mat
		var unit := self
		var node := mi
		var base := original
		var tw := create_tween()
		tw.tween_interval(sec)
		tw.tween_callback(func() -> void:
			if not is_instance_valid(unit) or not is_instance_valid(node):
				return
			if node.material_override == flash_mat:
				node.material_override = base
				node.remove_meta("unit_flash_base_material")
		)


func _fade_albedo(sec: float) -> void:
	for item in find_children("*", "MeshInstance3D", true, false):
		var mi := item as MeshInstance3D
		var src := mi.material_override
		if src == null:
			src = mi.get_active_material(0)
		if src == null:
			continue
		var mat := src.duplicate() as StandardMaterial3D
		if mat == null:
			continue
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = mat
		create_tween().tween_property(mat, "albedo_color:a", 0.0, sec)


func can_attack() -> bool:
	return alive and attack_timer <= 0.0


func begin_attack() -> void:
	attack_timer = attack_cd
	attack_pulse = 1.0
	state = ST_ATTACK
	_squash_flash()
	play_clip("attack")
	_clip_lock = 0.45


func play_clip(clip: String) -> void:
	# Main-body and mounted-rider rigs are independent in some imported GLBs.
	# A missing root AnimationPlayer must never suppress the rider's combat clip.
	if anim:
		var resolved := _anim_clip(clip)
		if resolved != "":
			anim.play(resolved, 0.10)
			var played := anim.get_animation(resolved)
			if played:
				_clip_lock = played.length
	_play_rider_animation(clip)
