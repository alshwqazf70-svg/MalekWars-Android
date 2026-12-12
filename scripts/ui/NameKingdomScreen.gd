extends Control
## Hardened naming screen: decorative roots ignore taps, REAL default text (not a
## placeholder), visible rejection on empty, guaranteed 64px confirm target.

var _field: LineEdit
var _confirm: Button
var _hint: Label
var _busy := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Use a viewport-anchored CanvasLayer like the title screen. This keeps
	# the first-run form correctly positioned regardless of scene-root sizing.
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.apply(root)
	layer.add_child(root)

	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.11, 0.12, 1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)

	# Keep the first-run form inside the real device viewport (short landscape,
	# split-screen and small phones included) and make overflow scrollable.
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var panel_width := minf(560.0, maxf(240.0, viewport_size.x - 24.0))
	var panel_height := minf(440.0, maxf(180.0, viewport_size.y - 24.0))
	var panel := UIKit.panel()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -panel_width * 0.5
	panel.offset_right = panel_width * 0.5
	panel.offset_top = -panel_height * 0.5
	panel.offset_bottom = panel_height * 0.5
	root.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_child(scroll)
	var v := UIKit.vbox(12)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(v)
	v.add_child(UIKit.title(Loc.t("name_kingdom")))
	_hint = UIKit.label(Loc.t("name_kingdom_hint"), 15)
	v.add_child(_hint)
	_field = LineEdit.new()
	_field.text = GameState.player_name if GameState.player_name.strip_edges() != "" else "المالك"
	_field.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_field.max_length = 24
	_field.custom_minimum_size = Vector2(minf(420.0, panel_width - 44.0), 64.0)
	_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field.mouse_filter = Control.MOUSE_FILTER_STOP
	if Fonts.regular:
		_field.add_theme_font_override("font", Fonts.regular)
	_field.add_theme_font_size_override("font_size", 20)
	_field.text_submitted.connect(func(_t: String) -> void:
		_on_confirm()
	)
	v.add_child(_field)
	_confirm = UIKit.gold_button(Loc.t("confirm"))
	_confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm.custom_minimum_size.y = 64.0
	_confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	UIKit.bind_tap(_confirm, _on_confirm)
	v.add_child(_confirm)
	_field.grab_focus()
	print("NAME_KINGDOM_UI_READY")


func _on_confirm() -> void:
	if _busy:
		return
	var n := _field.text.strip_edges()
	if n == "":
		_reject("اكتب اسماً أولاً.")
		return
	_busy = true
	GameState.player_name = n
	GameState.kingdom_named = true
	SaveSystem.save_game()
	AudioManager.play_click()
	var cs := get_tree().current_scene
	var path := str(cs.scene_file_path) if cs else ""
	if path.find("runtime_harness") >= 0 or path.find("test_") >= 0:
		return
	App.go_title()


func _reject(msg: String) -> void:
	_hint.text = msg
	_hint.modulate = Color(1.0, 0.45, 0.4)
	var x := _field.position.x
	var tw := create_tween()
	tw.tween_property(_field, "position:x", x + 8, 0.05)
	tw.tween_property(_field, "position:x", x - 8, 0.05)
	tw.tween_property(_field, "position:x", x, 0.05)
