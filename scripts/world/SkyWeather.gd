class_name SkyWeather
extends Node

## One node per 3D scene: an eight-minute day cycle over four keys (dawn, noon,
## dusk, night) plus optional weather. Weather is chosen per stage through the
## battle cfg; the static multipliers are read by TerrainRules so rain shortens
## ranged fire and mud slows marching. All particle effects are CPUParticles3D:
## GPUParticles3D is not available on the GL Compatibility renderer.

const CLEAR := "clear"
const RAIN := "rain"
const SNOW := "snow"
const FOG := "fog"

const KEYS := [
	# dawn
	{"sky": Color(0.86, 0.62, 0.48), "horizon": Color(0.98, 0.80, 0.62), "sun": Color(1.0, 0.82, 0.62), "energy": 0.55, "elev": 16.0},
	# noon
	{"sky": Color(0.45, 0.62, 0.80), "horizon": Color(0.72, 0.82, 0.90), "sun": Color(1.0, 0.97, 0.90), "energy": 1.0, "elev": 52.0},
	# dusk
	{"sky": Color(0.52, 0.40, 0.46), "horizon": Color(0.95, 0.66, 0.46), "sun": Color(1.0, 0.72, 0.48), "energy": 0.50, "elev": 12.0},
	# night
	{"sky": Color(0.07, 0.10, 0.20), "horizon": Color(0.16, 0.20, 0.32), "sun": Color(0.55, 0.66, 0.95), "energy": 0.10, "elev": -16.0},
]

static var weather := CLEAR
# How dark the sky currently is: 0 at noon, 1 at deep night. Read by buildings so
# their windows light up at dusk without a second DirectionalLight (GLES3 keeps
# exactly one) and without any building polling the scene tree.
static var night_factor := 0.0



static func ranged_mul() -> float:
	if weather == RAIN:
		return 0.85
	if weather == SNOW:
		return 0.9
	return 1.0


static func move_mul() -> float:
	return 0.9 if weather == RAIN else 1.0


static func vision_mul() -> float:
	return 0.6 if weather == FOG else 1.0


static func set_weather(name: String) -> void:
	weather = name if name in [CLEAR, RAIN, SNOW, FOG] else CLEAR


@export var cycle_enabled := true
@export var cycle_seconds := 480.0
# 0 = dawn, 0.25 = noon, 0.5 = dusk, 0.75 = night. Starting at noon keeps the
# authored daylight level of every scene as the first frame the player sees.
@export var day_phase := 0.25

var _light: DirectionalLight3D
var _environment: Environment
var _sky: ProceduralSkyMaterial
var _base_energy := 0.8
var _base_fog := 0.004
var _particles: CPUParticles3D
var _particles_kind := ""
var _applied_weather := ""
var _bind_tries := 0


func _ready() -> void:
	_bind_scene()
	_apply_phase()
	_apply_weather()
	process_priority = -10


func _bind_scene() -> void:
	_light = null
	_environment = null
	_sky = null
	var scene := get_parent()
	if scene == null:
		return
	_light = _find_node(scene, "DirectionalLight3D") as DirectionalLight3D
	var env_node := _find_node(scene, "WorldEnvironment") as WorldEnvironment
	if env_node != null:
		_environment = env_node.environment
	if _light != null:
		_base_energy = _light.light_energy
	if _environment != null:
		_base_fog = _environment.fog_density
		if _environment.sky != null and _environment.sky.sky_material is ProceduralSkyMaterial:
			_sky = _environment.sky.sky_material


func _find_node(root: Node, type_name: String) -> Node:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node.is_class(type_name):
			return node
		for child in node.get_children():
			stack.append(child)
	return null


static func night_level() -> float:
	return night_factor


func _apply_phase() -> void:
	var phase := fposmod(day_phase, 1.0)
	# Phase 0.75 is midnight: a cosine centred there, sharpened so dusk (0.5) only
	# starts to glow instead of jumping straight to full brightness.
	night_factor = pow(clampf((cos(TAU * (phase - 0.75)) + 1.0) * 0.5, 0.0, 1.0), 2.5)
	var scaled := phase * float(KEYS.size())
	var index := int(floor(scaled)) % KEYS.size()
	var next := (index + 1) % KEYS.size()
	var t: float = scaled - floor(scaled)
	var a: Dictionary = KEYS[index]
	var b: Dictionary = KEYS[next]
	var horizon: Color = (a["horizon"] as Color).lerp(b["horizon"], t)
	if _sky != null:
		_sky.sky_top_color = (a["sky"] as Color).lerp(b["sky"], t)
		_sky.sky_horizon_color = horizon
	if _environment != null:
		_environment.fog_light_color = horizon
	if _light != null:
		var elev := lerpf(float(a["elev"]), float(b["elev"]), t)
		_light.rotation_degrees = Vector3(-elev, 38.0, 0.0)
		_light.light_color = (a["sun"] as Color).lerp(b["sun"], t)
		_light.light_energy = _base_energy * lerpf(float(a["energy"]), float(b["energy"]), t)


func _quality() -> String:
	# The autoload is not guaranteed in bare --script harnesses.
	var main := Engine.get_main_loop()
	if main is SceneTree:
		var gs := (main as SceneTree).root.get_node_or_null("GameState")
		if gs != null and gs.has_method("quality"):
			return str(gs.call("quality"))
	return "med"


func _apply_weather() -> void:
	_applied_weather = weather
	if _particles != null and _particles_kind != weather:
		_particles.queue_free()
		_particles = null
		_particles_kind = ""
	if _environment != null:
		match weather:
			FOG:
				_environment.fog_density = _base_fog * 3.0
			RAIN, SNOW:
				_environment.fog_density = _base_fog * 1.6
			_:
				_environment.fog_density = _base_fog
	if weather == RAIN or weather == SNOW:
		_spawn_particles(weather)


func _spawn_particles(kind: String) -> void:
	if _particles != null and _particles_kind == kind:
		return
	var quality := _quality()
	var p := CPUParticles3D.new()
	p.name = "weather_particles"
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	var flake := BoxMesh.new()
	if kind == RAIN:
		p.amount = 300 if quality == "low" else (600 if quality == "med" else 900)
		p.lifetime = 1.2
		p.gravity = Vector3(0.6, -16.0, 0.0)
		p.initial_velocity_min = 1.0
		p.initial_velocity_max = 2.0
		p.emission_box_extents = Vector3(26.0, 0.4, 26.0)
		flake.size = Vector3(0.02, 0.45, 0.02)
		p.color = Color(0.76, 0.84, 0.92, 0.55)
	else:
		p.amount = 220 if quality == "low" else (400 if quality == "med" else 600)
		p.lifetime = 4.0
		p.gravity = Vector3(0.35, -2.2, 0.2)
		p.initial_velocity_min = 0.2
		p.initial_velocity_max = 0.7
		p.emission_box_extents = Vector3(24.0, 0.5, 24.0)
		flake.size = Vector3(0.06, 0.06, 0.06)
		p.color = Color(0.94, 0.96, 1.0, 0.8)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = p.color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flake.material = mat
	p.mesh = flake
	p.material_override = mat
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.preprocess = 1.0
	p.emitting = true
	p.position = Vector3(0, 14, 0)
	add_child(p)
	_particles = p
	_particles_kind = kind


func _process(delta: float) -> void:
	# The kingdom rebuilds its environment when the settlement expands; re-bind
	# instead of writing into a released Environment resource.
	if _light == null or not is_instance_valid(_light) or _environment == null or not is_instance_valid(_environment):
		# Scenes that build their environment a frame later need a re-bind; a
		# scene with no environment at all must not spin on it forever.
		if _bind_tries < 120:
			_bind_tries += 1
			_bind_scene()
			_apply_phase()
			_apply_weather()
	if weather != _applied_weather:
		_apply_weather()
	if cycle_enabled and cycle_seconds > 0.0:
		day_phase = fposmod(day_phase + delta / cycle_seconds, 1.0)
		_apply_phase()
	if _particles != null:
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		if cam != null:
			# Emit above whatever the player is looking at; local_coords = false
			# keeps falling flakes in world space.
			_particles.global_position = cam.global_position + Vector3(0, 10.0, 0)
		else:
			var scene_root := get_parent() as Node3D
			_particles.global_position = scene_root.global_position + Vector3(0, 14, 0) if scene_root != null else Vector3(0, 14, 0)
