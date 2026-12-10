extends Node


func _ready() -> void:
	App.setup()
	SaveSystem.load_game()
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	UIKit.apply(root)
	layer.add_child(root)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.12, 0.12)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var v := UIKit.vbox(12)
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.offset_left = -200
	v.offset_right = 200
	v.offset_top = -80
	v.offset_bottom = 80
	root.add_child(v)
	v.add_child(UIKit.title(Loc.t("app_title")))
	v.add_child(UIKit.label(Loc.t("subtitle"), 16))
	await get_tree().create_timer(0.55).timeout
	App.go_title()
