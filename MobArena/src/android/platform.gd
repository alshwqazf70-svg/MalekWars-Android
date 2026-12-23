extends Node
## Android integration: haptics, back button, app pause/resume.

signal back_pressed
signal suspended
signal resumed

var haptics_on := true
var _last_buzz := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.has_feature("mobile"):
		DisplayServer.screen_set_keep_on(true)
		Engine.max_fps = 60

func vibrate(ms: int) -> void:
	if not haptics_on or not OS.has_feature("mobile"):
		return
	var now := Time.get_ticks_msec()
	if now - _last_buzz < 90:
		return
	_last_buzz = now
	Input.vibrate_handheld(ms)

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			back_pressed.emit()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			suspended.emit()
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			resumed.emit()

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		back_pressed.emit()
