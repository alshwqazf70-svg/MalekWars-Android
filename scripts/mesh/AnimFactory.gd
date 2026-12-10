class_name AnimFactory
extends RefCounted

const CLIPS := ["idle", "walk", "run", "attack", "defend", "hurt", "death", "victory"]


static func attach(rig: Node3D) -> AnimationPlayer:
	var skel := _skeleton(rig)
	rig.add_child(skel)
	var ap := AnimationPlayer.new()
	ap.name = "anim"
	var lib := AnimationLibrary.new()
	lib.add_animation("idle", _clip_idle())
	lib.add_animation("walk", _clip_walk(1.0, 28.0))
	lib.add_animation("run", _clip_walk(0.55, 42.0))
	lib.add_animation("attack", _clip_attack())
	lib.add_animation("defend", _clip_defend())
	lib.add_animation("hurt", _clip_hurt())
	lib.add_animation("death", _clip_death())
	lib.add_animation("victory", _clip_victory())
	ap.add_animation_library("", lib)
	rig.add_child(ap)
	ap.play("idle")
	return ap


static func _skeleton(rig: Node3D) -> Skeleton3D:
	var sk := Skeleton3D.new()
	sk.name = "skel"
	_bone(sk, "root", -1, Vector3.ZERO)
	_bone(sk, "hips", 0, Vector3(0, 0.42, 0))
	_bone(sk, "spine", 1, Vector3(0, 0.38, 0))
	_bone(sk, "head", 2, Vector3(0, 0.32, 0))
	_bone(sk, "arm_l", 2, Vector3(-0.30, 0.22, 0))
	_bone(sk, "arm_r", 2, Vector3(0.30, 0.22, 0))
	_bone(sk, "leg_l", 1, Vector3(-0.13, 0.0, 0))
	_bone(sk, "leg_r", 1, Vector3(0.13, 0.0, 0))
	_bone(sk, "weapon", 5, Vector3(0.0, -0.25, 0.18))
	sk.set_meta("rig_name", rig.name)
	return sk


static func _bone(sk: Skeleton3D, n: String, parent: int, origin: Vector3) -> void:
	var i := sk.get_bone_count()
	sk.add_bone(n)
	if parent >= 0:
		sk.set_bone_parent(i, parent)
	sk.set_bone_rest(i, Transform3D(Basis(), origin))


static func _rot_track(anim: Animation, node: String, keys: Array) -> void:
	var idx := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(idx, NodePath(node + ":rotation_degrees"))
	anim.value_track_set_update_mode(idx, Animation.UPDATE_CONTINUOUS)
	for k in keys:
		anim.track_insert_key(idx, float(k[0]), k[1])


static func _clip_idle() -> Animation:
	var a := Animation.new()
	a.length = 1.6
	a.loop_mode = Animation.LOOP_LINEAR
	_rot_track(a, "arm_l", [[0.0, Vector3(8, 0, 6)], [0.8, Vector3(4, 0, 8)], [1.6, Vector3(8, 0, 6)]])
	_rot_track(a, "arm_r", [[0.0, Vector3(6, 0, -6)], [0.8, Vector3(10, 0, -4)], [1.6, Vector3(6, 0, -6)]])
	_rot_track(a, "head", [[0.0, Vector3(0, 0, 0)], [0.8, Vector3(3, 6, 0)], [1.6, Vector3(0, 0, 0)]])
	return a


static func _clip_walk(length: float, swing: float) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR
	_rot_track(a, "leg_l", [[0.0, Vector3(-swing, 0, 0)], [length * 0.5, Vector3(swing, 0, 0)], [length, Vector3(-swing, 0, 0)]])
	_rot_track(a, "leg_r", [[0.0, Vector3(swing, 0, 0)], [length * 0.5, Vector3(-swing, 0, 0)], [length, Vector3(swing, 0, 0)]])
	_rot_track(a, "arm_l", [[0.0, Vector3(swing * 0.7, 0, 8)], [length * 0.5, Vector3(-swing * 0.7, 0, 8)], [length, Vector3(swing * 0.7, 0, 8)]])
	_rot_track(a, "arm_r", [[0.0, Vector3(-swing * 0.7, 0, -8)], [length * 0.5, Vector3(swing * 0.7, 0, -8)], [length, Vector3(-swing * 0.7, 0, -8)]])
	return a


static func _clip_attack() -> Animation:
	var a := Animation.new()
	a.length = 0.45
	a.loop_mode = Animation.LOOP_NONE
	_rot_track(a, "arm_r", [[0.0, Vector3(20, 0, -10)], [0.12, Vector3(-95, 10, -20)], [0.45, Vector3(10, 0, -8)]])
	_rot_track(a, "arm_r/weapon", [[0.0, Vector3(0, 0, 0)], [0.12, Vector3(-40, 0, 0)], [0.45, Vector3(0, 0, 0)]])
	_rot_track(a, "spine", [[0.0, Vector3(0, 0, 0)], [0.12, Vector3(12, 18, 0)], [0.45, Vector3(0, 0, 0)]])
	return a


static func _clip_defend() -> Animation:
	var a := Animation.new()
	a.length = 0.6
	a.loop_mode = Animation.LOOP_NONE
	_rot_track(a, "arm_l", [[0.0, Vector3(10, 0, 8)], [0.2, Vector3(-25, 0, 35)], [0.6, Vector3(-10, 0, 20)]])
	_rot_track(a, "head", [[0.0, Vector3(0, 0, 0)], [0.2, Vector3(8, 0, 0)], [0.6, Vector3(4, 0, 0)]])
	return a


static func _clip_hurt() -> Animation:
	var a := Animation.new()
	a.length = 0.35
	a.loop_mode = Animation.LOOP_NONE
	_rot_track(a, "spine", [[0.0, Vector3(0, 0, 0)], [0.12, Vector3(-18, -12, 0)], [0.35, Vector3(0, 0, 0)]])
	_rot_track(a, "head", [[0.0, Vector3(0, 0, 0)], [0.12, Vector3(16, -10, 0)], [0.35, Vector3(0, 0, 0)]])
	return a


static func _clip_death() -> Animation:
	var a := Animation.new()
	a.length = 0.8
	a.loop_mode = Animation.LOOP_NONE
	_rot_track(a, "spine", [[0.0, Vector3(0, 0, 0)], [0.8, Vector3(0, 0, 82)]])
	_rot_track(a, "leg_l", [[0.0, Vector3(0, 0, 0)], [0.8, Vector3(20, 0, 10)]])
	_rot_track(a, "leg_r", [[0.0, Vector3(0, 0, 0)], [0.8, Vector3(-10, 0, -8)]])
	return a


static func _clip_victory() -> Animation:
	var a := Animation.new()
	a.length = 1.2
	a.loop_mode = Animation.LOOP_LINEAR
	_rot_track(a, "arm_r", [[0.0, Vector3(-10, 0, 0)], [0.4, Vector3(-160, 0, 10)], [0.8, Vector3(-120, 0, -10)], [1.2, Vector3(-160, 0, 10)]])
	_rot_track(a, "head", [[0.0, Vector3(0, 0, 0)], [0.6, Vector3(-8, 12, 0)], [1.2, Vector3(0, 0, 0)]])
	return a
