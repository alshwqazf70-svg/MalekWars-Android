extends Control

var edit: LineEdit


func _ready() -> void:
	# Use a viewport-anchored CanvasLayer like the title screen. This keeps
	# the first-run form correctly positioned regardless of scene-root sizing.
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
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
	panel.add_child(scroll)
	var v := UIKit.vbox(12)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	v.add_child(UIKit.title(Loc.t("name_kingdom")))
	v.add_child(UIKit.label(Loc.t("name_kingdom_hint"), 15))
	edit = LineEdit.new()
	edit.placeholder_text = Loc.t("kingdom_placeholder")
	edit.text = GameState.player_name
	edit.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	edit.custom_minimum_size = Vector2(minf(420.0, panel_width - 44.0), 56.0)
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if Fonts.regular:
		edit.add_theme_font_override("font", Fonts.regular)
	edit.add_theme_font_size_override("font_size", 20)
	v.add_child(edit)
	var ok := UIKit.gold_button(Loc.t("confirm"))
	ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok.custom_minimum_size.y = UIKit.TOUCH_MIN
	UIKit.bind_tap(ok, _confirm)
	v.add_child(ok)
	print("NAME_KINGDOM_UI_READY")


func _confirm() -> void:
	AudioManager.play_click()
	var n := edit.text.strip_edges()
	if n.length() < 2:
		n = "مملكة المالك"
	GameState.player_name = n
	GameState.kingdom_named = true
	SaveSystem.save_game()
	App.go_title()
