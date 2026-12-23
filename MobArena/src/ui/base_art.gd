extends SubViewportContainer
## The player's keep as a small 3D diorama. Every building grows with its level.

const Models := preload("res://src/units/model_library.gd")

var levels := {"logistics": 0, "defense": 0, "arsenal": 0}

func _init() -> void:
	custom_minimum_size = Vector2(0, 470)
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	add_child(vp)
	var world := Node3D.new()
	vp.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.74, 0.95)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.64, 0.85)
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 25.0
	world.add_child(sun)
	var camera := Camera3D.new()
	camera.fov = 34.0
	camera.position = Vector3(0, 6.2, 9.4)
	camera.rotation_degrees = Vector3(-30, 0, 0)
	world.add_child(camera)
	var land := PlaneMesh.new()
	land.size = Vector2(40, 30)
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color(0.42, 0.6, 0.22)
	grass.albedo_texture = load("res://assets/textures/grass.png")
	grass.uv1_scale = Vector3(8, 6, 1)
	var ground := MeshInstance3D.new()
	ground.mesh = land
	ground.material_override = grass
	world.add_child(ground)
	var lg: int = levels["logistics"]
	var df: int = levels["defense"]
	var ar: int = levels["arsenal"]
	_prop(world, "building_castle_red", Vector3(0, 0, -1.2), 0.85 + (lg + df + ar) * 0.006)
	_prop(world, "building_market_blue", Vector3(-2.5, 0, 0.3), 0.9 + lg * 0.022, 0.5)
	_prop(world, "building_blacksmith_blue", Vector3(2.5, 0, 0.3), 1.1 + ar * 0.028, -0.5)
	# Defence: towers appear and the wall closes as the level rises.
	for i in mini(1 + df / 3, 4):
		var side := -1.0 if i % 2 == 0 else 1.0
		_prop(world, "building_tower_A_blue", Vector3(side * (3.4 - (i / 2) * 1.5), 0, 2.1 - (i / 2) * 4.3), 0.9)
	for x: float in [-2.0, 2.0]:
		_prop(world, "wall_straight", Vector3(x, 0, 2.4), 0.55 + mini(df, 20) * 0.012)
	for i in mini(1 + lg / 2, 6):
		_prop(world, "crate_A_big" if i % 2 == 0 else "barrel", Vector3(-1.9 + i * 0.3, 0, 1.4), 2.6)
	for i in 14:
		var x := -7.0 + i * 1.08
		_prop(world, "trees_A_large" if i % 2 == 0 else "trees_B_large", Vector3(x, 0, -4.4 - (i % 3) * 0.5), 1.0)
	for x: float in [-6.0, -1.8, 3.0, 7.0]:
		_prop(world, "mountain_A_grass_trees", Vector3(x, -0.2, -8.0), 2.4, x)

func _prop(parent: Node3D, id: String, pos: Vector3, factor: float, yaw := 0.0) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = Models.prop(id)
	mi.material_override = Models.prop_material()
	mi.position = pos
	mi.scale = Vector3.ONE * factor
	mi.rotation.y = yaw
	parent.add_child(mi)
