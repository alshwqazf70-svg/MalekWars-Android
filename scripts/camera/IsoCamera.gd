class_name IsoCamera
extends Camera3D

@export var focus := Vector3.ZERO
@export var distance := 26.0
@export var min_distance := 11.0
@export var max_distance := 46.0
@export var height_ratio := 0.82
@export var yaw := 28.0
@export var bounds := Rect2(-36, -36, 72, 72)
@export var pan_scale := 0.028

var _dragging := false
var _last := Vector2.ZERO
var _moved := 0.0
var _pinch := 0.0
var _touches: Dictionary = {}
var consume_taps := true
var _shake := 0.0
signal world_tapped(point: Vector3)


func _ready() -> void:
	projection = PROJECTION_PERSPECTIVE
	fov = 42.0
	near = 0.2
	far = 220.0
	current = true
	_apply()


func punch(amount := 0.32) -> void:
	_shake = maxf(_shake, amount)


func _process(delta: float) -> void:
	if _shake <= 0.0:
		return
	_shake = maxf(0.0, _shake - delta * 3.2)
	_apply()


func _apply() -> void:
	var d := distance
	var h := d * height_ratio
	var rad := deg_to_rad(yaw)
	var jitter := Vector3.ZERO
	if _shake > 0.01:
		jitter = Vector3(randf_range(-1.0, 1.0), randf_range(-0.35, 0.35), randf_range(-1.0, 1.0)) * _shake * 0.28
	position = focus + Vector3(sin(rad) * d * 0.72, h, cos(rad) * d * 0.72) + jitter
	var look := focus + Vector3(0, 0.4, 0)
	if position.distance_to(look) > 0.05:
		look_at(look, Vector3.UP)


func set_focus_clamped(p: Vector3) -> void:
	focus.x = clampf(p.x, bounds.position.x, bounds.position.x + bounds.size.x)
	focus.z = clampf(p.z, bounds.position.y, bounds.position.y + bounds.size.y)
	focus.y = 0.0
	_apply()


func _gui_blocks(_screen: Vector2) -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var hovered := vp.gui_get_hovered_control()
	if hovered != null and hovered.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	var emu := bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true))
	if emu and (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return
	if event is InputEventScreenTouch:
		var st0 := event as InputEventScreenTouch
		if _gui_blocks(st0.position):
			return
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
			if _touches.size() == 1:
				_dragging = true
				_last = st.position
				_moved = 0.0
			elif _touches.size() == 2:
				_pinch = _touch_dist()
		else:
			if _touches.size() == 1 and _moved < 18.0 and consume_taps:
				_emit_tap(st.position)
			_touches.erase(st.index)
			if _touches.is_empty():
				_dragging = false
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _gui_blocks(sd.position):
			return
		_touches[sd.index] = sd.position
		if _touches.size() >= 2:
			var d := _touch_dist()
			if _pinch > 0.0:
				distance = clampf(distance * (_pinch / maxf(d, 1.0)), min_distance, max_distance)
			_pinch = d
			_apply()
		elif _dragging:
			var delta: Vector2 = sd.position - _last
			_moved += delta.length()
			_last = sd.position
			var right := global_transform.basis.x
			var fwd := global_transform.basis.z
			right.y = 0
			fwd.y = 0
			right = right.normalized()
			fwd = fwd.normalized()
			set_focus_clamped(focus - right * delta.x * pan_scale * (distance / 24.0) - fwd * delta.y * pan_scale * (distance / 24.0))
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if _gui_blocks(mb.position):
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = clampf(distance - 1.6, min_distance, max_distance)
			_apply()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = clampf(distance + 1.6, min_distance, max_distance)
			_apply()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_last = mb.position
				_moved = 0.0
			else:
				if _moved < 18.0 and consume_taps:
					_emit_tap(mb.position)
				_dragging = false
	elif event is InputEventMouseMotion and _dragging and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		var mm := event as InputEventMouseMotion
		_moved += mm.relative.length()
		var right := global_transform.basis.x
		var fwd := global_transform.basis.z
		right.y = 0
		fwd.y = 0
		right = right.normalized()
		fwd = fwd.normalized()
		set_focus_clamped(focus - right * mm.relative.x * pan_scale * (distance / 24.0) - fwd * mm.relative.y * pan_scale * (distance / 24.0))


func _touch_dist() -> float:
	var pts: Array = _touches.values()
	if pts.size() < 2:
		return 0.0
	return pts[0].distance_to(pts[1])


func _emit_tap(screen: Vector2) -> void:
	var origin := project_ray_origin(screen)
	var dir := project_ray_normal(screen)
	if absf(dir.y) < 0.001:
		return
	var dist := -origin.y / dir.y
	if dist < 0.0:
		return
	world_tapped.emit(origin + dir * dist)


func rotate_by(deg: float) -> void:
	yaw += deg
	_apply()
