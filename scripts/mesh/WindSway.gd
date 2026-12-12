class_name WindSway
extends Node3D

## Flags sway in yaw+roll. Tree crowns sway; trunks stay planted.
## Mode is chosen in _ready from the node name — no per-frame allocation.

var _base_y := 0.0
var _amp := 12.0
var _speed := 0.0028
var _mode := 2 # 0 flag, 1 crown, 2 whole-tree yaw only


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


func _process(_d: float) -> void:
	if MeshFactory._quality == "low":
		return
	var t := Time.get_ticks_msec() * _speed + global_position.x * 0.35
	var s := sin(t)
	rotation_degrees.y = _base_y + s * _amp
	if _mode == 2:
		return
	rotation_degrees.z = sin(t * 0.7) * (_amp * (0.22 if _mode == 1 else 0.15))
