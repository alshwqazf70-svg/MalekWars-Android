class_name HarvestAnimator
extends Node

## Procedural harvest cycles for the king, layered on top of his idle clip.
##
## The shipped character GLBs only carry eight clips (idle, walk, run, attack,
## defend, hurt, death, victory), so a node harvest used to reuse the generic
## attack swing: the same motion for felling a tree, picking berries and breaking
## ore, and one single swing for the whole work time. Instead of shipping three
## more baked clips per character (more memory, more build time, longer import),
## the rig is posed by hand each frame for the three tool motions:
##
##   chop  one-handed axe: wind up, strike, recover, repeat
##   pick  bend at the waist, reach with the free hand, pluck, straighten up
##   mine  two-handed pick: both arms overhead, slam down, bounce, repeat
##
## Only rotations are written, and only on the spine/arm/weapon bones, so the
## weapon mesh stays parented to the weapon bone (the tool never leaves the hand)
## and no other character's motion changes. The node runs at a high process
## priority so its pose lands after the AnimationPlayer wrote the idle frame.

const PROCESS_PRIORITY := 250

const KIND_CHOP := "chop"
const KIND_PICK := "pick"
const KIND_MINE := "mine"
const KIND_BUILD := "build"

## One swing, in seconds. Short enough that the work time always shows several
## repeated strikes instead of a single frozen pose.
const CYCLES := {KIND_CHOP: 0.58, KIND_PICK: 0.55, KIND_MINE: 0.82, KIND_BUILD: 0.48}

## Peak rotation delta in radians, applied about the bone's local X axis. The
## wind-up multiplies these by +1 and the strike by -0.85, so a chop raises the
## axe behind the shoulder and then drives it down past the starting pose.
const AMPLITUDE := {
	KIND_BUILD: {"arm_r": -0.85, "forearm_r": -0.65, "spine": 0.22, "arm_l": -0.45},
	KIND_CHOP: {"arm_r": -1.55, "forearm_r": -0.55, "weapon": -0.30, "spine": 0.14, "arm_l": -0.35},
	KIND_PICK: {"spine": 0.46, "hips": 0.10, "arm_l": -1.05, "forearm_l": -0.35, "neck": 0.22, "arm_r": -0.25},
	KIND_MINE: {"arm_l": -2.05, "arm_r": -2.05, "forearm_l": -0.35, "forearm_r": -0.35, "spine": 0.24, "weapon": -0.15},
}

## Bones the rig may be posed on. "weapon" is in the list because the weapon
## mesh is skinned to that bone: rotating it swings the tool in the hand.
const POSED_BONES := ["spine", "hips", "neck", "arm_l", "arm_r", "forearm_l",
		"forearm_r", "hand_l", "hand_r", "weapon"]

var skeleton: Skeleton3D
var active := false
var kind := ""
var elapsed := 0.0

var _bones := {}
var _rest := {}
var _tools: Dictionary = {}
var _weapon_scale := Vector3.ONE


func _init() -> void:
	# AnimationPlayers sit at priority 0, so a higher number here means the
	# procedural pose is written after the clip for the same frame.
	process_priority = PROCESS_PRIORITY
	set_process(false)


## Which motion a resource kind needs. One definition, used by the controller and
## by the tests.
static func kind_for_node(node_kind: String) -> String:
	match str(node_kind):
		"tree":
			return KIND_CHOP
		"berry":
			return KIND_PICK
		"rock", "iron_rock", "gold_vein":
			return KIND_MINE
	return KIND_CHOP


static func cycle_seconds(kind_id: String) -> float:
	return float(CYCLES.get(kind_id, CYCLES[KIND_CHOP]))


## Normalised swing weight: 0 at rest, 1 at the top of the wind-up, negative
## during the strike, back to 0 as the arm recovers. `seconds` is wall time; the
## helper wraps it so any time value maps onto the same cycle.
static func swing(seconds: float, kind_id: String) -> float:
	var u := fposmod(seconds / maxf(0.05, cycle_seconds(kind_id)), 1.0)
	if u < 0.55:
		var w := u / 0.55
		return w * w * (3.0 - 2.0 * w)
	if u < 0.72:
		return lerpf(1.0, -0.85, (u - 0.55) / 0.17)
	return lerpf(-0.85, 0.0, (u - 0.72) / 0.28)


## Rotation delta for one bone at one moment, in radians. Pure maths so the
## motions can be tested without a skeleton.
static func angle_for(kind_id: String, bone: String, seconds: float) -> float:
	var table: Dictionary = AMPLITUDE.get(kind_id, AMPLITUDE[KIND_CHOP])
	if not table.has(bone):
		return 0.0
	return float(table[bone]) * swing(seconds, kind_id)


func setup(root: Node3D) -> bool:
	_bones.clear()
	_rest.clear()
	skeleton = null
	if not is_instance_valid(root):
		return false
	var found := root.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return false
	skeleton = found[0] as Skeleton3D
	for bone in POSED_BONES:
		var index := skeleton.find_bone(bone)
		if index < 0:
			continue
		_bones[bone] = index
		var rest := skeleton.get_bone_rest(index)
		_rest[bone] = rest.basis.get_rotation_quaternion()
	if _bones.has("weapon"):
		_weapon_scale = skeleton.get_bone_pose_scale(int(_bones["weapon"]))
	if skeleton.find_bone("hand_r") >= 0 and _tools.is_empty():
		var anchor := BoneAttachment3D.new()
		anchor.name = "HarvestToolGrip"
		anchor.bone_name = "hand_r"
		skeleton.add_child(anchor)
		for tool_kind in [KIND_CHOP, KIND_MINE, KIND_PICK, KIND_BUILD]:
			var tool := Node3D.new()
			tool.name = "HarvestTool_" + tool_kind
			anchor.add_child(tool)
			tool.visible = false
			_tools[tool_kind] = tool
			if tool_kind == KIND_PICK:
				# Empty hand for sowing/plucking; no sword cutting through the crop.
				continue
			MeshFactory.add_cyl(tool, Vector3(0, 0.20, 0.04), 0.025, 0.65, Color(0.48, 0.31, 0.16))
			var head := MeshFactory.add_box(tool, Vector3(0, 0.49, 0.04), Vector3(0.42 if tool_kind == KIND_MINE else 0.24, 0.07 if tool_kind == KIND_MINE else 0.19, 0.16 if tool_kind == KIND_BUILD else 0.065), Color(0.48, 0.52, 0.51))
			head.material_override = MeshFactory.mat(Color(0.48, 0.52, 0.51), 0.28, 0.72)
	return not _bones.is_empty()


func start(kind_id: String) -> bool:
	kind = kind_id
	elapsed = 0.0
	active = not _bones.is_empty()
	for tool_kind in _tools:
		_tools[tool_kind].visible = active and tool_kind == kind_id
	set_process(active)
	return active


func stop() -> void:
	# Restore the rest rotation, not a frozen mid-swing frame: the idle clip owns
	# these bones again the moment the job ends.
	if is_instance_valid(skeleton):
		for bone in _bones.keys():
			skeleton.set_bone_pose_rotation(int(_bones[bone]), _rest[bone])
		if _bones.has("weapon"):
			skeleton.set_bone_pose_scale(int(_bones["weapon"]), _weapon_scale)
	for tool in _tools.values():
		if is_instance_valid(tool):
			tool.visible = false
	active = false
	elapsed = 0.0
	set_process(false)


func is_active() -> bool:
	return active


func _process(delta: float) -> void:
	if not active or not is_instance_valid(skeleton):
		return
	elapsed += delta
	if _bones.has("weapon") and not _tools.is_empty():
		skeleton.set_bone_pose_scale(int(_bones["weapon"]), Vector3.ONE * 0.001)
	for bone in _bones.keys():
		var angle := angle_for(kind, str(bone), elapsed)
		var rest: Quaternion = _rest[bone]
		skeleton.set_bone_pose_rotation(int(_bones[bone]), rest * Quaternion(Vector3.RIGHT, angle))
