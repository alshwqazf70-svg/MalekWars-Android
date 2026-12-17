class_name NavBar
extends PanelContainer

signal tab_selected(id: String)


func _init() -> void:
	set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	offset_top = -92
	offset_bottom = 0
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	_rebuild()
	if UnlockManager:
		UnlockManager.unlocks_changed.connect(_rebuild)


func _rebuild() -> void:
	for c in get_children():
		remove_child(c)
		c.free()
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var hb := UIKit.hbox(6)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(hb)
	var tabs := [
		["kingdom", Loc.t("kingdom")],
		["world", Loc.t("world")],
		["army", Loc.t("army")],
		["heroes", Loc.t("heroes")],
		["campaign", Loc.t("campaign")],
		["research", Loc.t("research")],
	]
	for t in tabs:
		var id := str(t[0])
		var b := UIKit.icon_button(str(t[1]))
		b.custom_minimum_size = Vector2(88, 64)
		b.add_theme_font_size_override("font_size", 13)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if id != "kingdom" and UnlockManager and not UnlockManager.is_open(id):
			b.modulate = Color(1, 1, 1, 0.45)
		UIKit.bind_tap(b, _emit.bind(id))
		hb.add_child(b)


func _emit(id: String) -> void:
	AudioManager.play_click()
	tab_selected.emit(id)
