class_name WindSway
extends Node3D

## Flags sway in yaw+roll. Tree crowns sway; trunks stay planted.
## Mode is chosen in _ready from the node name — no per-frame allocation.
##
## Every sway node registers itself in one static list. A single tick from the
## active gameplay scene (kingdom / battle / world map) advances the whole
## list, instead of dozens of per-node _process callbacks each querying the
## clock. Ticks receive the scaled combat delta, so pausing a battle freezes
## the vegetation with everything else.

static var _registry: Array = []
static var _phase := 0.0

var _base_y := 0.0
var _amp := 12.0
var _speed := 2.8
var _mode := 2 # 0 flag, 1 crown, 2 whole-tree yaw only


static func advance(delta: float) -> void:
	if delta <= 0.0:
		return
	_phase += delta
	if _registry.is_empty():
		return
	# The low preset freezes vegetation on purpose: skip the whole walk instead of
	# paying a call per sway node to discover that it must not move.
	if MeshFactory._quality == "low":
		return
	var write := 0
	for read in range(_registry.size()):
		var sway = _registry[read].get_ref()
		if sway == null or not is_instance_valid(sway) or not sway.is_inside_tree():
			continue
		if write != read:
			_registry[write] = _registry[read]
		write += 1
		sway._sway(_phase)
	if write < _registry.size():
		_registry.resize(write)


static func registry_size() -> int:
	return _registry.size()


func _ready() -> void:
	_base_y = rotation_degrees.y
	var n := String(name).to_lower()
	if n.begins_with("crown") or bool(get_meta("wind_crown", false)):
		_amp = 5.5
		_mode = 1
	elif n.begins_with("tree") or n.find("tree") >= 0:
		# Kenney trees are a single mesh. Yaw-only keeps the trunk in the ground.
		_amp = 3.2
		_mode = 2
	elif n.begins_with("flag"):
		_amp = 16.0
		_mode = 0
	_registry.append(weakref(self))


func _exit_tree() -> void:
	for i in range(_registry.size() - 1, -1, -1):
		if _registry[i].get_ref() == self:
			_registry.remove_at(i)


func _sway(phase: float) -> void:
	if MeshFactory._quality == "low":
		return
	var t := phase * _speed + global_position.x * 0.35
	var s := sin(t)
	rotation_degrees.y = _base_y + s * _amp
	if _mode == 2:
		return
	rotation_degrees.z = sin(t * 0.7) * (_amp * (0.22 if _mode == 1 else 0.15))
