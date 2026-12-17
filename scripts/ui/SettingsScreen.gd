extends Control

var panel: PanelContainer
var body: VBoxContainer
var music_button: Button
var sfx_button: Button
var quality_button: Button
var fps_button: Button
var status_label: Label
var music_volume: HSlider
var sfx_volume: HSlider
var music_volume_label: Label
var sfx_volume_label: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	UIKit.apply(self)
	_build()


func _build() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.025, 0.055, 0.06, 0.94)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	panel = UIKit.panel()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	var viewport_size := get_viewport_rect().size
	var w := minf(560.0, viewport_size.x - 28.0)
	var h := minf(620.0, viewport_size.y - 28.0)
	panel.offset_left = -w * 0.5
	panel.offset_right = w * 0.5
	panel.offset_top = -h * 0.5
	panel.offset_bottom = h * 0.5
	add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	body = UIKit.vbox(12)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	body.add_child(UIKit.title(Loc.t("settings")))
	body.add_child(UIKit.label(Loc.t("settings_hint"), 15, UIKit.CREAM, true))
	music_button = _make_setting_button()
	music_button.pressed.connect(_toggle_music)
	body.add_child(music_button)
	sfx_button = _make_setting_button()
	sfx_button.pressed.connect(_toggle_sfx)
	body.add_child(sfx_button)
	quality_button = _make_setting_button()
	quality_button.pressed.connect(_cycle_quality)
	body.add_child(quality_button)
	fps_button = _make_setting_button()
	fps_button.pressed.connect(_toggle_fps)
	body.add_child(fps_button)
	music_volume_label = UIKit.label("", 15, UIKit.CREAM)
	body.add_child(music_volume_label)
	music_volume = HSlider.new()
	music_volume.min_value = 0.0
	music_volume.max_value = 100.0
	music_volume.step = 5.0
	music_volume.custom_minimum_size.y = 38
	music_volume.value = float(GameState.settings.get("music_volume", 65.0))
	music_volume.value_changed.connect(_on_music_volume_changed)
	body.add_child(music_volume)
	sfx_volume_label = UIKit.label("", 15, UIKit.CREAM)
	body.add_child(sfx_volume_label)
	sfx_volume = HSlider.new()
	sfx_volume.min_value = 0.0
	sfx_volume.max_value = 100.0
	sfx_volume.step = 5.0
	sfx_volume.custom_minimum_size.y = 38
	sfx_volume.value = float(GameState.settings.get("sfx_volume", 75.0))
	sfx_volume.value_changed.connect(_on_sfx_volume_changed)
	body.add_child(sfx_volume)
	status_label = UIKit.label("", 14, UIKit.GOLD, true)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(status_label)
	var save := UIKit.gold_button(Loc.t("save_settings"))
	UIKit.bind_tap(save, _save_settings)
	body.add_child(save)
	var back := UIKit.gold_button(Loc.t("back"))
	UIKit.bind_tap(back, _back)
	body.add_child(back)
	_refresh()


func _make_setting_button() -> Button:
	var b := UIKit.gold_button("", 220)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 60
	b.add_theme_font_size_override("font_size", 17)
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.text_direction = Control.TEXT_DIRECTION_AUTO
	return b


func _refresh() -> void:
	music_button.text = "%s: %s" % [Loc.t("music"), Loc.t("on") if bool(GameState.settings.get("music", true)) else Loc.t("off")]
	sfx_button.text = "%s: %s" % [Loc.t("sfx"), Loc.t("on") if bool(GameState.settings.get("sfx", true)) else Loc.t("off")]
	var q := str(GameState.settings.get("quality", "med"))
	var q_label := Loc.t("quality_med")
	if q == "low":
		q_label = Loc.t("quality_low")
	elif q == "high":
		q_label = Loc.t("quality_high")
	quality_button.text = "%s: %s" % [Loc.t("quality"), q_label]
	fps_button.text = "%s: %s" % [Loc.t("show_fps"), Loc.t("on") if bool(GameState.settings.get("show_fps", false)) else Loc.t("off")]
	music_volume_label.text = "%s: %d%%" % [Loc.t("music_volume"), int(music_volume.value)]
	sfx_volume_label.text = "%s: %d%%" % [Loc.t("sfx_volume"), int(sfx_volume.value)]


func _toggle_music() -> void:
	GameState.settings["music"] = not bool(GameState.settings.get("music", true))
	AudioManager.apply_music()
	AudioManager.play_click()
	_refresh()


func _toggle_sfx() -> void:
	GameState.settings["sfx"] = not bool(GameState.settings.get("sfx", true))
	_refresh()
	AudioManager.play_click()


func _cycle_quality() -> void:
	var q := str(GameState.settings.get("quality", "med"))
	GameState.settings["quality"] = "med" if q == "low" else ("high" if q == "med" else "low")
	App._apply_quality()
	AudioManager.play_click()
	_refresh()


func _toggle_fps() -> void:
	GameState.settings["show_fps"] = not bool(GameState.settings.get("show_fps", false))
	var meter := App.overlay.get_node_or_null("PerformanceMeter") if is_instance_valid(App.overlay) else null
	if meter is Control:
		meter.visible = bool(GameState.settings["show_fps"])
	AudioManager.play_click()
	_refresh()


func _on_music_volume_changed(value: float) -> void:
	GameState.settings["music_volume"] = value
	AudioManager.apply_music_volume()
	music_volume_label.text = "%s: %d%%" % [Loc.t("music_volume"), int(value)]


func _on_sfx_volume_changed(value: float) -> void:
	GameState.settings["sfx_volume"] = value
	sfx_volume_label.text = "%s: %d%%" % [Loc.t("sfx_volume"), int(value)]


func _save_settings() -> void:
	SaveSystem.save_game()
	status_label.text = Loc.t("save_ok")
	AudioManager.play_click()


func _back() -> void:
	AudioManager.play_click()
	App.go_settings_back()
