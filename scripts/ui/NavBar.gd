class_name NavBar
extends PanelContainer

signal tab_selected(id: String)


func _init() -> void:
	set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	offset_top = -78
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
	var hb := UIKit.hbox(6)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(hb)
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
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if id != "kingdom" and UnlockManager and not UnlockManager.is_open(id):
			b.modulate = Color(1, 1, 1, 0.45)
		UIKit.bind_tap(b, _emit.bind(id))
		hb.add_child(b)


func _emit(id: String) -> void:
	AudioManager.play_click()
	tab_selected.emit(id)
