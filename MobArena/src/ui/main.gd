extends Node
## App root: owns the current screen, the running battle and navigation.

const UIKit := preload("res://src/ui/ui_kit.gd")
const Screens := preload("res://src/ui/screens.gd")
const MetaScreens := preload("res://src/ui/meta_screens.gd")
const Hud := preload("res://src/ui/hud.gd")
const Battle := preload("res://src/gameplay/battle_controller.gd")
const LevelData := preload("res://src/levels/level_data.gd")

var _layer: CanvasLayer
var _ui: Control
var _battle: Node3D
var _hud: Control
var _popup: Control
var _screen := ""
var _level_id := 1

func _ready() -> void:
	_layer = CanvasLayer.new()
	add_child(_layer)
	_ui = Control.new()
	_ui.theme = UIKit.theme()
	UIKit.full(_ui)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_ui)
	Platform.back_pressed.connect(_on_back)
	Platform.suspended.connect(_on_suspended)
	Platform.resumed.connect(_on_resumed)
	_apply_settings()
	Profile.changed.connect(_apply_settings)
	goto("menu")

func _apply_settings() -> void:
	Audio.apply_settings(Profile.setting("music"), Profile.setting("sfx"))
	Platform.haptics_on = Profile.setting("haptics")
	_ui.layout_direction = Control.LAYOUT_DIRECTION_RTL if Loc.is_rtl() else Control.LAYOUT_DIRECTION_LTR

## Navigation entry point. Deferred so buttons can safely free their screen.
func goto(screen: String, arg = null) -> void:
	_show.call_deferred(screen, arg)

func _show(screen: String, arg) -> void:
	_close_popup()
	if screen == "battle":
		_start_battle(int(arg))
		return
	if screen != "endless" and screen != "raid":
		Audio.music("menu")
	if screen == "endless":
		_start_battle(0)
		return
	if screen == "raid":
		_start_battle(-1)
		return
	if screen == "open_pack":
		var results := Profile.open_pack(str(arg))
		_show("armory", "packs")
		if not results.is_empty():
			Audio.play("champion", 1.2)
			_popup = MetaScreens.reveal(results, func(): goto("armory", "packs"))
			_ui.add_child(_popup)
		return
	# The main menu keeps the last battlefield as a live backdrop.
	if screen == "menu":
		if _battle == null or _screen == "battle":
			_make_battle(Profile.next_level())
	else:
		_end_battle()
	_clear_screen()
	_screen = screen
	if screen == "menu" and _battle:
		_battle.showcase()
	var nav := Callable(self, "goto")
	var view: Control
	match screen:
		"levels":
			view = Screens.levels(nav)
		"base":
			view = Screens.base(nav)
		"armory":
			view = Screens.armory(nav, arg)
		"missions":
			view = Screens.missions(nav)
		"settings":
			view = Screens.settings(nav)
		_:
			view = Screens.menu(nav)
	_ui.add_child(view)
	print("SURGE_SCREEN: ", screen)

func _clear_screen() -> void:
	for c in _ui.get_children():
		_ui.remove_child(c)
		c.queue_free()
	_hud = null

func _end_battle() -> void:
	if _battle:
		remove_child(_battle)
		_battle.queue_free()
		_battle = null

func _make_battle(id: int) -> void:
	_end_battle()
	var level: Dictionary
	if id == -2:
		level = LevelData.daily(Profile.day_number())
	elif id == -3:
		level = LevelData.weekly(Profile.week_number())
	elif id < 0:
		level = LevelData.raid(int(Profile.data["raids"]))
	elif id == 0:
		level = LevelData.endless()
	else:
		# First play is the authored stage; every replay after that is the
		# seeded remix numbered by how often the stage has been finished.
		level = LevelData.variant(LevelData.load_level(id), Profile.variant_attempt(id))
	if Profile.is_heroic() and id != 0:
		level = LevelData.heroic(level)
	_battle = Battle.new()
	add_child(_battle)
	_battle.setup(level)
	_battle.set_process_unhandled_input(false)
	_battle.set_physics_process(false)

func _start_battle(id: int) -> void:
	_level_id = clampi(id, -3, LevelData.count())
	_clear_screen()
	_screen = "battle"
	_make_battle(_level_id)
	Audio.music("boss" if _battle.sim.boss_index >= 0 else "battle")
	_battle.set_process_unhandled_input(true)
	_battle.set_physics_process(true)
	_battle.finished.connect(_on_finished)
	_hud = Hud.new()
	_ui.add_child(_hud)
	_hud.setup(_battle)
	_hud.pause_requested.connect(_pause)
	print("SURGE_BATTLE_START: ", _level_id)

func _on_finished(result: String, stars: int, stats: Dictionary, score: int) -> void:
	var level: Dictionary = _battle.level
	var reward := Profile.record_battle(level, result, stars, stats, score)
	var hp: float = _battle.sim.player_hp / _battle.sim.player_max_hp
	_battle.release()
	_hud.visible = false
	_popup = Screens.result(level, result == "win", stars, reward, stats, score, hp, Callable(self, "goto"))
	_ui.add_child(_popup)
	print("SURGE_BATTLE_END: ", result, " reward=", reward)

func _pause() -> void:
	if _screen != "battle" or _popup or _battle == null or _battle.sim.result != "":
		return
	_battle.set_paused(true)
	_popup = Screens.pause_menu(_resume,
		func(): goto("raid" if _level_id < 0 else ("endless" if _level_id == 0 else "battle"), _level_id),
		func(): goto("menu"))
	_ui.add_child(_popup)

func _resume() -> void:
	_close_popup()
	if _battle:
		_battle.set_paused(false)

func _close_popup() -> void:
	if _popup:
		_popup.queue_free()
		_popup = null

func _on_back() -> void:
	match _screen:
		"battle":
			if _battle and _battle.sim.result != "":
				goto("menu")
			elif _popup:
				_resume()
			else:
				_pause()
		"menu":
			Profile.save()
			get_tree().quit()
		_:
			goto("menu")

func _on_suspended() -> void:
	_pause()
	Profile.save()
	Audio.set_suspended(true)

func _on_resumed() -> void:
	Audio.set_suspended(false)
