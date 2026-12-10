class_name WindSway
extends Node3D

var _base_y := 0.0
var _amp := 12.0
var _speed := 0.0028


func _ready() -> void:
	_base_y = rotation_degrees.y
	var n := String(name).to_lower()
	if n.begins_with("tree"):
		_amp = 4.0
	elif n.begins_with("flag"):
		_amp = 16.0


func _process(_d: float) -> void:
	var t := Time.get_ticks_msec() * _speed + global_position.x * 0.35
	rotation_degrees.y = _base_y + sin(t) * _amp
	rotation_degrees.z = sin(t * 0.7) * (_amp * 0.15)
