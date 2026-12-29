class_name MatchWeather
extends RefCounted
## The weather of one match: fog and dimmer light in the environment, rain
## particles that follow the player, and a faster traffic in the wind.

## Camera distance the rain is sized for; it scales with the real one.
const RAIN_VIEW := 30.0

var game: Game
var kind := WeatherRules.Kind.CLEAR
var _rain: GPUParticles3D
var _notice_left := false


func _init(match_game: Game) -> void:
	game = match_game


## Rolls the weather from `seed_value` and applies it. Call once per match.
func setup(seed_value: int) -> void:
	kind = WeatherRules.kind_for(WeatherRules.seed_roll(seed_value))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--weather="):
			kind = WeatherRules.forced(arg.trim_prefix("--weather="))
	if kind == WeatherRules.Kind.CLEAR:
		return
	if kind == WeatherRules.Kind.FOG or kind == WeatherRules.Kind.RAIN:
		_apply_fog()
	if is_instance_valid(game.sun):
		game.sun.light_energy *= WeatherRules.sun_scale(kind)
	if kind == WeatherRules.Kind.RAIN:
		_rain = _make_rain()
		game.add_child(_rain)
	_notice_left = true


## Per-tick part: the rain follows the player, the notice waits for the HUD.
func step(_delta: float) -> void:
	if _rain != null and is_instance_valid(game.player):
		# The camera backs off as the hole grows: the rain keeps its size on screen.
		var k := maxf(game.camera.position.distance_to(game.player.position) / RAIN_VIEW, 0.5)
		_rain.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * k), game.player.position + Vector3(0, 26.0 * k, 0))
	if _notice_left and game.hud != null:
		_notice_left = false
		game.hud.notice(tr(WeatherRules.NAMES[kind]), 2.5)


## Traffic multiplier for the current weather.
func traffic_scale() -> float:
	return WeatherRules.traffic_scale(kind)


func _apply_fog() -> void:
	if game.world_env == null:
		return
	var env := game.world_env
	env.fog_enabled = true
	env.fog_light_color = Color("c9d2da")
	env.fog_density = WeatherRules.FOG_DENSITY if kind == WeatherRules.Kind.FOG else WeatherRules.RAIN_FOG_DENSITY


func _make_rain() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var fx: float = GraphicsQuality.preset(GameState.graphics)["fx"]
	p.amount = maxi(12, roundi(WeatherRules.RAIN_AMOUNT * fx))
	p.lifetime = 0.9
	p.visibility_aabb = AABB(Vector3(-30, -30, -30), Vector3(60, 60, 60))
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0.12, -1, 0)
	mat.spread = 3.0
	mat.initial_velocity_min = 22.0
	mat.initial_velocity_max = 26.0
	mat.gravity = Vector3.ZERO
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(24, 1, 24)
	p.process_material = mat
	var drop := QuadMesh.new()
	drop.size = Vector2(0.12, 1.9)
	var drop_mat := StandardMaterial3D.new()
	drop_mat.albedo_color = Color(0.5, 0.68, 0.95, 0.75)
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	drop_mat.billboard_keep_scale = true
	drop_mat.disable_fog = true
	drop.material = drop_mat
	p.draw_pass_1 = drop
	p.top_level = true
	p.emitting = true
	return p
