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
# When set, taps are resolved against the procedural terrain height field
# instead of the y = 0 plane, so orders land on slopes exactly where the
# player aimed. Empty keeps the legacy flat-plane behaviour.
@export var terrain_biome: String = ""

var _dragging := false
var _last := Vector2.ZERO
var _moved := 0.0
var _pinch := 0.0
var _touches: Dictionary = {}
var _touch_tokens: Dictionary = {}
var _touch_serial := 0
var _mouse_generation := 0
var consume_taps := true
var double_tap_recenter := false
var _shake := 0.0
var home_focus := Vector3.ZERO
var home_distance := 26.0
var _pan_vel := Vector3.ZERO
var _recenter_t := 0.0
var _last_tap_ms := 0
var _last_tap_pos := Vector2.ZERO
var _tap_generation := 0
signal world_tapped(point: Vector3)


func _ready() -> void:
	projection = PROJECTION_PERSPECTIVE
	fov = 42.0
	near = 0.2
	far = 220.0
	current = true
	if home_distance <= 0.01:
		home_distance = distance
	_apply()


func set_home(p: Vector3, dist := -1.0) -> void:
	home_focus = Vector3(p.x, 0.0, p.z)
	home_distance = dist if dist > 0.0 else distance


func recenter(instant := false) -> void:
	_tap_generation += 1
	_last_tap_ms = 0
	_pan_vel = Vector3.ZERO
	if instant:
		focus = home_focus
		distance = home_distance
		_recenter_t = 0.0
		_apply()
		return
	_recenter_t = 0.55


func punch(amount := 0.32) -> void:
	_shake = maxf(_shake, amount)


func _process(delta: float) -> void:
	var dirty := false
	if _recenter_t > 0.0:
		_recenter_t = maxf(0.0, _recenter_t - delta)
		var w := clampf(delta * 7.2, 0.0, 1.0)
		focus = focus.lerp(home_focus, w)
		distance = lerpf(distance, home_distance, w)
		if focus.distance_to(home_focus) < 0.08 and absf(distance - home_distance) < 0.2:
			focus = home_focus
			distance = home_distance
			_recenter_t = 0.0
		dirty = true
	elif not _dragging and _touches.is_empty() and _pan_vel.length() > 0.04:
		# Inertia only after release; applying it during the drag doubled pan speed.
		set_focus_clamped(focus + _pan_vel * delta)
		_pan_vel *= exp(-delta * 7.4)
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 3.2)
		dirty = true
	if dirty:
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
	focus.y = TerrainFactory.visual_height_at(focus.x, focus.z, terrain_biome) if terrain_biome != "" else 0.0
	_apply()


func cancel_gestures() -> void:
	_touches.clear()
	_touch_tokens.clear()
	_dragging = false
	_pinch = 0.0
	_pan_vel = Vector3.ZERO
	_recenter_t = 0.0
	_tap_generation += 1
	_last_tap_ms = 0
	_mouse_generation += 1


func begin_actor_steering() -> void:
	# Invalidate a delayed tap without stealing a world finger already panning.
	_pan_vel = Vector3.ZERO
	_recenter_t = 0.0
	_tap_generation += 1
	_last_tap_ms = 0
	_moved = 18.0


func follow_actor(point: Vector3, delta: float) -> void:
	# A second finger can still inspect/pinch the world while the first steers.
	if _dragging or not _touches.is_empty():
		return
	_pan_vel = Vector3.ZERO
	_recenter_t = 0.0
	set_focus_clamped(focus.lerp(point, 1.0 - exp(-delta * 3.5)))


func _gui_blocks(_screen: Vector2) -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var hovered := vp.gui_get_hovered_control()
	if hovered != null and hovered.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return true
	return false


func _input(event: InputEvent) -> void:
	# GUI controls may consume a release after a gesture began in the world.
	# Defer cleanup so normal unhandled releases can still generate a tap;
	# if the GUI consumed the event, only the stale gesture is cancelled.
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if not touch.pressed and _touches.has(touch.index):
			call_deferred("_finish_touch_if_current", touch.index, int(_touch_tokens.get(touch.index, 0)))
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT and not mouse.pressed:
			call_deferred("_finish_mouse_if_current", _mouse_generation)


func _finish_touch_if_current(index: int, token: int) -> void:
	if _touches.has(index) and int(_touch_tokens.get(index, 0)) == token:
		_finish_touch(index)


func _finish_mouse_if_current(generation: int) -> void:
	if generation == _mouse_generation:
		_finish_mouse_drag()


func _finish_touch(index: int) -> void:
	if not _touches.has(index):
		return
	_touches.erase(index)
	_touch_tokens.erase(index)
	if _touches.size() >= 2:
		_pinch = _touch_dist()
		_moved = 18.0
		_dragging = true
	elif _touches.size() == 1:
		var remaining: Array = _touches.values()
		_last = remaining[0]
		_moved = 18.0
		_dragging = true
		_pinch = 0.0
	elif _touches.is_empty():
		_dragging = false
		_pinch = 0.0


func _finish_mouse_drag() -> void:
	if _touches.is_empty():
		_dragging = false


func _unhandled_input(event: InputEvent) -> void:
	var emu := bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true))
	# Keep native touch events for pinch/drag. GUI controls consume their own touches;
	# ignore only the emulated mouse copy so the camera never handles one finger twice.
	if emu and event.device == InputEvent.DEVICE_ID_EMULATION and (event is InputEventMouseButton or event is InputEventMouseMotion):
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.canceled:
			_finish_touch(st.index)
			_tap_generation += 1
			get_viewport().set_input_as_handled()
			return
		if st.pressed:
			if _gui_blocks(st.position):
				return
			_touch_serial += 1
			_touch_tokens[st.index] = _touch_serial
			_touches[st.index] = st.position
			if _touches.size() == 1:
				_dragging = true
				_last = st.position
				_moved = 0.0
			elif _touches.size() == 2:
				_pinch = _touch_dist()
		else:
			if not _touches.has(st.index):
				return
			if _touches.size() == 1 and _moved < 18.0 and consume_taps and not _gui_blocks(st.position):
				_emit_tap(st.position)
			_finish_touch(st.index)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if not _touches.has(sd.index):
			return
		_touches[sd.index] = sd.position
		if _touches.size() >= 2:
			_recenter_t = 0.0
			_tap_generation += 1
			_last_tap_ms = 0
			_pan_vel = Vector3.ZERO
			var d := _touch_dist()
			if _pinch > 0.0:
				distance = clampf(distance * (_pinch / maxf(d, 1.0)), min_distance, max_distance)
			_pinch = d
			_apply()
		elif _dragging:
			var delta: Vector2 = sd.position - _last
			_last = sd.position
			_pan_by_screen_delta(delta)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if _gui_blocks(mb.position):
			if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
				_finish_mouse_drag()
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_recenter_t = 0.0
			distance = clampf(distance - 1.6, min_distance, max_distance)
			_apply()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_recenter_t = 0.0
			distance = clampf(distance + 1.6, min_distance, max_distance)
			_apply()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mouse_generation += 1
				_dragging = true
				_last = mb.position
				_moved = 0.0
			else:
				if not _dragging:
					return
				if _moved < 18.0 and consume_taps:
					_emit_tap(mb.position)
				_dragging = false
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _dragging and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		var mm := event as InputEventMouseMotion
		_pan_by_screen_delta(mm.relative)
		get_viewport().set_input_as_handled()


func _pan_by_screen_delta(delta: Vector2) -> void:
	if delta.length_squared() <= 0.0:
		return
	_recenter_t = 0.0
	_tap_generation += 1
	_last_tap_ms = 0
	_moved += delta.length()
	var right := global_transform.basis.x
	var fwd := global_transform.basis.z
	right.y = 0.0
	fwd.y = 0.0
	right = right.normalized()
	fwd = fwd.normalized()
	var pan := -right * delta.x * pan_scale * (distance / 24.0) - fwd * delta.y * pan_scale * (distance / 24.0)
	_pan_vel = pan * 48.0
	set_focus_clamped(focus + pan)


func _touch_dist() -> float:
	var pts: Array = _touches.values()
	if pts.size() < 2:
		return 0.0
	return pts[0].distance_to(pts[1])


func _emit_tap(screen: Vector2) -> void:
	if not double_tap_recenter:
		_emit_world_tap(screen)
		return
	var now := Time.get_ticks_msec()
	if _last_tap_ms > 0 and now - _last_tap_ms <= 320 and _last_tap_pos.distance_to(screen) <= 52.0:
		_tap_generation += 1
		_last_tap_ms = 0
		recenter()
		return
	_last_tap_ms = now
	_last_tap_pos = screen
	_tap_generation += 1
	var generation := _tap_generation
	var tree := get_tree()
	if tree:
		tree.create_timer(0.32).timeout.connect(_emit_delayed_tap.bind(screen, generation))
	else:
		_emit_world_tap(screen)


func _emit_delayed_tap(screen: Vector2, generation: int) -> void:
	if generation != _tap_generation:
		return
	_last_tap_ms = 0
	_emit_world_tap(screen)


func _emit_world_tap(screen: Vector2) -> void:
	var origin := project_ray_origin(screen)
	var dir := project_ray_normal(screen)
	if terrain_biome != "":
		var hit := _raycast_terrain(origin, dir)
		if hit > 0.0:
			world_tapped.emit(origin + dir * hit)
			return
	if absf(dir.y) < 0.001:
		return
	var dist := -origin.y / dir.y
	if dist < 0.0:
		return
	world_tapped.emit(origin + dir * dist)


func _raycast_terrain(origin: Vector3, dir: Vector3) -> float:
	# Coarse march with an adaptive step, then a bisection refine. Cheap enough
	# for a tap handler and free of physics bodies on the terrain mesh.
	var t_prev := 0.0
	var f_prev := origin.y - TerrainFactory.height_at(origin.x, origin.z, terrain_biome)
	if f_prev <= 0.0:
		# The camera may start inside a hill cut; treat the first sample as the hit.
		return 0.0
	var t := 0.0
	var step := 1.5
	for i in 96:
		t += step
		var p := origin + dir * t
		var f := p.y - TerrainFactory.height_at(p.x, p.z, terrain_biome)
		if f <= 0.0 and f_prev > 0.0:
			var a := t_prev
			var b := t
			for j in 8:
				var m := (a + b) * 0.5
				var pm := origin + dir * m
				if pm.y - TerrainFactory.height_at(pm.x, pm.z, terrain_biome) > 0.0:
					a = m
				else:
					b = m
			return (a + b) * 0.5
		t_prev = t
		f_prev = f
		step = clampf(f * 0.5, 0.75, 6.0)
		if t > 240.0:
			break
	return -1.0


func rotate_by(deg: float) -> void:
	yaw += deg
	_apply()
