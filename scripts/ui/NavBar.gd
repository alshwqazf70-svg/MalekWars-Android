class_name NavBar
extends PanelContainer

signal tab_selected(id: String)


func _init() -> void:
	set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	offset_top = -78
	offset_bottom = 0
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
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
		var b := UIKit.icon_button(str(t[1]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var id := str(t[0])
		b.pressed.connect(func():
			AudioManager.play_click()
			tab_selected.emit(id)
		)
		hb.add_child(b)
