class_name MatchStage
extends RefCounted
## Builds the light, the camera and the ground of a match for the current theme.

const CAM_PITCH := 65.0
const GROUND_SHADER := preload("res://scripts/world/ground.gdshader")

var game: Game


func _init(match_game: Game) -> void:
	game = match_game


func apply_graphics() -> void:
	var p := GraphicsQuality.preset(GameState.graphics)
	if is_instance_valid(game.sun):
		game.sun.shadow_enabled = p["shadows"]
	if game.ground_mat != null:
		game.ground_mat.set_shader_parameter("simple_ground", p["simple_ground"])


func build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("9ad1f5")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	game.world_env = env
	game.add_child(we)

	game.sun = DirectionalLight3D.new()
	game.sun.rotation_degrees = Vector3(-55, -35, 0)
	game.sun.shadow_enabled = true
	game.sun.shadow_normal_bias = 1.5
	game.sun.shadow_blur = 1.5
	game.sun.directional_shadow_max_distance = 90.0
	game.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	game.add_child(game.sun)

	if game._theme() == GameState.MapTheme.NIGHT:
		# Night is a cheap palette swap: darker sky colour and a dim moon.
		# No sky gradient, no fog, no shader extras — those lagged phones.
		env.background_color = Color("0d1024")
		env.ambient_light_color = Color(0.32, 0.36, 0.52)
		env.ambient_light_energy = 0.5
		game.sun.light_color = Color(0.58, 0.68, 1.0)
		game.sun.light_energy = 0.55
	elif game._theme() == GameState.MapTheme.MEXICO:
		# Hollywood-Mexico light: a sandy haze in the sky, a golden low sun and
		# warm bounce. Colours only — no fog, no sky shader (see night above).
		env.background_color = Color("e9d3ab")
		env.ambient_light_color = Color(1.0, 0.88, 0.72)
		env.ambient_light_energy = 0.55
		game.sun.light_color = Color("ffd79a")
		game.sun.light_energy = 1.15
		game.sun.rotation_degrees = Vector3(-48, -28, 0)
	elif game._theme() == GameState.MapTheme.WINTER:
		# Pale blue overcast: cool sky, cool bounce, a slightly weaker sun.
		env.background_color = Color("cfdfee")
		env.ambient_light_color = Color(0.82, 0.9, 1.0)
		env.ambient_light_energy = 0.6
		game.sun.light_color = Color(0.92, 0.96, 1.0)
		game.sun.light_energy = 0.95
	elif game._theme() == GameState.MapTheme.RAILWAY:
		# Hazy late afternoon over the yards: a low, warm sun.
		env.background_color = Color("c8d3d8")
		env.ambient_light_color = Color(0.84, 0.84, 0.88)
		env.ambient_light_energy = 0.5
		game.sun.light_color = Color(1.0, 0.91, 0.79)
		game.sun.light_energy = 1.05
		game.sun.rotation_degrees = Vector3(-50, -42, 0)
	elif game._theme() == GameState.MapTheme.PORT:
		# Clear sea morning: cool sky, a bright, slightly white sun.
		env.background_color = Color("a9cfe4")
		env.ambient_light_color = Color(0.78, 0.86, 0.95)
		env.ambient_light_energy = 0.5
		game.sun.light_color = Color(1.0, 0.96, 0.9)
		game.sun.light_energy = 1.05
		game.sun.rotation_degrees = Vector3(-52, -55, 0)
	elif game._theme() == GameState.MapTheme.AIRPORT:
		# A clear flying day: high blue sky, crisp white sun.
		env.background_color = Color("b4d3ee")
		env.ambient_light_color = Color(0.83, 0.87, 0.94)
		env.ambient_light_energy = 0.52
		game.sun.light_color = Color(1.0, 0.97, 0.92)
		game.sun.light_energy = 1.05
		game.sun.rotation_degrees = Vector3(-55, -35, 0)

	game.camera = Camera3D.new()
	game.camera.fov = 50.0
	game.camera.far = 600.0
	game.camera.rotation_degrees = Vector3(-CAM_PITCH, 0, 0)
	# Camera follows the interpolated hole itself, so it must not be interpolated again.
	game.camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	game.add_child(game.camera)

	game.world = Node3D.new()
	game.add_child(game.world)


func build_ground(half: float) -> void:
	var size := half * 2.0 + 120.0
	var body := StaticBody3D.new()
	body.collision_layer = game.GROUND_LAYER
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size, 2.0, size)
	cs.shape = box
	cs.position.y = -1.0
	body.add_child(cs)
	game.add_child(body)

	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	game.ground_mat = ShaderMaterial.new()
	game.ground_mat.shader = GROUND_SHADER
	game.ground_mat.set_shader_parameter("half_extent", half)
	game.ground_mat.set_shader_parameter("block_size", CityGen.BLOCK)
	game.ground_mat.set_shader_parameter("pitch", CityGen.PITCH)
	game.ground_mat.set_shader_parameter("road", CityGen.ROAD)
	game.ground_mat.set_shader_parameter("sidewalk", CityGen.SIDEWALK)
	if game._theme() == GameState.MapTheme.SUBURB:
		game.ground_mat.set_shader_parameter("grass_color", Color("7fb069"))
		game.ground_mat.set_shader_parameter("road_color", Color("5c5f66"))
		game.ground_mat.set_shader_parameter("walk_color", Color("9a9a90"))
	elif game._theme() == GameState.MapTheme.NIGHT:
		game.ground_mat.set_shader_parameter("grass_color", Color("23311f"))
		game.ground_mat.set_shader_parameter("walk_color", Color("2a2c3a"))
		game.ground_mat.set_shader_parameter("road_color", Color("1d1f27"))
		game.ground_mat.set_shader_parameter("line_color", Color("ffd98a"))
		game.ground_mat.set_shader_parameter("outside_color", Color("121a11"))
	elif game._theme() == GameState.MapTheme.MEXICO:
		# Packed sand yards, sun-bleached asphalt, dusty kerbs.
		game.ground_mat.set_shader_parameter("grass_color", Color("c9a877"))
		game.ground_mat.set_shader_parameter("walk_color", Color("dcc7a4"))
		game.ground_mat.set_shader_parameter("road_color", Color("8b8073"))
		game.ground_mat.set_shader_parameter("line_color", Color("f0e2c4"))
		game.ground_mat.set_shader_parameter("outside_color", Color("c9ad7e"))
	elif game._theme() == GameState.MapTheme.WINTER:
		# Snow on the lawns and kerbs, wet dark asphalt.
		game.ground_mat.set_shader_parameter("grass_color", Color("e6edf5"))
		game.ground_mat.set_shader_parameter("walk_color", Color("c9d3df"))
		game.ground_mat.set_shader_parameter("road_color", Color("5d6571"))
		game.ground_mat.set_shader_parameter("line_color", Color("e9edf2"))
		game.ground_mat.set_shader_parameter("outside_color", Color("d9e2ec"))
	elif game._theme() == GameState.MapTheme.RAILWAY:
		game.ground_mat.set_shader_parameter("grass_color", Color("869660"))
		game.ground_mat.set_shader_parameter("walk_color", Color("b7ada0"))
		game.ground_mat.set_shader_parameter("road_color", Color("4d4c50"))
		game.ground_mat.set_shader_parameter("outside_color", Color("74834f"))
		game.ground_mat.set_shader_parameter("has_rail", true)
		game.ground_mat.set_shader_parameter("rail_x", TrainRules.rail_x(game._blocks()))
		game.ground_mat.set_shader_parameter("platform", TrainRules.platform(game._blocks()))
	elif game._theme() == GameState.MapTheme.PORT:
		# Concrete aprons, worn asphalt with yellow dock markings, the sea.
		game.ground_mat.set_shader_parameter("grass_color", Color("63676d"))
		game.ground_mat.set_shader_parameter("walk_color", Color("807c74"))
		game.ground_mat.set_shader_parameter("road_color", Color("3f4248"))
		game.ground_mat.set_shader_parameter("line_color", Color("d9d4c4"))
		game.ground_mat.set_shader_parameter("outside_color", Color("565a60"))
		game.ground_mat.set_shader_parameter("has_water", true)
		game.ground_mat.set_shader_parameter("water_x", PortRules.water_x(game._blocks()))
	elif game._theme() == GameState.MapTheme.AIRPORT:
		# Tidy lawns, pale paving and fresh asphalt; the airfield beside them.
		var blocks := game._blocks()
		game.ground_mat.set_shader_parameter("grass_color", Color("7c9e5a"))
		game.ground_mat.set_shader_parameter("walk_color", Color("b9bcc0"))
		game.ground_mat.set_shader_parameter("road_color", Color("474a52"))
		game.ground_mat.set_shader_parameter("outside_color", Color("6c8d52"))
		game.ground_mat.set_shader_parameter("has_field", true)
		game.ground_mat.set_shader_parameter("field_x", AirportRules.field_x(blocks))
		game.ground_mat.set_shader_parameter("field_marks", Vector4(AirportRules.runway_x(blocks),
			AirportRules.taxi_x(blocks), AirportRules.APRON_END if blocks > 2 else 0.0,
			AirportRules.RUNWAY_HALF if blocks > 2 else 7.0))
		game.ground_mat.set_shader_parameter("gates", Vector4(AirportRules.gate_z(0),
			AirportRules.GATE_STEP, AirportRules.GATES if blocks > 2 else 0, AirportRules.GATE_X))
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = game.ground_mat
	game.add_child(mi)
