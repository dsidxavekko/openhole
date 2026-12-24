extends Node3D
## Match controller: builds the world, runs the swallow physics,
## holes vs holes, bots and the three game modes.
## With `attract = true` it is the main menu background: a small city, one bot,
## no HUD, no sound, a slowly orbiting camera.

signal attract_finished

const GROUND_LAYER := 1
const EDIBLE_LAYER := 2
const CELL := 8.0
const MAX_HOLES := 16
const RESPAWN_TIME := 3.0
## Ticks a hole waits for a model to be cut before the thing falls in whole.
const BREAK_WAIT_TICKS := 180
const ZONE_OUT_LIMIT := 4.0
const CAM_PITCH := 65.0
const POWERUP_COUNT := 6
const POWERUP_RESPAWN := 18.0
const ATTRACT_TIME := 90.0
const POPUP_POOL := 12
const BURST_POOL := 8
## Traffic light cycle: horizontal green, all red, vertical green, all red.
const LIGHT_CYCLE := 16.0
const GROUND_SHADER := preload("res://scripts/world/ground.gdshader")

const HOLE_COLORS := [Color("4cc9f0"), Color("f72585"), Color("ffd60a"), Color("80ed99"),
	Color("ff8500"), Color("b388eb"), Color("ff595e"), Color("f8f9fa"), Color("06d6a0"),
	Color("3a86ff"), Color("ffafcc"), Color("a7c957"), Color("fb5607")]
const BOT_NAMES := ["Borsch", "Varenyk", "Kozak", "Nimbus", "Pixel", "Bublyk", "Kotyk",
	"Grim", "Mango", "Zirka", "Turbo", "Lava", "Blyskavka", "Shadow"]

var mode: int
var holes: Array[Hole] = []
var player: Hole
var hud: Hud
var camera: Camera3D
var sun: DirectionalLight3D
var ground_mat: ShaderMaterial
var world: Node3D

var grid := {}            # Vector2i -> Array[Edible]
var awake := {}           # Edible -> true (dynamic bodies, need re-binning)
var falling: Array[Edible] = []
var total_points := 0
var total_count := 0
var eaten_count := 0
var eaten_points := 0
var bound := 100.0
var time_left := 120.0
var running := false
var zone_start := 0.0
var zone_radius := 0.0
var _rebin_timer := 0.0
var _hud_timer := 0.0
var _vibrate_cooldown := 0.0
var _player_bot: BotAI = null
var half_extent := 100.0
var movers := {}          # Edible -> true (driving cars)
var lanes := {}           # lane key -> Array[Edible], leader first
var _traffic_time := 0.0
var powerups: Array[Powerup] = []
var _powerup_timers: Array[float] = []
var _flung := {}          # diagnostics: objects thrown into the air
var attract := false
var _attract_time := 0.0
var _orbit := 0.0
var _shake := 0.0         # camera trauma 0..1
## See-through things in front of the camera: Edible -> [[mesh, its override], ...].
var _ghosts := {}
var _ghost_timer := 0.0
var _ghost_mat: StandardMaterial3D
var _popups: Array[Label3D] = []
var _popup_next := 0
var _bursts: Array[CPUParticles3D] = []
var _burst_next := 0
var _last_tick := -1
var _best_item := 0
var demolition: Demolition
## Only on the Railway theme.
var train: Train = null
var _last_tick_us := 0
## Breakables that reached a hole this tick: [edible, hole, whole_fits].
var _breaking: Array = []
## Chunk points eaten by the player, shown as one "+N" per collapse.
var _debris_gain := 0
var _debris_gain_timer := 0.0
var _frame_ms_sum := 0.0
var _frames := 0
## The one-time "press SHIFT" hint is up (first ever match).
var _hint_shown := false
## First-match Shift lesson: 0 off, 1 waiting, 2 slow-mo waiting for the button, 3 diving, 4 done.
var _tut := 0
var _tut_time := 0.0
var _tut_target: Hole = null
## Player shift kills in quick succession (see HoleRules.SHIFT_CHAIN_WINDOW).
var _shift_chain := 0
var _shift_chain_timer := 0.0
var _shift_chain_max := 0
var _time_bonus := 0.0
## Leader crown: on in Classic and Battle only, never Solo, Daily or attract.
var _crowns := false
var _leader: Hole = null
## Notices waiting for a quiet moment.
var _crown_hint := false
var _crown_taken := false
var _ring_mesh: TorusMesh
var _ground_pos := PackedVector4Array()
var _ground_cols := PackedVector4Array()
var _low_fps_monitor := GraphicsQuality.LowFpsMonitor.new()


func _ready() -> void:
	mode = GameState.Mode.SOLO if attract else GameState.mode
	# Every route into a match (and Play again) passes here.
	if not attract:
		GameState.begin_match_day()
	_ground_pos.resize(MAX_HOLES)
	_ground_cols.resize(MAX_HOLES)
	time_left = GameState.match_time()
	GameState.graphics_changed.connect(_apply_graphics)
	_build_environment()
	var blocks := _blocks()
	var half := CityGen.map_extent(blocks) / 2.0
	bound = half - 2.0
	half_extent = half
	_build_ground(half)
	_apply_graphics()
	demolition = Demolition.new()
	demolition.game = self
	add_child(demolition)
	_spawn_city(randi() % 1000000 if attract else GameState.resolve_seed(), blocks)
	_spawn_holes()
	_crowns = not attract and mode != GameState.Mode.SOLO and not GameState.daily
	_crown_hint = _crowns and not Save.get_setting("crown_hint_seen", false)
	if mode == GameState.Mode.BATTLE:
		zone_start = half * 1.45
		zone_radius = zone_start
	var mod := DailyMods.Kind.NONE if attract else GameState.daily_mod()
	for i in (2 if attract else DailyMods.powerup_count(POWERUP_COUNT, mod)):
		_spawn_powerup()
	_make_popups()
	running = true
	if attract:
		return

	Sfx.music("match")
	_make_bursts()
	if mod == DailyMods.Kind.HEAD_START:
		player.set_points(HoleRules.points_for_level(DailyMods.start_level(mod)))
		player.snap_radius()
	hud = Hud.new()
	add_child(hud)
	hud.play_again.connect(func():
		Engine.time_scale = 1.0
		get_tree().paused = false
		get_tree().reload_current_scene())
	hud.to_menu.connect(_go_menu)
	hud.resume.connect(resume)
	hud.shift_pressed.connect(_player_shift)
	hud.pause_pressed.connect(pause)
	_update_hud()
	if mod != DailyMods.Kind.NONE:
		hud.notice(tr(DailyMods.NAMES[mod]) + ": " + tr(DailyMods.DESCS[mod]), 4.0)
	# `--tutorial` forces the lesson (dev/smoke) even if it was already seen.
	var force_lesson := OS.get_cmdline_user_args().has("--tutorial")
	if force_lesson or (not GameState.autoplay and not Save.get_setting("shift_hint_done", false)):
		_hint_shown = true
		hud.show_shift_hint()
		# Shift needs rivals: the lesson only runs where there are bots.
		if mode != GameState.Mode.SOLO:
			_tut = 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			_take_screenshot(arg.trim_prefix("--screenshot="))


func _blocks() -> int:
	return 2 if attract else GameState.city_blocks()


func _theme() -> int:
	return GameState.map_theme if attract else GameState.match_theme()


func _apply_graphics() -> void:
	var p := GraphicsQuality.preset(GameState.graphics)
	if is_instance_valid(sun):
		sun.shadow_enabled = p["shadows"]
	if ground_mat != null:
		ground_mat.set_shader_parameter("simple_ground", p["simple_ground"])


## Dev helper: "-- --autoplay --screenshot=/path/shot.png" saves a frame after 8 s.
func _take_screenshot(path: String) -> void:
	var delay := 8.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot-delay="):
			delay = arg.trim_prefix("--shot-delay=").to_float()
	if "--shot-shift" in OS.get_cmdline_user_args():
		# Catch the Shift effects mid-way.
		await get_tree().create_timer(maxf(delay - 0.25, 0.0)).timeout
		player.shift_cooldown = 0.0
		_player_shift()
		await get_tree().create_timer(0.25).timeout
	else:
		await get_tree().create_timer(delay).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)  # some renderers output an HDR format
	img.save_png(path)
	print("SCREENSHOT ", path)
	get_tree().quit()


func _notification(what: int) -> void:
	if attract or hud == null:
		return
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if hud.has_results():
				_go_menu()
			elif hud.is_paused():
				# Back leaves the settings sub-page first.
				if not hud.back():
					resume()
			else:
				pause()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			if not GameState.autoplay:
				pause()


func pause() -> void:
	if not running or hud == null or hud.is_paused():
		return
	get_tree().paused = true
	hud.show_pause()


func resume() -> void:
	get_tree().paused = false
	hud.hide_pause()


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	if not attract:
		GameState.end_match_day()


func _go_menu() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


# --- World -----------------------------------------------------------------

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("9ad1f5")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.shadow_enabled = true
	sun.shadow_normal_bias = 1.5
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 90.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)

	if _theme() == GameState.MapTheme.NIGHT:
		# Night is a cheap palette swap: darker sky colour and a dim moon.
		# No sky gradient, no fog, no shader extras — those lagged phones.
		env.background_color = Color("0d1024")
		env.ambient_light_color = Color(0.32, 0.36, 0.52)
		env.ambient_light_energy = 0.5
		sun.light_color = Color(0.58, 0.68, 1.0)
		sun.light_energy = 0.55
	elif _theme() == GameState.MapTheme.MEXICO:
		# Hollywood-Mexico light: a sandy haze in the sky, a golden low sun and
		# warm bounce. Colours only — no fog, no sky shader (see night above).
		env.background_color = Color("e9d3ab")
		env.ambient_light_color = Color(1.0, 0.88, 0.72)
		env.ambient_light_energy = 0.55
		sun.light_color = Color("ffd79a")
		sun.light_energy = 1.15
		sun.rotation_degrees = Vector3(-48, -28, 0)
	elif _theme() == GameState.MapTheme.WINTER:
		# Pale blue overcast: cool sky, cool bounce, a slightly weaker sun.
		env.background_color = Color("cfdfee")
		env.ambient_light_color = Color(0.82, 0.9, 1.0)
		env.ambient_light_energy = 0.6
		sun.light_color = Color(0.92, 0.96, 1.0)
		sun.light_energy = 0.95
	elif _theme() == GameState.MapTheme.RAILWAY:
		# Hazy late afternoon over the yards: a low, warm sun.
		env.background_color = Color("c8d3d8")
		env.ambient_light_color = Color(0.84, 0.84, 0.88)
		env.ambient_light_energy = 0.5
		sun.light_color = Color(1.0, 0.91, 0.79)
		sun.light_energy = 1.05
		sun.rotation_degrees = Vector3(-50, -42, 0)

	camera = Camera3D.new()
	camera.fov = 50.0
	camera.far = 600.0
	camera.rotation_degrees = Vector3(-CAM_PITCH, 0, 0)
	# Camera follows the interpolated hole itself, so it must not be interpolated again.
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)

	world = Node3D.new()
	add_child(world)


func _build_ground(half: float) -> void:
	var size := half * 2.0 + 120.0
	var body := StaticBody3D.new()
	body.collision_layer = GROUND_LAYER
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size, 2.0, size)
	cs.shape = box
	cs.position.y = -1.0
	body.add_child(cs)
	add_child(body)

	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	ground_mat = ShaderMaterial.new()
	ground_mat.shader = GROUND_SHADER
	ground_mat.set_shader_parameter("half_extent", half)
	ground_mat.set_shader_parameter("block_size", CityGen.BLOCK)
	ground_mat.set_shader_parameter("pitch", CityGen.PITCH)
	ground_mat.set_shader_parameter("road", CityGen.ROAD)
	ground_mat.set_shader_parameter("sidewalk", CityGen.SIDEWALK)
	if _theme() == GameState.MapTheme.SUBURB:
		ground_mat.set_shader_parameter("grass_color", Color("7fb069"))
		ground_mat.set_shader_parameter("road_color", Color("5c5f66"))
		ground_mat.set_shader_parameter("walk_color", Color("9a9a90"))
	elif _theme() == GameState.MapTheme.NIGHT:
		ground_mat.set_shader_parameter("grass_color", Color("23311f"))
		ground_mat.set_shader_parameter("walk_color", Color("2a2c3a"))
		ground_mat.set_shader_parameter("road_color", Color("1d1f27"))
		ground_mat.set_shader_parameter("line_color", Color("ffd98a"))
		ground_mat.set_shader_parameter("outside_color", Color("121a11"))
	elif _theme() == GameState.MapTheme.MEXICO:
		# Packed sand yards, sun-bleached asphalt, dusty kerbs.
		ground_mat.set_shader_parameter("grass_color", Color("c9a877"))
		ground_mat.set_shader_parameter("walk_color", Color("dcc7a4"))
		ground_mat.set_shader_parameter("road_color", Color("8b8073"))
		ground_mat.set_shader_parameter("line_color", Color("f0e2c4"))
		ground_mat.set_shader_parameter("outside_color", Color("c9ad7e"))
	elif _theme() == GameState.MapTheme.WINTER:
		# Snow on the lawns and kerbs, wet dark asphalt.
		ground_mat.set_shader_parameter("grass_color", Color("e6edf5"))
		ground_mat.set_shader_parameter("walk_color", Color("c9d3df"))
		ground_mat.set_shader_parameter("road_color", Color("5d6571"))
		ground_mat.set_shader_parameter("line_color", Color("e9edf2"))
		ground_mat.set_shader_parameter("outside_color", Color("d9e2ec"))
	elif _theme() == GameState.MapTheme.RAILWAY:
		ground_mat.set_shader_parameter("grass_color", Color("869660"))
		ground_mat.set_shader_parameter("walk_color", Color("b7ada0"))
		ground_mat.set_shader_parameter("road_color", Color("4d4c50"))
		ground_mat.set_shader_parameter("outside_color", Color("74834f"))
		ground_mat.set_shader_parameter("has_rail", true)
		ground_mat.set_shader_parameter("rail_x", TrainRules.rail_x(_blocks()))
		ground_mat.set_shader_parameter("platform", TrainRules.platform(_blocks()))
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = ground_mat
	add_child(mi)


func _spawn_city(seed_value: int, blocks: int) -> void:
	var factory := EdibleFactory.new()
	factory.night = _theme() == GameState.MapTheme.NIGHT
	factory.set_theme(_theme())
	# Night and Winter keep the dense city layout; they only recolour it.
	var layout_theme := 0 if _theme() in [GameState.MapTheme.NIGHT, GameState.MapTheme.WINTER] else _theme()
	for spec in CityGen.generate(seed_value, blocks, layout_theme):
		var e := factory.build(spec)
		if _overlaps_existing(e):
			e.free()
			continue
		world.add_child(e)
		_grid_add(e)
		demolition.prepare(e)
		total_points += e.points
		total_count += 1
		if e.moving:
			_add_mover(e)
	_sort_lanes()
	if _theme() == GameState.MapTheme.RAILWAY:
		train = Train.new()
		train.setup(self, factory, blocks)


func _spawn_holes() -> void:
	var count := 1 if mode == GameState.Mode.SOLO else 1 + GameState.bot_count
	var names := BOT_NAMES.duplicate()
	names.shuffle()
	var skin := Skins.get_skin(GameState.skin)
	# Bots never wear a colour close to the player's skin.
	var colors: Array = []
	for c: Color in HOLE_COLORS:
		if _color_distance(c, skin.color) > 0.25:
			colors.append(c)
	var skill := GameState.bot_skill_range()
	var styles := [BotAI.Style.HUNTER, BotAI.Style.COLLECTOR, BotAI.Style.CAUTIOUS]
	for i in count:
		var h := Hole.new()
		var is_player := i == 0
		if is_player:
			h.setup("" if attract else tr("YOU"), skin.color, true, skin.pattern)
		else:
			h.setup(names[i % names.size()], colors[(i - 1) % colors.size()], false)
		add_child(h)
		h.position = _spawn_point(i, count)
		if is_player:
			player = h
			h.leveled_up.connect(_on_player_level)
			if GameState.autoplay or attract:
				_player_bot = BotAI.new(h, self, 0.8)
		else:
			h.controller = BotAI.new(h, self, randf_range(skill.x, skill.y),
				GameState.bot_chase_start(),
				GameState.difficulty != GameState.Difficulty.EASY,
				GameState.bot_shift_gap(),
				styles[(i - 1) % styles.size()])
			(h.controller as BotAI).start_gain = GameState.bot_start_gain()
		holes.append(h)


static func _color_distance(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


func _spawn_point(i: int, count: int) -> Vector3:
	if count == 1:
		return Vector3(0, 0, CityGen.ROAD / 2.0 - half_extent + CityGen.PITCH * mini(2, _blocks() - 1))
	# Spread around a circle, snapped to the nearest road centre line.
	var a := TAU * i / count + randf() * 0.3
	var r := bound * 0.6
	var p := Vector3(cos(a) * r, 0, sin(a) * r)
	p.z = _road_line(p.z)
	return p


## Footprint rectangle (x0, z0, x1, z1) of a spawned object, yaw included.
func _footprint(e: Edible) -> Rect2:
	var s := e.size
	var c := absf(cos(e.rotation.y))
	var sn := absf(sin(e.rotation.y))
	var hx := (c * s.x + sn * s.z) * 0.5
	var hz := (sn * s.x + c * s.z) * 0.5
	return Rect2(e.position.x - hx, e.position.z - hz, hx * 2.0, hz * 2.0)


## Spawned objects must not overlap, otherwise physics flings them apart on wake.
func _overlaps_existing(e: Edible) -> bool:
	var r := _footprint(e).grow(-0.05)
	for bucket in _cells_around(e.position, e.extent * 0.5 + 10.0):
		for o: Edible in bucket:
			if r.intersects(_footprint(o)):
				return true
	return false


# --- Spatial grid ----------------------------------------------------------

func _cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


func _grid_add(e: Edible) -> void:
	e.cell = _cell_of(e.position)
	if not grid.has(e.cell):
		grid[e.cell] = []
	grid[e.cell].append(e)


func _grid_remove(e: Edible) -> void:
	if grid.has(e.cell):
		grid[e.cell].erase(e)


func _cells_around(p: Vector3, reach: float) -> Array:
	var out := []
	var a := _cell_of(p - Vector3(reach, 0, reach))
	var b := _cell_of(p + Vector3(reach, 0, reach))
	for x in range(a.x, b.x + 1):
		for z in range(a.y, b.y + 1):
			var c := Vector2i(x, z)
			if grid.has(c):
				out.append(grid[c])
	return out


# --- Main loop -------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not running:
		return
	if attract:
		_attract_time += delta
		if _attract_time > ATTRACT_TIME:
			running = false
			attract_finished.emit()
			return
	else:
		time_left -= delta
		Sfx.music_rate(MusicSynth.tempo_for(time_left))
	_vibrate_cooldown -= delta
	if _shift_chain_timer > 0.0:
		_shift_chain_timer -= delta
		if _shift_chain_timer <= 0.0:
			_shift_chain = 0

	if player.alive:
		if _player_bot:
			_player_bot.update(delta)
			if not attract and _autoplay_wants_shift():
				_player_shift()
		else:
			player.move_dir = _player_input()
			if Input.is_action_just_pressed("shift_button"):
				_player_shift()

	for h in holes:
		if h.alive:
			if h.controller:
				h.controller.update(delta)
			h.step(delta, bound)
		elif mode == GameState.Mode.CLASSIC:
			h.respawn_timer -= delta
			if h.respawn_timer <= 0.0:
				_respawn(h)

	if _tut > 0 and _tut < 4:
		_tutorial_step(delta)
	_traffic_step(delta)
	_powerup_step(delta)
	_swallow_step()
	if not attract:
		_tick_sound()
	_falling_step()
	if mode != GameState.Mode.SOLO:
		_holes_step()
	if mode == GameState.Mode.BATTLE:
		_zone_step(delta)
	if _crowns:
		_crown_step()

	_rebin_timer -= delta
	if _rebin_timer <= 0.0:
		_rebin_timer = 0.5
		_rebin()
		_sort_lanes()
		demolition.tick()

	_update_ground()
	# Diagnostics: average time per physics tick, engine physics included.
	var now := Time.get_ticks_usec()
	if _last_tick_us > 0:
		_frame_ms_sum += (now - _last_tick_us) / 1000.0
		_frames += 1
	_last_tick_us = now
	_check_end()


func _process(delta: float) -> void:
	if player == null:
		return
	var focus := player.get_global_transform_interpolated().origin
	if attract:
		# Menu background: slow orbit around the bot, a bit further out.
		_orbit += delta * 0.12
		var dist := 30.0 + player.radius * 6.0
		var off := Vector3(sin(_orbit), 0, cos(_orbit)) * cos(deg_to_rad(50.0)) * dist
		off.y = sin(deg_to_rad(50.0)) * dist
		var want := focus + off
		camera.position = want if camera.position == Vector3.ZERO else camera.position.lerp(want, clampf(delta * 2.0, 0.0, 1.0))
		camera.look_at(focus)
		sun.directional_shadow_max_distance = dist * 1.8
		return
	var d := 24.0 + player.radius * 5.5
	var pitch := deg_to_rad(CAM_PITCH)
	var target := focus + Vector3(0, sin(pitch) * d, cos(pitch) * d)
	if camera.position == Vector3.ZERO:
		camera.position = target
	else:
		camera.position = camera.position.lerp(target, clampf(delta * 6.0, 0.0, 1.0))
	sun.directional_shadow_max_distance = d * 1.6
	_ghost_step(delta, focus)
	_shake = maxf(_shake - delta * 1.6, 0.0)
	if _debris_gain_timer > 0.0:
		_debris_gain_timer -= delta
		if _debris_gain_timer <= 0.0 and _debris_gain > 0:
			_popup(player, "+%d" % _debris_gain, player.color.lightened(0.5) if _debris_gain < 50 else Color("ffd60a"))
			_debris_gain = 0
	var amp := _shake * _shake * (0.6 + player.radius * 0.08) if GameState.shake else 0.0
	camera.h_offset = randf_range(-amp, amp)
	camera.v_offset = randf_range(-amp, amp)
	if running:
		_update_pointers()
		hud.set_shift(player.shift_ready(), player.shift_cooldown, player.is_shifted(),
			player.effects.get(Powerup.Kind.SHIFT, 0.0))
		_performance_hint(delta)
	_hud_timer -= delta
	if _hud_timer <= 0.0 and running:
		_hud_timer = 0.2
		_update_hud()


## Ten times a second: tall things that hide the player's hole, or that the
## camera is inside of, turn see-through until they are out of the way.
func _ghost_step(delta: float, focus: Vector3) -> void:
	_ghost_timer -= delta
	if _ghost_timer > 0.0:
		return
	_ghost_timer = 0.1
	var eye := camera.position
	var hiding := {}
	var reach := Vector2(eye.x - focus.x, eye.z - focus.z).length() * 0.5 + 12.0
	for bucket in _cells_around((eye + focus) * 0.5, reach):
		for e: Edible in bucket:
			if e.falling_into == null and ViewRules.hides(_footprint(e),
					e.position.y + e.height * 0.5, eye, focus, _ghosts.has(e)):
				hiding[e] = true
	for item in _ghosts.keys():
		if not is_instance_valid(item):
			_ghosts.erase(item)
		elif not hiding.has(item):
			for pair in _ghosts[item]:
				if is_instance_valid(pair[0]):
					(pair[0] as GeometryInstance3D).material_override = pair[1]
			_ghosts.erase(item)
	for e: Edible in hiding:
		if _ghosts.has(e):
			continue
		var meshes := []
		for m: GeometryInstance3D in e.find_children("*", "GeometryInstance3D", true, false):
			meshes.append([m, m.material_override])
			m.material_override = _ghost_material()
		_ghosts[e] = meshes


## One shared material, so ghosts cost no extra textures or shaders per model.
func _ghost_material() -> StandardMaterial3D:
	if _ghost_mat == null:
		_ghost_mat = StandardMaterial3D.new()
		_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		# Unshaded: sunlit walls would add up to a white glare.
		_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ghost_mat.albedo_color = Color(0.5, 0.58, 0.7, 0.16)
	return _ghost_mat


func _add_shake(amount: float) -> void:
	_shake = minf(_shake + amount, 1.0)


func _performance_hint(delta: float) -> void:
	if GameState.autoplay or GameState.graphics == GraphicsQuality.Level.LOW \
			or Engine.time_scale != 1.0 or Save.get_setting("low_fps_hint_seen", false):
		return
	if _low_fps_monitor.add_frame(delta):
		Save.set_setting("low_fps_hint_seen", true)
		hud.notice(tr("LOW_FPS_HINT"), 6.0)


## Edge-of-screen arrows towards nearby holes outside the view:
## red = can eat you, green = you can eat it.
func _update_pointers() -> void:
	if mode == GameState.Mode.SOLO or not player.alive:
		hud.set_pointers([])
		return
	var rect := get_viewport().get_visible_rect()
	var inner := rect.grow(-48.0)
	var center := rect.get_center()
	var found := []
	for o in holes:
		if o == player or not o.alive:
			continue
		var c := Color()
		if player.is_shifted():
			# Shifted: everything that can be eaten is prey, nothing is a threat.
			if not o.can_be_eaten():
				continue
			c = Color("80ed99")
		elif o.is_shifted():
			# A shifted bot can dive into any hole: always a threat.
			c = Color("ff4d6d")
		elif o.radius > player.radius * HoleRules.EAT_HOLE_RATIO:
			c = Color("ff4d6d")
		elif player.radius > o.radius * HoleRules.EAT_HOLE_RATIO:
			c = Color("80ed99")
		else:
			continue
		var dist := o.position.distance_to(player.position)
		if dist > 45.0 + player.radius * 4.0 or camera.is_position_behind(o.position):
			continue
		var sp := camera.unproject_position(o.position)
		if rect.has_point(sp):
			continue
		var dir := (sp - center).normalized()
		# Walk from the centre to the inner rectangle edge along dir.
		var tx := (inner.size.x / 2.0) / maxf(absf(dir.x), 0.001)
		var ty := (inner.size.y / 2.0) / maxf(absf(dir.y), 0.001)
		var p := center + dir * minf(tx, ty)
		found.append({"p": p, "a": dir.angle(), "c": c, "d": dist, "t": c == Color("ff4d6d"), "crown": o == _leader})
	found.sort_custom(func(a, b): return a.d < b.d)
	hud.set_pointers(found.slice(0, 4))


func _player_input() -> Vector2:
	var v := hud.joystick.vector
	var k := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT): k.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT): k.x += 1
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP): k.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN): k.y += 1
	if k != Vector2.ZERO:
		return k.normalized()
	var pad := Gamepad.move_vector()
	if pad != Vector2.ZERO:
		return pad
	if v == Vector2.ZERO:
		return Vector2.ZERO
	return JoystickPrefs.apply_gain(v, JoystickPrefs.gain_for(GameState.joystick_gain))


func _swallow_step() -> void:
	for h in holes:
		# A shifted hole eats no city (and its magnet does not pull).
		if not h.alive or h.is_shifted():
			continue
		var r := h.radius
		var hp := h.position
		var mr := h.magnet_radius()
		var ms := h.magnet_strength()
		for bucket in _cells_around(hp, maxf(r + 11.0, mr + 2.0)):
			for e: Edible in bucket:
				if e.falling_into != null:
					continue
				var dx := e.position.x - hp.x
				var dz := e.position.z - hp.z
				var d := sqrt(dx * dx + dz * dz)
				# Things that do not fit stay static: the hole slides under them,
				# unless they can fall apart and a chunk would fit.
				if not HoleRules.fits(e.fit_size, r):
					if e.breakable and demolition.can_fracture(e, h, d):
						e.falling_into = h
						_breaking.append([e, h, false])
					continue
				var touching := d <= r + e.extent * 0.5 + 0.3
				var pulled := e.magnetic and d < mr
				# A moving wagon only leaves the rails when the hole gets under it,
				# or with the Magnet bonus (every hole has a weak pull of its own).
				if e.moving and Train.is_car(e) and not TrainRules.under_car(dx, dz, r, e.extent) \
						and not (pulled and h.has_effect(Powerup.Kind.MAGNET)):
					continue
				if not (touching or pulled):
					continue
				_wake(e)
				if d < r + e.extent * 0.3:
					# Overlaps the hole: from now on it ignores the ground
					# and tips over into the hole (big things fall apart first).
					if not e.breakable:
						_start_fall(e, h)
					elif demolition.chunks_ready(e):
						e.falling_into = h
						_breaking.append([e, h, true])
					else:
						# Still being cut on a worker: ask again next tick. If
						# the chunks never come, it falls in whole.
						var waited: int = e.get_meta("break_wait", 0) + 1
						e.set_meta("break_wait", waited)
						if waited > BREAK_WAIT_TICKS:
							_start_fall(e, h)
				elif e.magnetic:
					var pull := Vector3(-dx, 0, -dz) / maxf(d, 0.01)
					var k := 4.0 if touching else ms * (1.0 - d / mr)
					e.apply_central_force(pull * e.mass * k)
	# Breaking changes the grid, so it waits until the loops above are done.
	for item in _breaking:
		var e: Edible = item[0]
		if not is_instance_valid(e):
			continue
		if item[2]:
			demolition.collapse(e, item[1])
		else:
			e.falling_into = null
			demolition.fracture(e, item[1])
	_breaking.clear()


func _wake(e: Edible) -> void:
	if e.freeze:
		var was_moving := e.moving
		e.moving = false
		movers.erase(e)
		e.freeze = false
		if was_moving:
			e.linear_velocity = e.transform.basis.z * e.move_speed
		awake[e] = true
		# A chunk thawed here (not by a blow-up) is not in Demolition's live list,
		# so nothing would settle and freeze it again.
		demolition.track(e)
	e.sleeping = false


# --- Traffic ---------------------------------------------------------------

func _lane_key(e: Edible) -> String:
	var fwd := e.transform.basis.z
	if absf(fwd.x) > 0.5:
		return "h%d:%d" % [roundi(e.position.z * 10.0), signi(roundi(fwd.x))]
	return "v%d:%d" % [roundi(e.position.x * 10.0), signi(roundi(fwd.z))]


func _add_mover(e: Edible) -> void:
	var key := _lane_key(e)
	if not lanes.has(key):
		lanes[key] = []
		# One speed per lane, so cars never catch up with each other.
		lanes[key].append(randf_range(5.0, 8.0))
	e.move_speed = lanes[key][0]
	lanes[key].append(e)
	movers[e] = true


## Leader first (largest coordinate along the driving direction); slot 0 is the speed.
func _sort_lanes() -> void:
	for key in lanes.keys():
		_sort_lane(key)


func _sort_lane(key: String) -> void:
	var list: Array = lanes[key]
	var speed: float = list[0]
	var cars: Array = []
	for i in range(1, list.size()):
		var e = list[i]
		if is_instance_valid(e) and e.moving:
			cars.append(e)
	cars.sort_custom(func(a: Edible, b: Edible):
		return a.position.dot(a.transform.basis.z) > b.position.dot(b.transform.basis.z))
	lanes[key] = [speed] + cars


func _green(horizontal: bool) -> bool:
	var t := fmod(_traffic_time, LIGHT_CYCLE)
	return t < 5.0 if horizontal else (t >= 8.0 and t < 13.0)


## Stop position (car front, along the driving direction) before the next crossing, or INF.
func _stop_line(front: float, dsign: float) -> float:
	# Crossing centres in world coords are -half + ROAD/2 + j * PITCH; in "s" they are mirrored by dsign.
	var best := INF
	var blocks := _blocks()
	for j in blocks + 1:
		var c := (-half_extent + CityGen.ROAD / 2.0 + j * CityGen.PITCH) * dsign
		var line := c - CityGen.ROAD / 2.0 - 0.3
		if line >= front - 0.05 and line < best:
			best = line
	return best


func _traffic_step(delta: float) -> void:
	_traffic_time += delta
	if train != null:
		train.step(delta)
	# A car that wrapped around is now the last one in its lane: re-sort right away,
	# otherwise it keeps the leader slot and drives through the car in front of it.
	var wrapped_lanes: Array[String] = []
	for key in lanes:
		var list: Array = lanes[key]
		var horizontal: bool = (key as String).begins_with("h")
		var green := _green(horizontal)
		var leader_back := INF
		# Cars between the railway and the next crossing (see Train.limit).
		var queued := 0.0
		for i in range(1, list.size()):
			var e = list[i]
			if not is_instance_valid(e) or not e.moving:
				continue
			var fwd: Vector3 = e.transform.basis.z
			var dsign := signf(fwd.x if horizontal else fwd.z)
			var half_len: float = e.extent * 0.5
			var s: float = e.position.dot(fwd)
			var target: float = s + e.move_speed * delta
			if not green:
				var line := _stop_line(s + half_len, dsign)
				if line < INF and s + half_len + e.move_speed * delta > line:
					target = minf(target, line - half_len)
			if leader_back < INF:
				target = minf(target, leader_back - half_len - 1.5)
			target = maxf(target, s)
			if train != null and horizontal:
				target = train.limit(e.position.z, dsign, s, half_len, target, queued)
				queued += train.queue_length(dsign, target, half_len)
			leader_back = target - half_len
			var p: Vector3 = e.position + fwd * (target - s)
			var wrapped := false
			if horizontal and absf(p.x) > half_extent - 2.0 and signf(p.x) == dsign:
				p.x -= dsign * (half_extent * 2.0 - 4.0)
				wrapped = true
			elif not horizontal and absf(p.z) > half_extent - 2.0 and signf(p.z) == dsign:
				p.z -= dsign * (half_extent * 2.0 - 4.0)
				wrapped = true
			# A queue at a closed crossing can reach the map edge: wait there
			# instead of reappearing inside it.
			if wrapped and train != null and _lane_tail(list) < p.dot(fwd) + half_len + 1.5:
				p = e.position
				wrapped = false
			e.position = p
			if wrapped:
				e.reset_physics_interpolation()
				leader_back = INF
				if not wrapped_lanes.has(key):
					wrapped_lanes.append(key)
	for key in wrapped_lanes:
		_sort_lane(key)


## Rear end of the last car of a lane, along its driving direction.
func _lane_tail(list: Array) -> float:
	var tail := INF
	for i in range(1, list.size()):
		var e = list[i]
		if is_instance_valid(e) and e.moving:
			tail = minf(tail, e.position.dot(e.transform.basis.z) - e.extent * 0.5)
	return tail


# --- Powerups --------------------------------------------------------------

func _spawn_powerup() -> void:
	var p := Powerup.new()
	p.kind = Powerup.random_kind(mode != GameState.Mode.SOLO, mode != GameState.Mode.BATTLE and not attract)
	world.add_child(p)
	if mode == GameState.Mode.BATTLE:
		# The zone gets tiny: spawn inside it, or nobody can ever reach it.
		var reach := minf(maxf(zone_radius - 10.0, 6.0), bound * 0.85)
		var a := randf() * TAU
		var v := Vector2(cos(a), sin(a)) * (randf() * reach)
		# Prefer a road line, so it is not buried inside a building.
		var snapped := Vector2(_road_line(v.x), _road_line(v.y))
		var point := snapped if snapped.length() < zone_radius - 6.0 else v
		p.position = Vector3(point.x, 1.6, point.y)
	else:
		var blocks := _blocks()
		var road := -half_extent + CityGen.ROAD / 2.0 + randi_range(0, blocks) * CityGen.PITCH
		var along := randf_range(-bound, bound) * 0.9
		p.position = Vector3(along, 1.6, road) if randf() < 0.5 else Vector3(road, 1.6, along)
	if train != null:
		p.position.x = train.off_track(p.position.x)
	powerups.append(p)


## Coordinate of the nearest road centre line along one axis.
func _road_line(v: float) -> float:
	return roundf((v + half_extent - CityGen.ROAD / 2.0) / CityGen.PITCH) * CityGen.PITCH \
		- half_extent + CityGen.ROAD / 2.0


func _powerup_step(delta: float) -> void:
	if mode == GameState.Mode.BATTLE:
		# The zone shrinks: a bonus left outside it can never be picked up, so
		# take it back and let it respawn inside.
		for i in range(powerups.size() - 1, -1, -1):
			var q := powerups[i]
			if Vector2(q.position.x, q.position.z).length() > zone_radius - 2.0:
				q.queue_free()
				powerups.remove_at(i)
				_powerup_timers.append(POWERUP_RESPAWN * 0.5)
	for i in range(_powerup_timers.size() - 1, -1, -1):
		_powerup_timers[i] -= delta
		if _powerup_timers[i] <= 0.0:
			_powerup_timers.remove_at(i)
			_spawn_powerup()
	for i in range(powerups.size() - 1, -1, -1):
		var p := powerups[i]
		for h in holes:
			if not h.alive or h.is_shifted():
				continue
			# Time and Freeze are the player's: bots leave them lying there.
			if Powerup.is_instant(p.kind) and not _me(h):
				continue
			if Vector2(h.position.x - p.position.x, h.position.z - p.position.z).length() < h.radius + 1.0:
				if Powerup.is_instant(p.kind):
					h.powerups_taken += 1
					_apply_instant(p.kind)
				else:
					h.give_effect(p.kind, Powerup.DURATIONS[p.kind])
				if _me(h):
					hud.notice(tr("PU_TIME_GAIN") % int(Powerup.TIME_BONUS) if p.kind == Powerup.Kind.TIME \
						else tr(Powerup.NAMES[p.kind]) + "!", 1.5)
					GameState.vibrate(40)
					Sfx.play("powerup")
				p.queue_free()
				powerups.remove_at(i)
				_powerup_timers.append(DailyMods.powerup_respawn(POWERUP_RESPAWN, GameState.daily_mod()))
				break


## Time adds seconds to the clock; Freeze stops every bot for a moment.
func _apply_instant(kind: int) -> void:
	if kind == Powerup.Kind.TIME:
		time_left += Powerup.TIME_BONUS
		_time_bonus += Powerup.TIME_BONUS
		return
	for o in holes:
		if o != player and o.alive and o.controller is BotAI:
			(o.controller as BotAI).freeze(Powerup.FREEZE_SECONDS)


func _start_fall(e: Edible, h: Hole) -> void:
	if e.kind == "debris":
		demolition.release(e)
	e.falling_into = h
	e.collision_mask = EDIBLE_LAYER
	e.gravity_scale = 1.6
	e.sleeping = false
	# Tip it over towards the middle of the hole: things narrower than the hole
	# would otherwise sink straight down, which looks like falling through the ground.
	var to_c := Vector3(h.position.x - e.position.x, 0, h.position.z - e.position.z)
	if to_c.length() < 0.05:
		var a := randf() * TAU
		to_c = Vector3(cos(a), 0, sin(a))
	to_c = to_c.normalized()
	var spin := clampf(0.8 + e.height * 0.25, 0.8, 2.5)
	e.angular_velocity += Vector3.UP.cross(to_c) * spin
	e.linear_velocity += to_c * 0.6
	falling.append(e)


func _falling_step() -> void:
	for i in range(falling.size() - 1, -1, -1):
		var e := falling[i]
		if not is_instance_valid(e):
			falling.remove_at(i)
			continue
		var h := e.falling_into as Hole
		var top := e.position.y + e.height * 0.5
		if top < -0.5 or e.position.y < -40.0:
			falling.remove_at(i)
			_eat(e, h)
			continue
		var bottom := e.position.y - e.height * 0.5
		# Falling things bump into each other and can kick one upwards: never fly.
		if e.linear_velocity.y > 2.0:
			e.linear_velocity.y = 2.0
		var d := INF
		if h.alive:
			d = Vector2(e.position.x - h.position.x, e.position.z - h.position.z).length()
		var off_hole := d > h.radius + e.extent * 0.5 + 0.3
		if h.alive and h.radius > h.target_radius + 0.02 and bottom < -0.1:
			# The hole is shrinking (Giant ended) and this is already partly
			# underground: it counts as eaten.
			falling.remove_at(i)
			_eat(e, h)
			continue
		if off_hole and bottom > -0.1:
			# Fully back on solid ground (the hole moved away): normal object again.
			_scale_meshes(e, 1.0)
			e.falling_into = null
			e.collision_mask = GROUND_LAYER | EDIBLE_LAYER
			e.gravity_scale = 1.0
			falling.remove_at(i)
		elif off_hole and (not h.alive or d > h.radius + h.lip_width()):
			# Already partly underground and nothing holds it: it is hidden anyway,
			# count it as eaten instead of popping it back up through the asphalt.
			falling.remove_at(i)
			_eat(e, h)
		else:
			# Still going down: the visible meshes shrink a little as it sinks.
			_scale_meshes(e, 1.0 - 0.4 * clampf(-bottom / maxf(e.height * 1.5, 2.5), 0.0, 1.0))


func _eat(e: Edible, h: Hole) -> void:
	_grid_remove(e)
	awake.erase(e)
	var debris := e.kind == "debris"
	if debris:
		demolition.forget(e)
		demolition.release(e)
	if h and h.alive:
		# A shifted hole only finishes off things already falling in: they are
		# worth nothing, so they build no streak and give no credit towards the
		# city (the Solo medal and records are counted by value).
		var shifted := h.is_shifted()
		var gained := 0
		if not shifted:
			# Chunks of one building do not build up a streak on their own.
			gained = h.streak_points(e.points) if debris else h.combo_points(e.points)
			if h.controller is BotAI:
				gained = (h.controller as BotAI).scale_gain(gained)
		h.add_points(gained)
		if h == player:
			# Cars of a later train are not part of the city's totals.
			var counted := not e.has_meta("bonus")
			if counted:
				eaten_count += 1
			if not shifted:
				if counted:
					eaten_points += e.points
				_best_item = maxi(_best_item, e.whole_points if debris else e.points)
		if _me(h):
			_eat_feedback(e, h, gained)
	e.queue_free()


func _me(h: Hole) -> bool:
	return h == player and not attract


## Sound, vibration, shake and the floating "+N" for something the player ate.
func _eat_feedback(e: Edible, h: Hole, gained: int) -> void:
	if e.kind == "debris":
		Sfx.play("gulp", randf_range(0.7, 0.9), -6.0, 70)
		_debris_gain += gained
		_debris_gain_timer = 0.4
		return
	# Small things sound high, big things low.
	var big := e.points >= 40
	_eat_burst(e.position, h.color, e.extent)
	var pitch := clampf(1.6 - log(float(e.points) + 1.0) * 0.18, 0.55, 1.6) * randf_range(0.93, 1.07)
	Sfx.play("gulp_big" if big else "gulp", pitch, -4.0 if e.points < 3 else 0.0, 0 if big else 45)
	# Combo tick: a rising chirp while a streak builds.
	if h.combo >= 3:
		Sfx.play("combo", clampf(1.0 + h.combo * 0.035, 1.0, 1.8), -10.0, 120)
	if _vibrate_cooldown <= 0.0 and e.points >= 5:
		_vibrate_cooldown = 0.25
		GameState.vibrate(clampi(10 + e.points / 20, 10, 60))
	if e.points >= 20:
		_add_shake(clampf(e.points / 250.0, 0.12, 0.5))
	if gained >= 5:
		_popup(h, "+%d" % gained, h.color.lightened(0.5) if gained < 50 else Color("ffd60a"))


func _make_popups() -> void:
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
		add_child(l)
		_popups.append(l)


func _popup(h: Hole, text: String, color: Color) -> void:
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
	tw = create_tween().set_parallel()
	tw.tween_property(l, "position:y", l.position.y + 2.0 + h.radius * 0.6, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.4)
	tw.tween_property(l, "outline_modulate:a", 0.0, 0.5).set_delay(0.4)
	tw.chain().tween_callback(func(): l.visible = false)
	l.set_meta("tween", tw)


## Clock ticks during the last 10 seconds.
func _tick_sound() -> void:
	var s := int(ceil(time_left))
	if s <= 10 and s > 0 and s != _last_tick:
		_last_tick = s
		Sfx.play("tick", 1.0 if s > 3 else 1.3)


## Pool of one-shot particle bursts, tinted with the eater's colour.
func _make_bursts() -> void:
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
		add_child(p)
		_bursts.append(p)


func _eat_burst(at: Vector3, color: Color, size: float) -> void:
	var p := _bursts[_burst_next]
	_burst_next = (_burst_next + 1) % _bursts.size()
	p.color = color.lightened(0.3)
	p.global_position = at + Vector3(0, 0.3, 0)
	p.amount = GraphicsQuality.particle_count(GameState.graphics, clampi(int(size * 6.0), 8, 18))
	p.restart()
	p.emitting = true


## Scales the visible meshes of a falling object (colliders stay untouched).
func _scale_meshes(e: Edible, k: float) -> void:
	for c in e.get_children():
		if c is Node3D and not (c is CollisionShape3D):
			if not c.has_meta("base_scale"):
				c.set_meta("base_scale", c.scale)
			c.scale = (c.get_meta("base_scale") as Vector3) * k


func _rebin() -> void:
	for e in movers.keys():
		if not is_instance_valid(e):
			movers.erase(e)
			continue
		var mc := _cell_of(e.position)
		if mc != e.cell:
			_grid_remove(e)
			_grid_add(e)
	for e in awake.keys():
		if not is_instance_valid(e):
			awake.erase(e)
			continue
		if e.position.y < -60.0:
			_grid_remove(e)
			awake.erase(e)
			if e.kind == "debris":
				demolition.forget(e)
				demolition.release(e)
			e.queue_free()
			continue
		# Chunks of a tall building start high up: count only real jumps.
		var base_y: float = e.get_meta("home", Vector3(0, e.height * 0.5, 0)).y - e.height * 0.5 if e.kind == "debris" else 0.0
		if e.position.y - e.height * 0.5 > maxf(base_y, 0.0) + 2.5:
			_flung[e.get_instance_id()] = true
		var c := _cell_of(e.position)
		if c != e.cell:
			_grid_remove(e)
			_grid_add(e)
		if e.sleeping and e.falling_into == null:
			if e.kind != "debris":
				# A woken piece of the city settled back on the ground: freeze it
				# again, like the rest of the city (debris are frozen by Demolition).
				e.linear_velocity = Vector3.ZERO
				e.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
				e.freeze = true
			awake.erase(e)


# --- Shift lesson ----------------------------------------------------------

const TUT_DELAY := 12.0
const TUT_SLOWMO := 0.35
const TUT_SLOWMO_TIME := 6.0


## First match only: after a while a hole bigger than the player appears close
## by and the game slows down until the player presses SHIFT, then asks them
## to dive into it.
func _tutorial_step(delta: float) -> void:
	_tut_time += delta
	if _tut == 1:
		if _tut_time < TUT_DELAY or not player.alive or not player.shift_ready() \
				or Engine.time_scale != 1.0 or get_tree().paused:
			return
		_tut_target = _tutorial_target()
		if _tut_target == null:
			_end_tutorial()
			return
		_tut = 2
		hud.notice(tr("TUT_BIG"), 3.0)
		hud.show_shift_hint(tr("TUT_DIVE"))
		Engine.time_scale = TUT_SLOWMO
		# Real-time timer that stops with the pause menu: gives up if the player
		# ignores the button.
		get_tree().create_timer(TUT_SLOWMO_TIME, false, false, true).timeout.connect(func():
			if _tut == 2:
				_end_tutorial())
	elif not is_instance_valid(_tut_target) or not _tut_target.alive or not player.alive \
			or (_tut == 3 and not player.is_shifted()):
		_end_tutorial()


## Every way the lesson ends: gives back the clock and takes the hint down.
func _end_tutorial() -> void:
	if _tut == 2:
		Engine.time_scale = 1.0
	_tut = 4
	hud.hide_shift_hint()


## A bot made bigger than the player and parked a short way off, held still.
func _tutorial_target() -> Hole:
	var best: Hole = null
	var best_d := INF
	for h in holes:
		if h != player and h.alive and h.controller is BotAI:
			var d := h.position.distance_to(player.position)
			if d < best_d:
				best = h
				best_d = d
	if best == null:
		return null
	best.set_points(maxi(best.points, HoleRules.points_for_level(mini(player.level + 3, HoleRules.MAX_LEVEL))))
	best.snap_radius()
	var dir := Vector3(0, 0, -1)
	var p := clamp_to_play_area(player.position + dir * (best.radius + 9.0))
	if p.distance_to(player.position) < 6.0:
		p = clamp_to_play_area(player.position - dir * (best.radius + 9.0))
	best.position = p
	best.reset_physics_interpolation()
	(best.controller as BotAI).freeze(TUT_SLOWMO_TIME + HoleRules.SHIFT_COOLDOWN)
	return best


# --- Shift -----------------------------------------------------------------

const SHIFT_FREEZE := 1.0
const SHIFT_FREEZE_REACH := 14.0
## Kill moment: time scale and its length in real-time seconds.
const SHIFT_KILL_SLOWMO := 0.3
const SHIFT_KILL_SLOWMO_TIME := 0.4


## The player's role swap: small, fast, cannot be eaten, eats any hole it dives into.
func _player_shift() -> void:
	if not running or attract or get_tree().paused or not player.start_shift():
		return
	# Shift found before the lesson began: no lesson (unless `--tutorial` forces it).
	if _tut == 1 and not OS.get_cmdline_user_args().has("--tutorial"):
		_end_tutorial()
	if _tut == 2:
		_tut = 3
		Engine.time_scale = 1.0
		hud.notice(tr("TUT_DIVE2"), 3.0)
	else:
		hud.notice(tr("SHIFT_ACTIVE"), 1.2)
	hud.flash(Powerup.COLORS[Powerup.Kind.SHIFT])
	GameState.vibrate(60)
	_add_shake(0.3)
	Sfx.play("shift")
	_shift_fx(player)
	if _hint_shown:
		_hint_shown = false
		hud.hide_shift_hint()
		Save.set_setting("shift_hint_done", true)


## The world-side Shift effects: the ring wave and nearby bots freezing.
func _shift_fx(h: Hole) -> void:
	_shift_wave(h)
	# Bots close by freeze for a moment in surprise, then run.
	for o in holes:
		if o != h and o.alive and o.controller is BotAI \
				and o.position.distance_to(h.position) < SHIFT_FREEZE_REACH + o.radius:
			(o.controller as BotAI).freeze(SHIFT_FREEZE)


## A bot used its Shift: the same world effects, no HUD.
func bot_shifted(h: Hole) -> void:
	_shift_fx(h)
	if not attract and h.position.distance_to(player.position) < 45.0 + player.radius * 4.0:
		Sfx.play("shift")


## Smoke runs: the bot-driven player shifts when a hole it could dive into is close.
func _autoplay_wants_shift() -> bool:
	if mode == GameState.Mode.SOLO or not player.shift_ready():
		return false
	for o in holes:
		if o != player and o.alive and o.can_be_eaten() \
				and o.position.distance_to(player.position) < o.radius + 10.0:
			return true
	return false


## Brief slow motion with a zoom-in when the player's Shift swallows a hole.
func _shift_kill_slowmo() -> void:
	if not running or GameState.autoplay or Engine.time_scale != 1.0:
		return
	Engine.time_scale = SHIFT_KILL_SLOWMO
	var base_fov := camera.fov
	var tw := create_tween()
	tw.tween_property(camera, "fov", base_fov - 6.0, 0.08)
	tw.tween_property(camera, "fov", base_fov, 0.3)
	# Real-time timer: restores the clock even though the tree now runs slower.
	get_tree().create_timer(SHIFT_KILL_SLOWMO_TIME, true, false, true).timeout.connect(
		func(): Engine.time_scale = 1.0)


## The swallowed hole implodes: a bigger ring, a boom and a shockwave that
## cracks buildings and throws things around the spot.
func _shift_blast(victim: Hole) -> void:
	if attract:
		return
	var reach := HoleRules.blast_reach(victim.radius)
	_ring(victim.position, victim.radius + 0.5, reach, Powerup.COLORS[Powerup.Kind.SHIFT])
	demolition.blast(victim.position, reach)
	if victim.position.distance_to(player.position) < 45.0 + player.radius * 4.0:
		Sfx.play("boom", randf_range(0.85, 1.0), -2.0, 300)
		_add_shake(0.5)


## A ring that runs out over the ground from the hole.
func _shift_wave(h: Hole) -> void:
	_ring(h.position, h.radius + 0.5, h.radius + 0.5 + SHIFT_FREEZE_REACH, Powerup.COLORS[Powerup.Kind.SHIFT])


func _ring(at: Vector3, r0: float, r1: float, color: Color) -> void:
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
	add_child(wave)
	wave.position = at + Vector3(0, 0.2, 0)
	wave.scale = Vector3(r0, 0.3, r0)
	var tw := create_tween().set_parallel()
	tw.tween_property(wave, "scale", Vector3(r1, 0.3, r1), 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.5).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(wave.queue_free)


# --- Leader crown ----------------------------------------------------------

func _crown_step() -> void:
	if _leader != null and not _leader.alive:
		_set_leader(null)
	if GameState.match_time() + _time_bonus - time_left < HoleRules.CROWN_MIN_TIME:
		return
	var top: Hole = null
	for h in holes:
		if h.alive and (top == null or h.points > top.points):
			top = h
	if top != null and top != _leader \
			and HoleRules.takes_crown(top.points, _leader.points if _leader else 0):
		_set_leader(top)
	_crown_notices()


func _set_leader(h: Hole) -> void:
	if _leader:
		_leader.set_crown(false)
	_leader = h
	_crown_taken = h == player
	if h:
		h.set_crown(true)


## Never over another notice or the Shift lesson.
func _crown_notices() -> void:
	if _leader == null or not player.alive or _tut == 2 or _tut == 3 or hud.notice_busy():
		return
	if _crown_taken:
		_crown_taken = false
		hud.notice(tr("CROWN_YOURS"), 2.0)
	elif _crown_hint and _leader != player:
		_crown_hint = false
		hud.notice(tr("CROWN_HINT"), 3.0)
		if not GameState.autoplay:
			Save.set_setting("crown_hint_seen", true)


# --- Holes vs holes --------------------------------------------------------

func _holes_step() -> void:
	for a in holes:
		if not a.alive:
			continue
		for b in holes:
			if b == a or not b.alive:
				continue
			var d := Vector2(a.position.x - b.position.x, a.position.z - b.position.z).length()
			if not b.can_be_eaten():
				continue
			if a.is_shifted():
				if HoleRules.can_shift_eat(a.radius, b.radius, d):
					_eat_hole(a, b)
			elif HoleRules.can_eat_hole(a.radius, b.radius, d):
				_eat_hole(a, b)


func _eat_hole(a: Hole, b: Hole) -> void:
	var shifted := a.is_shifted()
	if shifted:
		a.holes_eaten_shifted += 1
	var base := maxi(5, b.points / 2)
	# Bounty: only the player, only for the crowned hole.
	var crowned := a == player and b == _leader
	var bounty := HoleRules.bounty(a.points, b.points) if crowned else 0
	a.add_points(base)
	# Swap chain: the player's shift kills in quick succession pay extra.
	var chain_bonus := 0
	if shifted and a == player:
		_shift_chain += 1
		_shift_chain_max = maxi(_shift_chain_max, _shift_chain)
		_shift_chain_timer = HoleRules.SHIFT_CHAIN_WINDOW
		chain_bonus = HoleRules.chain_bonus(base, _shift_chain)
		if chain_bonus > 0:
			a.add_points(chain_bonus)
			hud.feed(tr("FEED_CHAIN") % _shift_chain, a.color)
	b.set_alive(false)
	if b == _leader:
		_set_leader(null)
	if crowned:
		a.leaders_eaten += 1
	if bounty > 0:
		a.add_points(bounty)
		hud.feed(tr("FEED_BOUNTY") % a.hole_name, Hole.CROWN_COLOR)
	if shifted:
		_shift_blast(b)
		if a == player and b == _tut_target and _tut == 3:
			_end_tutorial()
			hud.notice(tr("TUT_DONE"), 3.0)
	hud.feed(tr("FEED_SHIFT" if shifted else "FEED_EAT") % [a.hole_name, b.hole_name], a.color)
	if shifted and a == player and mode == GameState.Mode.CLASSIC and b.controller is BotAI:
		# The bot comes back in a few seconds and hunts the player for a while.
		(b.controller as BotAI).mark_revenge(player)
		hud.feed(tr("FEED_REVENGE") % b.hole_name, b.color)
	if _me(a):
		hud.notice(tr("SHIFT_EAT" if shifted else "ATE_HOLE") % b.hole_name, 1.5)
		GameState.vibrate(80)
		Sfx.play("eat_hole")
		_add_shake(0.6)
		_popup(a, "+%d" % base, Color("80ed99"))
		if chain_bonus > 0:
			_popup(a, "+%d" % chain_bonus, Powerup.COLORS[Powerup.Kind.SHIFT])
		if shifted:
			_shift_kill_slowmo()
		if bounty > 0:
			hud.notice(tr("BOUNTY") % bounty, 2.0)
			_popup(a, "+%d" % bounty, Hole.CROWN_COLOR)
			Sfx.play("bounty")
	if _me(b):
		# The player is gone: the chain is broken.
		_shift_chain = 0
		Sfx.play("eaten")
		GameState.vibrate(200)
		_add_shake(0.8)
	if mode == GameState.Mode.CLASSIC:
		b.respawn_timer = RESPAWN_TIME
		b.set_points(b.points / 2)
		if _me(b):
			hud.notice(tr("EATEN_RESPAWN"), RESPAWN_TIME)
	elif _me(b):
		hud.notice(tr("ELIMINATED"), 3.0)


func _respawn(h: Hole) -> void:
	for attempt in 12:
		var p := Vector3(randf_range(-bound, bound) * 0.8, 0, randf_range(-bound, bound) * 0.8)
		var safe := true
		for o in holes:
			if o != h and o.alive and o.position.distance_to(p) < o.radius + 20.0:
				safe = false
				break
		if safe or attempt == 11:
			h.position = p
			break
	h.snap_radius()
	h.reset_physics_interpolation()
	h.set_alive(true)
	Sfx.play("pop", randf_range(0.9, 1.1), 0.0 if h == player else -8.0, 150)


func _zone_step(delta: float) -> void:
	var t := 1.0 - clampf(time_left / GameState.match_time(), 0.0, 1.0)
	zone_radius = lerpf(zone_start, 18.0, clampf(t / 0.8, 0.0, 1.0))
	for h in holes:
		if not h.alive:
			continue
		if Vector2(h.position.x, h.position.z).length() > zone_radius:
			# Shift protects from the zone: the clock stops while shifted.
			if h.is_shifted():
				continue
			h.out_of_zone += delta
			if h == player and int(h.out_of_zone * 2.0) != int((h.out_of_zone - delta) * 2.0):
				hud.notice(tr("ZONE_WARNING"), 0.6)
			if h.out_of_zone > ZONE_OUT_LIMIT:
				h.set_alive(false)
				hud.feed(tr("FEED_ZONE") % h.hole_name, h.color)
				if h == player:
					hud.notice(tr("ELIMINATED"), 3.0)
					Sfx.play("eaten")
		else:
			h.out_of_zone = 0.0


# --- Queries used by bots --------------------------------------------------

func clamp_to_play_area(p: Vector3) -> Vector3:
	p.x = clampf(p.x, -bound, bound)
	p.z = clampf(p.z, -bound, bound)
	if mode == GameState.Mode.BATTLE:
		var flat := Vector2(p.x, p.z)
		var lim := maxf(zone_radius - 6.0, 4.0)
		if flat.length() > lim:
			flat = flat.normalized() * lim
			p = Vector3(flat.x, 0, flat.y)
	return p


func find_threat(me: Hole, reach: float) -> Hole:
	if mode == GameState.Mode.SOLO:
		return null
	# The bot's own shield or shift protects it from being eaten, but the bigger
	# holes around it stay threats (it can still be pushed into the zone, or the
	# shield can run out). So always look for something that is big enough.
	var best: Hole = null
	var best_d := reach
	for o in holes:
		if o == me or not o.alive:
			continue
		var d := o.position.distance_to(me.position) - o.radius
		if o.is_shifted():
			# A shifted hole eats anything: keep a wider berth from it.
			d -= 4.0
		elif o.radius <= me.radius * HoleRules.EAT_HOLE_RATIO:
			continue
		if d < best_d:
			best_d = d
			best = o
	return best


func find_prey(me: Hole, reach: float) -> Hole:
	if mode == GameState.Mode.SOLO:
		return null
	var best: Hole = null
	var best_d := reach
	for o in holes:
		if o == me or not o.alive or not o.can_be_eaten():
			continue
		if not me.is_shifted() and me.radius <= o.radius * HoleRules.EAT_HOLE_RATIO:
			continue
		var d := o.position.distance_to(me.position)
		if d < best_d:
			best_d = d
			best = o
	return best


## Bots must not chase food outside the shrinking Battle zone.
func _food_in_play(p: Vector3) -> bool:
	return mode != GameState.Mode.BATTLE or HoleRules.in_zone_limit(p.x, p.z, zone_radius)


## Position of the best-value food that fits (or that can be broken up and partly
## eaten), or null. `prefer_breakables` keeps bots from digging into buildings
## for single chunks when ordinary food is close by.
func find_food(me: Hole, reach: float, prefer_breakables := false) -> Variant:
	reach = minf(reach, 45.0)
	var best: Variant = null
	var best_score := 0.0
	for p in powerups:
		var pd := Vector2(p.position.x - me.position.x, p.position.z - me.position.z).length()
		if pd < reach and not Powerup.is_instant(p.kind) and not me.has_effect(p.kind) and _food_in_play(p.position):
			var ps := 80.0 / (pd + 4.0) * (1.3 if p.kind == Powerup.Kind.SHIELD else 1.0)
			if ps > best_score:
				best_score = ps
				best = Vector3(p.position.x, 0, p.position.z)
	var zoned := mode == GameState.Mode.BATTLE
	for bucket in _cells_around(me.position, reach):
		for e: Edible in bucket:
			if e.falling_into != null:
				continue
			var d := e.position.distance_to(me.position)
			if d > reach or (zoned and not _food_in_play(e.position)):
				continue
			var score := 0.0
			if HoleRules.fits(e.fit_size, me.radius):
				score = float(e.points) / (d + 4.0)
			elif e.breakable and demolition.can_fracture(e, me, d):
				# Big building, but a chunk of it fits: bots smash into it and eat
				# whatever piece falls in range. Worth a fraction of the whole.
				score = float(e.points) / (d + 4.0) * (0.75 if prefer_breakables else 0.45)
				if not prefer_breakables:
					# Never make a bot walk further for a single chunk than for
					# plain food of the same value.
					score = minf(score, float(e.points) / (d + 12.0))
			if score > best_score:
				best_score = score
				best = Vector3(e.position.x, 0, e.position.z)
	return best


# --- Rendering / HUD -------------------------------------------------------

func _update_ground() -> void:
	# Reused arrays: this runs every physics tick and must not allocate.
	var n := 0
	for h in holes:
		if not h.alive or n >= MAX_HOLES:
			continue
		_ground_pos[n] = Vector4(h.position.x, h.position.z, h.radius, 0)
		var c := (Powerup.COLORS[Powerup.Kind.SHIFT] as Color if h.is_shifted() else h.color).srgb_to_linear()
		_ground_cols[n] = Vector4(c.r, c.g, c.b, h.pattern)
		n += 1
	for i in range(n, MAX_HOLES):
		_ground_pos[i] = Vector4.ZERO
		_ground_cols[i] = Vector4.ZERO
	ground_mat.set_shader_parameter("holes", _ground_pos)
	ground_mat.set_shader_parameter("hole_colors", _ground_cols)
	ground_mat.set_shader_parameter("hole_count", n)
	if mode == GameState.Mode.BATTLE:
		ground_mat.set_shader_parameter("zone", Vector3(0, 0, zone_radius))


func _alive_count() -> int:
	var n := 0
	for h in holes:
		if h.alive:
			n += 1
	return mini(n, MAX_HOLES)


func _ranking() -> Array[Hole]:
	var r: Array[Hole] = holes.duplicate()
	r.sort_custom(func(a: Hole, b: Hole): return a.points > b.points)
	return r


func _on_player_level(level: int) -> void:
	if attract:
		return
	hud.notice(tr("LEVEL_UP") % level, 1.0)
	Sfx.play("level", 1.0, 0.0, 300)


func _update_hud() -> void:
	if hud == null:
		return
	hud.set_time(time_left)
	hud.set_level(player.level, HoleRules.level_progress(player.points))
	hud.set_effects(player.effects)
	hud.set_combo(player.combo)
	if mode == GameState.Mode.BATTLE and player.alive and player.out_of_zone > 0.0:
		hud.set_zone(maxf(ZONE_OUT_LIMIT - player.out_of_zone, 0.0))
	else:
		hud.set_zone(-1.0)
	match mode:
		GameState.Mode.SOLO:
			hud.set_info(tr("CITY_EATEN") % _percent())
		GameState.Mode.BATTLE:
			hud.set_info(tr("ALIVE") % _alive_count())
	if mode == GameState.Mode.SOLO:
		hud.set_board([])
		return
	var rows := []
	var rank := _ranking()
	for i in rank.size():
		var h := rank[i]
		if i < 4 or h == player:
			rows.append({"place": i + 1, "name": h.hole_name, "points": h.points, "color": h.color, "me": h == player,
				"crown": h == _leader})
	hud.set_board(rows)


func _percent() -> float:
	# By value, not by item count: a skyscraper is worth more than a pedestrian.
	return minf(100.0, 100.0 * eaten_points / maxf(total_points, 1))


## Highlights of the match for the results screen: the biggest single item,
## the longest combo and swap chain (each only when worth mentioning).
func _append_highlights(lines: Array) -> void:
	if _best_item > 0:
		lines.append(tr("BEST_ITEM") % _best_item)
	if player.best_combo >= 2:
		lines.append(tr("BEST_COMBO") % player.best_combo)
	if _shift_chain_max >= 2:
		lines.append(tr("BEST_CHAIN") % _shift_chain_max)
	if player.leaders_eaten > 0:
		lines.append(tr("LEADERS_EATEN") % player.leaders_eaten)


## Shift summary for the results screen (holes eaten in Shift needs rivals,
## but the used-Shifts line is useful in Solo and the Daily too).
func _append_shift_stats(lines: Array) -> void:
	if player.shifts_used > 0:
		lines.append(tr("SHIFT_USED") % player.shifts_used)
		if player.holes_eaten_shifted > 0:
			lines.append(tr("SHIFT_KILLS") % player.holes_eaten_shifted)


# --- End of match ----------------------------------------------------------

func _check_end() -> void:
	if attract:
		return
	var over := time_left <= 0.0
	if mode == GameState.Mode.BATTLE:
		over = over or not player.alive or _alive_count() <= 1
	if over:
		_finish()


func _finish() -> void:
	Engine.time_scale = 1.0
	running = false
	for h in holes:
		h.move_dir = Vector2.ZERO
	_update_hud()
	# Smoke runs must not touch the player's records; --save-run is for testing them.
	var save := not GameState.autoplay or "--save-run" in OS.get_cmdline_user_args()
	var stats_before := Skins.current_stats()
	var ach_before := Achievements.current_stats()
	var key := GameState.record_key()
	var lines := []
	var title := tr("TIME_UP")
	var record := false
	match mode:
		GameState.Mode.SOLO:
			var pct := snappedf(_percent(), 0.1)
			if GameState.daily:
				title = tr("DAILY_DONE")
			lines.append(tr("CITY_EATEN") % pct)
			if GameState.daily_mod() != DailyMods.Kind.NONE:
				lines.append(tr("DAILY_TWIST") % tr(DailyMods.NAMES[GameState.daily_mod()]))
			lines.append(SoloGoals.progress_line(pct))
			lines.append(tr("POINTS") % player.points)
			_append_shift_stats(lines)
			if save:
				record = Save.submit_record(key, pct)
				if GameState.daily:
					if DailyMods.counts_for_solo(GameState.daily_mod()):
						Save.submit_record("solo", pct)
					var next := DailyDate.streak_after(int(Save.get_setting("daily_last", 0)),
						int(Save.get_setting("daily_streak", 1)), GameState.daily_seed(), GameState.today())
					if not next.is_empty():
						Save.set_setting("daily_streak", next.streak)
						Save.set_setting("daily_last", next.last)
						Save.submit_record("best_daily_streak", next.streak)
					if player.shifts_used > 0:
						Save.add_counter(GameState.daily_shifts_key(), player.shifts_used)
		GameState.Mode.CLASSIC:
			var place := _ranking().find(player) + 1
			title = tr("YOU_WIN") if place == 1 else tr("PLACE") % place
			lines.append(tr("POINTS") % player.points)
			_append_shift_stats(lines)
			if save:
				record = Save.submit_record(key, player.points)
		GameState.Mode.BATTLE:
			var place := 1
			if player.alive:
				for h in holes:
					if h != player and h.alive and h.points > player.points:
						place += 1
			else:
				# An eliminated player never wins, even if the last rival fell in the same tick.
				place = maxi(_alive_count() + 1, 2)
			title = tr("YOU_WIN") if place == 1 else tr("PLACE") % place
			lines.append(tr("POINTS") % player.points)
			_append_shift_stats(lines)
			if save:
				if place == 1:
					Save.add_counter("battle_wins")
				record = Save.submit_record(key, player.points)
	if record:
		lines.append(tr("NEW_RECORD"))
	lines.append(tr("EATEN_COUNT") % eaten_count)
	_append_highlights(lines)
	if save:
		Save.add_counter("total_eaten", eaten_count)
		Save.add_counter("matches")
		Save.add_counter("matches_" + GameState.mode_key())
		Save.add_counter("time_played", maxi(1, int(round(GameState.match_time() + _time_bonus - time_left))))
		if player.holes_eaten_shifted > 0:
			Save.add_counter("shift_kills", player.holes_eaten_shifted)
		if player.leaders_eaten > 0:
			Save.add_counter("leaders_eaten", player.leaders_eaten)
		var missions := DailyMissions.for_seed(GameState.daily_seed())
		var done_before := GameState.missions_mask()
		var match_stats := {"eaten": eaten_count, "combo": player.best_combo,
			"shift_kills": player.holes_eaten_shifted, "powerups": player.powerups_taken,
			"points": player.points, "shifts": player.shifts_used, "leaders": player.leaders_eaten}
		var done_now := done_before | DailyMissions.met_mask(missions, match_stats)
		# A newer day's mask is already stored: this late result leaves it alone.
		if DailyDate.is_superseded(int(Save.get_setting("missions_day", 0)), GameState.daily_seed(), GameState.today()):
			done_now = done_before
		var fresh := DailyMissions.newly_done(done_before, done_now)
		if fresh != 0:
			Save.set_setting("missions_day", GameState.daily_seed())
			Save.set_setting("missions_mask", done_now)
			for i in missions.size():
				if DailyMissions.is_done(fresh, i):
					Save.add_counter("missions_done")
					lines.append(tr("MISSION_DONE") % (tr(missions[i].text) % missions[i].need))
		lines.append_array(GameState.submit_weekly(match_stats))
		var before := Skins.unlocked_set(stats_before)
		for i in Skins.unlocked_set(Skins.current_stats()):
			if not before.has(i):
				lines.append(tr("NEW_SKIN") % tr(Skins.get_skin(i).name))
		for i in Achievements.new_set(ach_before, Achievements.current_stats()):
			var ach_name := Achievements.name_of(i)
			lines.append(tr("NEW_ACHIEVEMENT") % ach_name)
			GameState.pending_achievements.append(ach_name)
	if not GameState.daily:
		lines.append(tr("MAP_SEED") % GameState.map_seed)
	Sfx.music("")
	Sfx.play("end")
	var letter := ShareCode.letter_for(GameState.mode_key(), GameState.daily)
	var shared_score := int(round(snappedf(_percent(), 0.1) * 10.0)) if mode == GameState.Mode.SOLO else player.points
	var code := ShareCode.encode(letter, GameState.map_seed, shared_score)
	var share_text := tr("SHARE_MESSAGE") % [ShareCode.score_text(letter, shared_score), code]
	hud.show_results(title, lines, share_text)
	var all_powerups := 0
	var bot_shifts := 0
	for h in holes:
		all_powerups += h.powerups_taken
		if h != player:
			bot_shifts += h.shifts_used
	print("MATCH_END mode=%s points=%d eaten=%d/%d city=%.1f%% items=%d value=%d/%d level=%d powerups=%d/%d movers_left=%d flung=%d best_item=%d fractured=%d debris_peak=%d frame_ms=%.2f shifts=%d shift_eats=%d chain_max=%d bot_shifts=%d" % [key,
		player.points, eaten_count, total_count, _percent(), eaten_count, eaten_points, total_points, player.level, player.powerups_taken, all_powerups, movers.size(),
		_flung.size(), _best_item, demolition.fractured, demolition.debris_peak, _frame_ms_sum / maxf(_frames, 1),
		player.shifts_used, player.holes_eaten_shifted, _shift_chain_max, bot_shifts])
	if GameState.autoplay:
		get_tree().quit()
