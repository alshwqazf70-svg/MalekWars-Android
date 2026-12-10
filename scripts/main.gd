extends Node3D

# Malek Wars - first playable single-player prototype.
# The scene is assembled from primitive meshes so no external assets are required.

const PLAYER_COLOR := Color(0.12, 0.48, 0.95)
const ENEMY_COLOR := Color(0.88, 0.16, 0.12)
const GROUND_COLOR := Color(0.24, 0.39, 0.23)
const MOVE_SPEED := 5.0

var player_units: Array[Node3D] = []
var enemy_units: Array[Node3D] = []
var move_target := Vector3(-7, 0, 0)
var status_label: Label
var selected_marker: MeshInstance3D

func _ready() -> void:
	_build_world()
	_build_camera()
	_build_lighting()
	_build_hud()
	_spawn_army(PLAYER_COLOR, Vector3(-7, 0, 0), player_units, 8)
	_spawn_army(ENEMY_COLOR, Vector3(7, 0, 0), enemy_units, 8)
	_update_status()

func _build_world() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 20)
	ground.mesh = plane
	ground.position.y = -0.12
	var mat := StandardMaterial3D.new()
	mat.albedo_color = GROUND_COLOR
	mat.roughness = 1.0
	ground.material_override = mat
	add_child(ground)
	_add_box(Vector3(0, 0.0, -10), Vector3(30, 0.25, 0.25), Color(0.36, 0.31, 0.22))
	_add_box(Vector3(0, 0.0, 10), Vector3(30, 0.25, 0.25), Color(0.36, 0.31, 0.22))
	_add_box(Vector3(-15, 0.0, 0), Vector3(0.25, 0.25, 20), Color(0.36, 0.31, 0.22))
	_add_box(Vector3(15, 0.0, 0), Vector3(0.25, 0.25, 20), Color(0.36, 0.31, 0.22))
	# Central capture point.
	_add_box(Vector3(0, 0.03, 0), Vector3(3.2, 0.12, 3.2), Color(0.72, 0.62, 0.25))
	var flag := _add_box(Vector3(0, 1.3, 0), Vector3(0.12, 2.6, 0.12), Color(0.82, 0.82, 0.76))
	_add_box(Vector3(0.65, 2.15, 0), Vector3(1.25, 0.65, 0.08), Color(0.9, 0.75, 0.16))

func _build_camera() -> void:
	var camera := Camera3D.new()
	camera.position = Vector3(0, 23, 19)
	camera.rotation_degrees = Vector3(-48, 0, 0)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 27
	camera.current = true
	add_child(camera)

func _build_lighting() -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -25, 0)
	light.light_energy = 1.25
	add_child(light)
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.72, 0.78, 0.85)
	environment.ambient_light_energy = 0.55
	env.environment = environment
	add_child(env)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(18, 16)
	panel.custom_minimum_size = Vector2(290, 74)
	layer.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var title := Label.new()
	title.text = "MALEK WARS  •  SINGLE PLAYER"
	title.add_theme_font_size_override("font_size", 18)
	column.add_child(title)
	status_label = Label.new()
	column.add_child(status_label)
	var help := Label.new()
	help.text = "Tap the ground to move your blue squad"
	help.position = Vector2(18, 98)
	layer.add_child(help)

func _spawn_army(color: Color, center: Vector3, destination: Array[Node3D], count: int) -> void:
	for i in range(count):
		var soldier := Node3D.new()
		soldier.position = center + Vector3((i % 4) * 0.8 - 1.2, 0, floori(float(i) / 4.0) * 0.9 - 0.45)
		add_child(soldier)
		var body := MeshInstance3D.new()
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.24
		capsule.height = 0.9
		body.mesh = capsule
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.8
		body.material_override = material
		soldier.add_child(body)
		var head := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.2
		sphere.height = 0.4
		head.mesh = sphere
		head.position.y = 0.53
		var skin := StandardMaterial3D.new()
		skin.albedo_color = Color(0.86, 0.68, 0.52)
		head.material_override = skin
		soldier.add_child(head)
		destination.append(soldier)

func _add_box(pos: Vector3, dimensions: Vector3, color: Color) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = dimensions
	mesh_instance.mesh = box
	mesh_instance.position = pos
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	mesh_instance.material_override = material
	add_child(mesh_instance)
	return mesh_instance

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		_issue_move_order(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_issue_move_order(event.position)

func _issue_move_order(screen_position: Vector2) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var origin := camera.project_ray_origin(screen_position)
	var direction := camera.project_ray_normal(screen_position)
	if absf(direction.y) < 0.001:
		return
	var distance := -origin.y / direction.y
	if distance < 0:
		return
	var point := origin + direction * distance
	move_target = Vector3(clampf(point.x, -13.5, 13.5), 0, clampf(point.z, -8.5, 8.5))
	_update_status()

func _process(delta: float) -> void:
	for i in range(player_units.size()):
		var unit := player_units[i]
		var formation_offset := Vector3((i % 4) * 0.65 - 0.98, 0, floori(float(i) / 4.0) * 0.7 - 0.35)
		var destination := move_target + formation_offset
		unit.position = unit.position.move_toward(destination, MOVE_SPEED * delta)
		if unit.position.distance_to(destination) > 0.15:
			unit.look_at(Vector3(destination.x, unit.position.y, destination.z), Vector3.UP)
	for enemy in enemy_units:
		if player_units.is_empty():
			continue
		var nearest := player_units[0]
		for ally in player_units:
			if enemy.position.distance_squared_to(ally.position) < enemy.position.distance_squared_to(nearest.position):
				nearest = ally
		if enemy.position.distance_to(nearest.position) > 1.5:
			enemy.position = enemy.position.move_toward(nearest.position, 1.6 * delta)
			enemy.look_at(Vector3(nearest.position.x, enemy.position.y, nearest.position.z), Vector3.UP)

func _update_status() -> void:
	if status_label:
		status_label.text = "Your squad: %d   |   Enemy squad: %d" % [player_units.size(), enemy_units.size()]
