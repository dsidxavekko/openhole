class_name MatchFx
extends RefCounted
## Feedback in the world: popups, particle bursts, rings, camera shake.

const POPUP_POOL := 12
const BURST_POOL := 8
var vibrate_cooldown := 0.0
var shake := 0.0         # camera trauma 0..1
var _popups: Array[Label3D] = []
var _popup_next := 0
var _bursts: Array[CPUParticles3D] = []
var _burst_next := 0
## Chunk points eaten by the player, shown as one "+N" per collapse.
var debris_gain := 0
var debris_gain_timer := 0.0
var _ring_mesh: TorusMesh

var game: Game


func _init(match_game: Game) -> void:
	game = match_game


func add_shake(amount: float) -> void:
	shake = minf(shake + amount, 1.0)


## Sound, vibration, shake and the floating "+N" for something the player ate.
func eat_feedback(e: Edible, h: Hole, gained: int) -> void:
	if e.kind == "debris":
		Sfx.play("gulp", randf_range(0.7, 0.9), -6.0, 70)
		debris_gain += gained
		debris_gain_timer = 0.4
		return
	# Small things sound high, big things low.
	var big := e.points >= 40
	if GameState.swallow_fx == Cosmetics.Swallow.BURST:
		_eat_burst(e.position, h.color, e.extent)
	else:
		SwallowStyle.burst(_next_burst(), GameState.swallow_fx, e.position, h.color, e.extent, h.radius,
			GameState.graphics)
	var pitch := clampf(1.6 - log(float(e.points) + 1.0) * 0.18, 0.55, 1.6) * randf_range(0.93, 1.07)
	Sfx.play("gulp_big" if big else "gulp", pitch, -4.0 if e.points < 3 else 0.0, 0 if big else 45)
	# Combo tick: a rising chirp while a streak builds.
	if h.combo >= 3:
		Sfx.play("combo", clampf(1.0 + h.combo * 0.035, 1.0, 1.8), -10.0, 120)
	if vibrate_cooldown <= 0.0 and e.points >= 5:
		vibrate_cooldown = 0.25
		GameState.vibrate(clampi(10 + e.points / 20, 10, 60))
	if e.points >= 20:
		add_shake(clampf(e.points / 250.0, 0.12, 0.5))
	if gained >= 5:
		popup(h, "+%d" % gained, h.color.lightened(0.5) if gained < 50 else Color("ffd60a"))


func make_popups() -> void:
	for i in POPUP_POOL:
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.font_size = 72
		l.outline_size = 18
		l.outline_modulate = Color(0, 0, 0, 0.75)
		var f := UiTheme.font(800)
		if f:
			l.font = f
		l.visible = false
		l.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		game.add_child(l)
		_popups.append(l)


func popup(h: Hole, text: String, color: Color) -> void:
	var l := _popups[_popup_next]
	_popup_next = (_popup_next + 1) % _popups.size()
	var tw: Tween = l.get_meta("tween") if l.has_meta("tween") else null
	if tw and tw.is_valid():
		tw.kill()
	var spread := h.radius * 0.6 + 0.5
	l.position = h.position + Vector3(randf_range(-spread, spread), 1.5 + h.radius * 0.5, randf_range(-spread, spread))
	l.text = text
	l.pixel_size = 0.008 * (1.0 + h.radius * 0.3)
	l.modulate = color
	l.outline_modulate.a = 0.75
	l.visible = true
	tw = game.create_tween().set_parallel()
	tw.tween_property(l, "position:y", l.position.y + 2.0 + h.radius * 0.6, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.4)
	tw.tween_property(l, "outline_modulate:a", 0.0, 0.5).set_delay(0.4)
	tw.chain().tween_callback(func(): l.visible = false)
	l.set_meta("tween", tw)


## Pool of one-shot particle bursts, tinted with the eater's colour.
func make_bursts() -> void:
	for i in BURST_POOL:
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 1.0
		p.lifetime = 0.55
		p.amount = 14
		p.local_coords = false
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.7
		p.direction = Vector3.UP
		p.spread = 85.0
		p.gravity = Vector3(0, -7, 0)
		p.initial_velocity_min = 2.0
		p.initial_velocity_max = 4.5
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.1
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * 0.26
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		quad.material = m
		p.mesh = quad
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		SwallowStyle.setup(p, GameState.swallow_fx)
		game.add_child(p)
		_bursts.append(p)


func _next_burst() -> CPUParticles3D:
	var p := _bursts[_burst_next]
	_burst_next = (_burst_next + 1) % _bursts.size()
	return p


func _eat_burst(at: Vector3, color: Color, size: float) -> void:
	var p := _next_burst()
	p.color = color.lightened(0.3)
	p.global_position = at + Vector3(0, 0.3, 0)
	# Two sizes and no needless change: a new `amount` allocates new buffers.
	var n := GraphicsQuality.particle_count(GameState.graphics, 10 if size < 2.0 else 18)
	if p.amount != n:
		p.amount = n
	p.restart()
	p.emitting = true


func ring(at: Vector3, r0: float, r1: float, color: Color) -> void:
	if _ring_mesh == null:
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.9
		_ring_mesh.outer_radius = 1.0
		_ring_mesh.rings = 48
		_ring_mesh.ring_segments = 4
	var torus := _ring_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.albedo_color = Color(color, 0.9)
	var wave := MeshInstance3D.new()
	wave.mesh = torus
	wave.material_override = mat
	wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wave.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	game.add_child(wave)
	wave.position = at + Vector3(0, 0.2, 0)
	wave.scale = Vector3(r0, 0.3, r0)
	var tw := game.create_tween().set_parallel()
	tw.tween_property(wave, "scale", Vector3(r1, 0.3, r1), 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.5).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(wave.queue_free)
