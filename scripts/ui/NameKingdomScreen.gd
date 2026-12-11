extends Control

var edit: LineEdit


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	UIKit.apply(self)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.11, 0.12, 1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var v := UIKit.vbox(12)
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.offset_left = -260
	v.offset_right = 260
	v.offset_top = -200
	v.offset_bottom = 220
	add_child(v)
	v.add_child(UIKit.title(Loc.t("name_kingdom")))
	v.add_child(UIKit.label(Loc.t("name_kingdom_hint"), 15))
	edit = LineEdit.new()
	edit.placeholder_text = Loc.t("kingdom_placeholder")
	edit.text = GameState.player_name
	edit.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	edit.custom_minimum_size = Vector2(420, 52)
	if Fonts.regular:
		edit.add_theme_font_override("font", Fonts.regular)
	edit.add_theme_font_size_override("font_size", 20)
	v.add_child(edit)
	var ok := UIKit.gold_button(Loc.t("confirm"))
	ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
