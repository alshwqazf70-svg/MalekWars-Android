extends Node3D

var yaw := 0.55
var pitch := 0.62
var dist := 14.0
var focus := Vector3(0, 1.2, 0)
var cam: Camera3D
var stage: Node3D
var label: Label
var compare := false
var entries: Array = []
var index := 0
var dragging := false
var last_pinch := 0.0


func _ready() -> void:
	MeshFactory.set_quality(GameState.quality() if GameState else "med")
	_build_world()
	_build_hud()
	_fill_entries()
	_show(0)


func _build_world() -> void:
	var world := Node3D.new()
	add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-42, 35, 0)
	light.light_energy = 1.15
	light.shadow_enabled = GameState.quality() != "low" if GameState else false
	add_child(light)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-4, 5, 6)
	fill.light_energy = 0.7
	fill.omni_range = 28
	add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, -140, 0)
	rim.light_energy = 0.55
	rim.light_color = Color(0.75, 0.85, 1.0)
	add_child(rim)
	var ground := MeshFactory.make_ground(Vector2(40, 40), Color(0.22, 0.32, 0.20))
	world.add_child(ground)
	stage = Node3D.new()
	stage.name = "stage"
	world.add_child(stage)
	cam = Camera3D.new()
	cam.fov = 42
	add_child(cam)
	_orbit()


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.apply(root)
	layer.add_child(root)
	label = UIKit.title("")
	label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	label.offset_top = 12
	label.offset_bottom = 64
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(label)
	var hint := UIKit.label(Loc.t("gallery_hint"), 14, UIKit.GOLD)
	hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_top = -52
	hint.offset_bottom = -24
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(hint)
	var top := UIKit.hbox(8)
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 10
	top.offset_right = -10
	top.offset_top = 70
	top.offset_bottom = 128
	top.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(top)
	var back := UIKit.gold_button(Loc.t("back"), 100)
	UIKit.bind_tap(back, func() -> void:
		AudioManager.play_click()
		App.go_title()
	)
	top.add_child(back)
	var prev := UIKit.gold_button("‹", 56)
	prev.pressed.connect(func() -> void:
		_show(index - 1)
	)
	top.add_child(prev)
	var nxt := UIKit.gold_button("›", 56)
	nxt.pressed.connect(func() -> void:
		_show(index + 1)
	)
	top.add_child(nxt)
	var cmp := UIKit.gold_button(Loc.t("compare"), 140)
	cmp.pressed.connect(func() -> void:
		compare = not compare
		_show(index)
	)
	top.add_child(cmp)
	var views := UIKit.hbox(6)
	views.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	views.offset_left = 12
	views.offset_right = -12
	views.offset_top = -130
	views.offset_bottom = -70
	views.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(views)
	_view_btn(views, Loc.t("view_front"), 0.0, 0.45)
	_view_btn(views, Loc.t("view_side"), 1.57, 0.45)
	_view_btn(views, Loc.t("view_back"), 3.14, 0.45)
	_view_btn(views, Loc.t("view_top"), 0.6, 1.2)
	_view_btn(views, "¾", 0.70, 0.42)


func _view_btn(parent: Control, text: String, y: float, p: float) -> void:
	var b := UIKit.gold_button(text, 62)
	b.pressed.connect(func() -> void:
		yaw = y
		pitch = p
		_orbit()
	)
	parent.add_child(b)


func _fill_entries() -> void:
	entries = [
		{"id": "castle", "title": Loc.building_name("castle"), "kind": "building", "level": 6},
		{"id": "barracks", "title": Loc.building_name("barracks"), "kind": "building", "level": 4},
		{"id": "farm", "title": Loc.building_name("farm"), "kind": "building", "level": 3},
		{"id": "lumber", "title": Loc.building_name("lumber"), "kind": "building", "level": 3},
		{"id": "quarry", "title": Loc.building_name("quarry"), "kind": "building", "level": 3},
		{"id": "warehouse", "title": Loc.building_name("warehouse"), "kind": "building", "level": 4},
		{"id": "workshop", "title": Loc.building_name("workshop"), "kind": "building", "level": 4},
		{"id": "academy", "title": Loc.building_name("academy"), "kind": "building", "level": 4},
		{"id": "hospital", "title": Loc.building_name("hospital"), "kind": "building", "level": 3},
		{"id": "watchtower", "title": Loc.building_name("watchtower"), "kind": "building", "level": 4},
		{"id": "walls", "title": Loc.building_name("walls"), "kind": "building", "level": 3},
		{"id": "swordsman", "title": Loc.unit_name("swordsman"), "kind": "unit"},
		{"id": "spearman", "title": Loc.unit_name("spearman"), "kind": "unit"},
		{"id": "shield", "title": Loc.unit_name("shieldguard"), "kind": "unit"},
		{"id": "archer", "title": Loc.unit_name("archer"), "kind": "unit"},
		{"id": "crossbow", "title": Loc.unit_name("crossbow"), "kind": "unit"},
		{"id": "knight", "title": Loc.unit_name("knight"), "kind": "unit"},
		{"id": "rider", "title": Loc.unit_name("rider"), "kind": "unit"},
		{"id": "mage", "title": Loc.unit_name("mage"), "kind": "unit"},
		{"id": "hero_malik", "title": Loc.hero_name("malik"), "kind": "unit"},
		{"id": "hero_layla", "title": Loc.hero_name("layla"), "kind": "unit"},
		{"id": "hero_faris", "title": Loc.hero_name("faris"), "kind": "unit"},
		{"id": "hero_zahra", "title": Loc.hero_name("zahra"), "kind": "unit"},
		{"id": "hero_wardun", "title": Loc.hero_name("wardun"), "kind": "unit"},
		{"id": "hero_rami", "title": Loc.hero_name("rami"), "kind": "unit"},
		{"id": "wolf", "title": Loc.unit_name("wolf"), "kind": "unit"},
		{"id": "spider", "title": Loc.unit_name("spider"), "kind": "unit"},
		{"id": "giant", "title": Loc.unit_name("giant"), "kind": "unit"},
		{"id": "dragon", "title": Loc.unit_name("dragon"), "kind": "unit"},
		{"id": "catapult", "title": Loc.unit_name("catapult"), "kind": "unit"},
		{"id": "ballista", "title": "باليستا", "kind": "unit"},
		{"id": "ram", "title": "كبش الحصار", "kind": "unit"},
		{"id": "trebuchet", "title": "منجنيق ثقيل", "kind": "unit"},
	]


func _show(i: int) -> void:
	if entries.is_empty():
		return
	index = posmod(i, entries.size())
	for c in stage.get_children():
		c.queue_free()
	var e: Dictionary = entries[index]
	var file_hint := ""
	if e["kind"] == "unit":
		file_hint = "  ·  malek/%s.glb" % str(e["id"])
	label.text = "%s  (%d/%d)%s" % [e["title"], index + 1, entries.size(), file_hint]
	AudioManager.play_click()
	if e["kind"] == "building":
		var b := MeshFactory.make_building(str(e["id"]), int(e.get("level", 3)))
		stage.add_child(b)
		dist = 16.0 if str(e["id"]) == "castle" else 10.0
		focus = Vector3(0, 1.6, 0)
	else:
		var vis := str(e["id"])
		var n := MeshFactory.make_unit(vis, 0, vis.begins_with("hero"))
		stage.add_child(n)
		if n.has_meta("malek_source") and str(n.get_meta("malek_source")) == "fallback":
			label.text += "  — احتياطي إجرائي"
		if compare and vis not in ["catapult", "ballista", "ram", "trebuchet", "wolf", "spider", "giant", "dragon"]:
			var old := MeshFactory.make_humanoid(vis, MeshFactory.PLAYER, 1.0, vis.begins_with("hero"))
			old.position = Vector3(-1.6, 0, 0)
			stage.add_child(old)
			n.position = Vector3(1.6, 0, 0)
		var ap := ModelLibrary.find_anim(n)
		if ap and (ap.has_animation("idle") or ap.has_animation("malek/idle")):
			ap.play("idle" if ap.has_animation("idle") else "malek/idle")
		dist = 6.5
		focus = Vector3(0, 1.1, 0)
	_orbit()


func _orbit() -> void:
	pitch = clampf(pitch, 0.12, 1.35)
	dist = clampf(dist, 3.5, 28.0)
	cam.position = focus + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.look_at(focus, Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag:
		yaw -= event.relative.x * 0.008
		pitch += event.relative.y * 0.008
		_orbit()
	elif event is InputEventMouseMotion and dragging:
		yaw -= event.relative.x * 0.008
		pitch += event.relative.y * 0.008
		_orbit()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			dist *= 0.9
			_orbit()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dist *= 1.1
			_orbit()
	elif event is InputEventMagnifyGesture:
		dist /= maxf(0.4, event.factor)
		_orbit()
