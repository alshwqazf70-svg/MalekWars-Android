class_name KingdomJoystick
extends Control

## Owns exactly one physical pointer. Screen gestures outside the pad remain free
## for the camera and action buttons, including a simultaneous second finger.
signal steering_changed(direction: Vector2, held: bool)
const DEAD_ZONE := 0.16
var direction := Vector2.ZERO
var pointer := -1
var _thumb := Vector2.ZERO
var _mouse := false

func _ready() -> void:
	layout_direction = Control.LAYOUT_DIRECTION_LTR
	mouse_filter = Control.MOUSE_FILTER_STOP
	get_viewport().size_changed.connect(_layout_for_viewport)
	_layout_for_viewport()
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree():
			release()
	)


func _layout_for_viewport() -> void:
	if not is_inside_tree():
		return
	var screen := get_viewport_rect().size
	var diameter := clampf(screen.y * 0.255, 144.0, 184.0)
	var bottom_inset := clampf(screen.y * 0.16, 88.0, 116.0)
	offset_left = minf(24.0, screen.x * 0.035)
	offset_right = offset_left + diameter
	offset_bottom = -bottom_inset
	offset_top = -bottom_inset - diameter

static func remap_stick(offset: Vector2, radius: float) -> Vector2:
	var value := offset / maxf(1.0, radius)
	var length := minf(1.0, value.length())
	if length <= DEAD_ZONE:
		return Vector2.ZERO
	return value.normalized() * ((length - DEAD_ZONE) / (1.0 - DEAD_ZONE))

func owns_screen_point(point: Vector2) -> bool:
	return is_visible_in_tree() and get_global_rect().has_point(point)

func release() -> void:
	var held := pointer >= 0 or _mouse
	pointer = -1
	_mouse = false
	direction = Vector2.ZERO
	_thumb = Vector2.ZERO
	if held:
		steering_changed.emit(direction, false)
	queue_redraw()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		release()

func _steer(screen: Vector2) -> void:
	var radius := minf(size.x, size.y) * 0.38
	var offset := screen - (global_position + size * 0.5)
	_thumb = offset.limit_length(radius)
	direction = remap_stick(offset, radius)
	steering_changed.emit(direction, true)
	queue_redraw()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var handled := false
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled and pointer < 0 and not _mouse and owns_screen_point(event.position):
			pointer = event.index
			_steer(event.position)
			handled = true
		elif event.index == pointer and (not event.pressed or event.canceled):
			release()
			handled = true
	elif event is InputEventScreenDrag and event.index == pointer:
		_steer(event.position)
		handled = true
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and pointer < 0 and owns_screen_point(event.position):
			_mouse = true
			_steer(event.position)
			handled = true
		elif not event.pressed and _mouse:
			release()
			handled = true
	elif event is InputEventMouseMotion and _mouse:
		_steer(event.position)
		handled = true
	if handled:
		get_viewport().set_input_as_handled()

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.43
	draw_circle(center, radius, Color(0.025, 0.10, 0.12, 0.80))
	draw_arc(center, radius, 0, TAU, 64, Color(0.78, 0.66, 0.37, 0.85), 2.0, true)
	draw_arc(center, radius * 0.68, 0, TAU, 48, Color(0.65, 0.76, 0.68, 0.18), 1.0, true)
	for i in 4:
		var axis := Vector2.RIGHT.rotated(float(i) * PI * 0.5)
		draw_line(center + axis * radius * 0.76, center + axis * radius * 0.88, Color(0.85, 0.79, 0.57, 0.7), 3.0, true)
	draw_circle(center + _thumb, radius * 0.35, Color(0.20, 0.39, 0.37, 0.96))
	draw_arc(center + _thumb, radius * 0.35, 0, TAU, 40, Color(0.95, 0.79, 0.43) if pointer >= 0 or _mouse else Color(0.63, 0.67, 0.56), 2.0, true)
	draw_circle(center + _thumb, 5.0, Color(0.92, 0.85, 0.64))
