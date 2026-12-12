extends Control
## Hardened naming screen: root never swallows taps, REAL default text (not a
## placeholder), visible rejection feedback, guaranteed 64px touch targets.

var _field: LineEdit
var _confirm: Button
var _hint: Label
var _busy := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.apply(self)
	_build()
	_field.text = GameState.player_name if GameState.player_name.strip_edges() != "" else "المالك"
	_field.grab_focus()
	print("NAME_KINGDOM_UI_READY")


func _build() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var box := UIKit.vbox(14)
	box.custom_minimum_size = Vector2(560, 0)
	center.add_child(box)
	box.add_child(UIKit.title(Loc.t("name_kingdom")))
	_hint = UIKit.label(Loc.t("name_kingdom_hint"), 16)
	box.add_child(_hint)
	_field = LineEdit.new()
	_field.custom_minimum_size = Vector2(0, 64)
	_field.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_field.max_length = 24
	_field.mouse_filter = Control.MOUSE_FILTER_STOP
	_field.text_submitted.connect(_on_submit)
	box.add_child(_field)
	_confirm = UIKit.gold_button(Loc.t("confirm"), 0)
	_confirm.custom_minimum_size = Vector2(0, 64)
	_confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm.pressed.connect(_on_confirm)
	box.add_child(_confirm)


func _on_submit(_t: String) -> void:
	_on_confirm()


func _on_confirm() -> void:
	if _busy:
		return
	var name := _field.text.strip_edges()
	if name == "":
		_reject("اكتب اسماً أولاً.")
		return
	_busy = true
	GameState.player_name = name
	GameState.kingdom_named = true
	GameState.intro_seen = true
	SaveSystem.save_game()
	AudioManager.play_click()
	var cs := get_tree().current_scene
	var path := str(cs.scene_file_path) if cs else ""
	if path.find("runtime_harness") >= 0 or path.find("test_") >= 0:
		return
	App.go_kingdom()


func _reject(msg: String) -> void:
	_hint.text = msg
	_hint.modulate = Color(1.0, 0.45, 0.4)
	var x := _field.position.x
	var tw := create_tween()
	tw.tween_property(_field, "position:x", x + 8, 0.05)
	tw.tween_property(_field, "position:x", x - 8, 0.05)
	tw.tween_property(_field, "position:x", x, 0.05)
