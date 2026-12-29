class_name Game
extends Node3D
## Match controller: builds the world, runs the swallow physics,
## holes vs holes, bots and the game modes.
## With `attract = true` it is the main menu background: a small city, one bot,
## no HUD, no sound, a slowly orbiting camera.

signal attract_finished

const GROUND_LAYER := 1
const EDIBLE_LAYER := 2
const CELL := 8.0
## Cars and loose things may leave their cell by this much before _rebin().
const CELL_SLACK := 5.0
const NO_EDIBLES := []
const MAX_HOLES := 16
const RESPAWN_TIME := 3.0
## Ticks a hole waits for a model to be cut before the thing falls in whole.
const BREAK_WAIT_TICKS := 180
const ZONE_OUT_LIMIT := 4.0
const ATTRACT_TIME := 90.0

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
var world_env: Environment
var ground_mat: ShaderMaterial
var world: Node3D

var grid := {}            # Vector2i -> Array[Edible]
var _cell_extent := {}    # Vector2i -> widest thing ever in that cell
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
var _player_bot: BotAI = null
var half_extent := 100.0
var _flung := {}          # diagnostics: objects thrown into the air
var attract := false
var _attract_time := 0.0
var _orbit := 0.0
var _last_tick := -1
var _best_item := 0
var demolition: Demolition
## Only on the Railway theme.
var train: Train = null
## Where the streets end to the east: the quay wall of the Port theme (water
## lies beyond it) or the perimeter road of the Airport.
var port_edge := INF
## Only on the Airport theme.
var runway: RunwayPlane = null
var _last_tick_us := 0
## Breakables that reached a hole this tick: [edible, hole, whole_fits].
var _breaking: Array = []
var _frame_ms_sum := 0.0
var _frames := 0
## The one-time "press SHIFT" hint is up (first ever match).
var _hint_shown := false
## Player shift kills in quick succession (see HoleRules.SHIFT_CHAIN_WINDOW).
var _shift_chain := 0
var _shift_chain_timer := 0.0
var _shift_chain_max := 0
var _time_bonus := 0.0
var _ground_pos := PackedVector4Array()
var _ground_cols := PackedVector4Array()
var _low_fps_monitor := GraphicsQuality.LowFpsMonitor.new()
## The parts of the match, each with its own state.
var stage := MatchStage.new(self)
var traffic := Traffic.new(self)
var field := PowerupField.new(self)
var fx := MatchFx.new(self)
var see_through := SeeThrough.new(self)
var lesson := ShiftLesson.new(self)
var crown := LeaderCrown.new(self)
var results := MatchResults.new(self)
var ghost := GhostReplay.new(self)
var events := MatchEvents.new(self)
var weather := MatchWeather.new(self)
var storm := MatchStorm.new(self)
var team := TeamPlay.new(self)
var goal := ChallengeGoal.new(self)
var perk := MatchPerk.new(self)
var explosions := Explosions.new(self)
var replay := MatchReplay.new(self)


func _ready() -> void:
	mode = GameState.Mode.SOLO if attract else GameState.mode
	# Every route into a match (and Play again) passes here.
	if not attract:
		GameState.begin_match_day()
	_ground_pos.resize(MAX_HOLES)
	_ground_cols.resize(MAX_HOLES)
	time_left = GameState.match_time()
	GameState.graphics_changed.connect(stage.apply_graphics)
	stage.build_environment()
	var blocks := _blocks()
	var half := CityGen.map_extent(blocks) / 2.0
	bound = half - 2.0
	half_extent = half
	stage.build_ground(half)
	stage.apply_graphics()
	demolition = Demolition.new()
	demolition.game = self
	add_child(demolition)
	_spawn_city(randi() % 1000000 if attract else GameState.resolve_seed(), blocks)
	explosions.setup(events.seed_value, blocks)
	_spawn_holes()
	crown.enabled = not attract and mode != GameState.Mode.SOLO and mode != GameState.Mode.TEAM and not GameState.daily
	crown.hint = crown.enabled and not Save.get_setting("crown_hint_seen", false)
	if mode == GameState.Mode.BATTLE:
		zone_start = half * 1.45
		zone_radius = zone_start
	var mod := DailyMods.Kind.NONE if attract else GameState.daily_mod()
	for i in (2 if attract else DailyMods.powerup_count(field.POWERUP_COUNT, mod)):
		field.spawn()
	fx.make_popups()
	running = true
	if attract:
		return

	Sfx.music("match")
	fx.make_bursts()
	events.setup()
	weather.setup(events.seed_value)
	storm.setup(events.seed_value)
	if GameState.trail != Cosmetics.Trail.NONE:
		var trail := PlayerTrail.new()
		add_child(trail)
		trail.setup(GameState.trail, player, camera)
	SkinLooks.attach(self, player)
	if mod == DailyMods.Kind.HEAD_START:
		player.set_points(HoleRules.points_for_level(DailyMods.start_level(mod)))
		player.snap_radius()
	perk.apply()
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
	ghost.start()
	perk.announce()
	WarmUp.run(self)
	if mod != DailyMods.Kind.NONE:
		hud.notice(tr(DailyMods.NAMES[mod]) + ": " + tr(DailyMods.DESCS[mod]), 4.0)
	# `--tutorial` forces the lesson (dev/smoke) even if it was already seen.
	var force_lesson := OS.get_cmdline_user_args().has("--tutorial")
	if force_lesson or (not GameState.autoplay and not Save.get_setting("shift_hint_done", false)):
		_hint_shown = true
		hud.show_shift_hint()
		# Shift needs rivals: the lesson only runs where there are bots.
		if mode != GameState.Mode.SOLO:
			lesson.stage = 1
	for arg in OS.get_cmdline_user_args():
		# With --replay the frame is taken inside the replay (ReplayPlayer).
		if arg.begins_with("--screenshot=") and not "--replay" in OS.get_cmdline_user_args():
			_take_screenshot(arg.trim_prefix("--screenshot="))


func _blocks() -> int:
	return 2 if attract else GameState.city_blocks()


func _theme() -> int:
	return GameState.map_theme if attract else GameState.match_theme()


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
			if replay.playing():
				replay.stop()
			elif hud.has_results():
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


func _spawn_city(seed_value: int, blocks: int) -> void:
	events.seed_value = seed_value
	var factory := EdibleFactory.new()
	factory.night = _theme() == GameState.MapTheme.NIGHT
	factory.set_theme(_theme())
	# Night and Winter keep the dense city layout; they only recolour it.
	var layout_theme := 0 if _theme() in [GameState.MapTheme.NIGHT, GameState.MapTheme.WINTER] else _theme()
	if _theme() == GameState.MapTheme.PORT:
		port_edge = PortRules.water_x(blocks)
	elif _theme() == GameState.MapTheme.AIRPORT:
		port_edge = AirportRules.road_edge(blocks)
	var holders := {}   # ground position of a spec -> what others are stacked on
	for spec in CityGen.generate(seed_value, blocks, layout_theme):
		var e := factory.build(spec)
		if not PortStacks.link(e, spec.on, holders) if spec.has("on") else _overlaps_existing(e):
			e.free()
			continue
		if spec.has("base"):
			holders[spec.p] = e
		world.add_child(e)
		_grid_add(e)
		demolition.prepare(e)
		total_points += e.points
		total_count += 1
		if e.moving:
			traffic.add_mover(e)
	traffic.sort_lanes()
	if _theme() == GameState.MapTheme.RAILWAY:
		train = Train.new()
		train.setup(self, factory, blocks)
	elif _theme() == GameState.MapTheme.AIRPORT and not attract:
		runway = RunwayPlane.new()
		runway.setup(self, factory, blocks)


func _spawn_holes() -> void:
	var count := 1 if mode == GameState.Mode.SOLO else 1 + GameState.bot_count
	if mode == GameState.Mode.TEAM:
		count = team.hole_count()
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
		if mode == GameState.Mode.TEAM:
			team.assign(h, i, skin.color)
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
	# Nobody starts on the airfield: its perimeter road is as far east as it gets.
	if _theme() == GameState.MapTheme.AIRPORT:
		p.x = minf(p.x, AirportRules.field_x(_blocks()) - CityGen.ROAD / 2.0)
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
	if e.extent > _cell_extent.get(e.cell, 0.0):
		_cell_extent[e.cell] = e.extent


func _grid_remove(e: Edible) -> void:
	if grid.has(e.cell):
		grid[e.cell].erase(e)


## Cells with something a hole of radius `r` and magnet radius `mr` may touch.
## Big things reach out of their cell, so each cell knows its widest one.
func _cells_in_reach(p: Vector3, r: float, mr: float) -> Array:
	var out := []
	var far := maxf(r + 11.0, mr + 2.0)
	var a := _cell_of(p - Vector3(far, 0, far))
	var b := _cell_of(p + Vector3(far, 0, far))
	for x in range(a.x, b.x + 1):
		var dx := maxf(maxf(x * CELL - p.x, p.x - (x + 1) * CELL), 0.0)
		for z in range(a.y, b.y + 1):
			var c := Vector2i(x, z)
			var bucket: Array = grid.get(c, NO_EDIBLES)
			if bucket.is_empty():
				continue
			var dz := maxf(maxf(z * CELL - p.z, p.z - (z + 1) * CELL), 0.0)
			var reach := maxf(r + float(_cell_extent[c]) * 0.5 + 0.3, mr) + CELL_SLACK
			if dx * dx + dz * dz <= reach * reach:
				out.append(bucket)
	return out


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
	fx.vibrate_cooldown -= delta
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
		elif _respawns():
			h.respawn_timer -= delta
			if h.respawn_timer <= 0.0:
				_respawn(h)

	if lesson.stage > 0 and lesson.stage < 4:
		lesson.step(delta)
	traffic.step(delta)
	demolition.prebuild_step()
	field.step(delta)
	events.step(delta)
	weather.step(delta)
	storm.step(delta)
	_swallow_step()
	explosions.step(delta)
	if not attract:
		_tick_sound()
	_falling_step()
	if mode != GameState.Mode.SOLO:
		_holes_step()
	if mode == GameState.Mode.BATTLE:
		_zone_step(delta)
	if crown.enabled:
		crown.step()

	_rebin_timer -= delta
	if _rebin_timer <= 0.0:
		_rebin_timer = 0.5
		_rebin()
		demolition.tick()

	# Diagnostics: average time per physics tick, engine physics included.
	var now := Time.get_ticks_usec()
	if _last_tick_us > 0:
		_frame_ms_sum += (now - _last_tick_us) / 1000.0
		_frames += 1
	_last_tick_us = now
	ghost.step(delta)
	replay.step(delta)
	_check_end()


func _process(delta: float) -> void:
	if player == null:
		return
	var focus := player.get_global_transform_interpolated().origin
	_update_ground()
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
	var pitch := deg_to_rad(stage.CAM_PITCH)
	var target := focus + Vector3(0, sin(pitch) * d, cos(pitch) * d)
	if camera.position == Vector3.ZERO:
		camera.position = target
	else:
		camera.position = camera.position.lerp(target, 1.0 - exp(-6.5 * delta))
	sun.directional_shadow_max_distance = d * 1.6
	see_through.step(delta, focus)
	fx.shake = maxf(fx.shake - delta * 1.6, 0.0)
	if fx.debris_gain_timer > 0.0:
		fx.debris_gain_timer -= delta
		if fx.debris_gain_timer <= 0.0 and fx.debris_gain > 0:
			fx.popup(player, "+%d" % fx.debris_gain, player.color.lightened(0.5) if fx.debris_gain < 50 else Color("ffd60a"))
			fx.debris_gain = 0
	var amp := fx.shake * fx.shake * (0.6 + player.radius * 0.08) if GameState.shake else 0.0
	camera.h_offset = randf_range(-amp, amp)
	camera.v_offset = randf_range(-amp, amp)
	if running:
		_update_pointers()
		hud.set_shift(player.shift_ready(), player.shift_cooldown, player.is_shifted(),
			player.effects.get(Powerup.Kind.SHIFT, 0.0), player.shift_duration())
		_performance_hint(delta)
	_hud_timer -= delta
	if _hud_timer <= 0.0 and running:
		_hud_timer = 0.2
		_update_hud()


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
		if o == player or not o.alive or player.is_ally(o):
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
		found.append({"p": p, "a": dir.angle(), "c": c, "d": dist, "t": c == Color("ff4d6d"), "crown": o == crown.leader})
	found.sort_custom(func(a, b): return a.d < b.d)
	hud.set_pointers(events.add_pointer(found.slice(0, 4)))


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


## Half size of the ground on screen (see ViewRules); everything in the menu.
func view_reach() -> Vector2:
	if attract:
		return Vector2(half_extent, half_extent) * 2.0
	var screen := get_viewport().get_visible_rect().size
	return ViewRules.ground_reach(24.0 + player.radius * 5.5, screen.x / maxf(screen.y, 1.0))


func _swallow_step() -> void:
	for h in holes:
		# A shifted hole eats no city (and its magnet does not pull).
		if not h.alive or h.is_shifted():
			continue
		var r := h.radius
		var hp := h.position
		var mr := h.magnet_radius()
		var ms := h.magnet_strength()
		for bucket in _cells_in_reach(hp, r, mr):
			for e: Edible in bucket:
				if e.falling_into != null:
					continue
				# Most things around are out of reach: drop them first.
				var at := e.position
				var dx := at.x - hp.x
				var dz := at.z - hp.z
				var reach := maxf(r + e.extent * 0.5 + 0.3, mr)
				var d2 := dx * dx + dz * dz
				if d2 > reach * reach:
					continue
				var d := sqrt(d2)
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
				if e.moving and (Train.is_car(e) or RunwayPlane.is_plane(e)) and not TrainRules.under_car(dx, dz, r, e.extent) \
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
		traffic.movers.erase(e)
		e.freeze = false
		if was_moving:
			e.linear_velocity = e.transform.basis.z * e.move_speed
		awake[e] = true
		# A chunk thawed here (not by a blow-up) is not in Demolition's live list,
		# so nothing would settle and freeze it again.
		demolition.track(e)
		# Whatever is stacked on a whole thing (Port) comes down with it.
		if e.kind != "debris" and not e.supports.is_empty():
			demolition.release(e)
	e.sleeping = false


# --- Traffic ---------------------------------------------------------------


# --- Powerups --------------------------------------------------------------


## Coordinate of the nearest road centre line along one axis.
func _road_line(v: float) -> float:
	return roundf((v + half_extent - CityGen.ROAD / 2.0) / CityGen.PITCH) * CityGen.PITCH \
		- half_extent + CityGen.ROAD / 2.0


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
	var gained := 0
	if h and h.alive:
		# A shifted hole only finishes off things already falling in: they are
		# worth nothing, so they build no streak and give no credit towards the
		# city (the Solo medal and records are counted by value).
		var shifted := h.is_shifted()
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
			fx.eat_feedback(e, h, gained)
	if e.has_meta("event"):
		events.on_eaten(e, h)
	replay.on_eaten(e, h, gained)
	e.queue_free()


func _me(h: Hole) -> bool:
	return h == player and not attract


## Clock ticks during the last 10 seconds.
func _tick_sound() -> void:
	var s := int(ceil(time_left))
	if s <= 10 and s > 0 and s != _last_tick:
		_last_tick = s
		Sfx.play("tick", 1.0 if s > 3 else 1.3)


## Scales the visible meshes of a falling object (colliders stay untouched).
func _scale_meshes(e: Edible, k: float) -> void:
	for c in e.get_children():
		if c is Node3D and not (c is CollisionShape3D):
			if not c.has_meta("base_scale"):
				c.set_meta("base_scale", c.scale)
			c.scale = (c.get_meta("base_scale") as Vector3) * k


func _rebin() -> void:
	for e in traffic.movers.keys():
		if not is_instance_valid(e):
			traffic.movers.erase(e)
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
	if lesson.stage == 1 and not OS.get_cmdline_user_args().has("--tutorial"):
		lesson.end()
	if lesson.stage == 2:
		lesson.stage = 3
		Engine.time_scale = 1.0
		hud.notice(tr("TUT_DIVE2"), 3.0)
	else:
		hud.notice(tr("SHIFT_ACTIVE"), 1.2)
	hud.flash(Powerup.COLORS[Powerup.Kind.SHIFT])
	GameState.vibrate(60)
	fx.add_shake(0.3)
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
		if o != h and o.alive and not h.is_ally(o) and o.controller is BotAI \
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
		if o != player and o.alive and not player.is_ally(o) and o.can_be_eaten() \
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
	fx.ring(victim.position, victim.radius + 0.5, reach, Powerup.COLORS[Powerup.Kind.SHIFT])
	demolition.blast(victim.position, reach)
	if victim.position.distance_to(player.position) < 45.0 + player.radius * 4.0:
		Sfx.play("boom", randf_range(0.85, 1.0), -2.0, 300)
		fx.add_shake(0.5)


## A ring that runs out over the ground from the hole.
func _shift_wave(h: Hole) -> void:
	fx.ring(h.position, h.radius + 0.5, h.radius + 0.5 + SHIFT_FREEZE_REACH, Powerup.COLORS[Powerup.Kind.SHIFT])


# --- Leader crown ----------------------------------------------------------


# --- Holes vs holes --------------------------------------------------------

func _holes_step() -> void:
	for a in holes:
		if not a.alive:
			continue
		for b in holes:
			if b == a or not b.alive or a.is_ally(b):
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
	var crowned := a == player and b == crown.leader
	var bounty := HoleRules.bounty(a.points, b.points) if crowned else 0
	a.add_points(base)
	replay.on_hole_eaten(a, b, shifted, crowned)
	# Swap chain: the player's shift kills in quick succession pay extra.
	var chain_bonus := 0
	if shifted and a == player:
		_shift_chain += 1
		_shift_chain_max = maxi(_shift_chain_max, _shift_chain)
		_shift_chain_timer = perk.chain_window()
		chain_bonus = HoleRules.chain_bonus(base, _shift_chain)
		if chain_bonus > 0:
			a.add_points(chain_bonus)
			hud.feed(tr("FEED_CHAIN") % _shift_chain, a.color)
	b.set_alive(false)
	if b == crown.leader:
		crown.set_leader(null)
	if crowned:
		a.leaders_eaten += 1
	if bounty > 0:
		a.add_points(bounty)
		hud.feed(tr("FEED_BOUNTY") % a.hole_name, Hole.CROWN_COLOR)
	if shifted:
		_shift_blast(b)
		if a == player and b == lesson.target and lesson.stage == 3:
			lesson.end()
			hud.notice(tr("TUT_DONE"), 3.0)
	hud.feed(tr("FEED_SHIFT" if shifted else "FEED_EAT") % [a.hole_name, b.hole_name], a.color)
	if shifted and a == player and _respawns() and b.controller is BotAI:
		# The bot comes back in a few seconds and hunts the player for a while.
		(b.controller as BotAI).mark_revenge(player)
		hud.feed(tr("FEED_REVENGE") % b.hole_name, b.color)
	if _me(a):
		hud.notice(tr("SHIFT_EAT" if shifted else "ATE_HOLE") % b.hole_name, 1.5)
		GameState.vibrate(80)
		Sfx.play("eat_hole")
		fx.add_shake(0.6)
		fx.popup(a, "+%d" % base, Color("80ed99"))
		if chain_bonus > 0:
			fx.popup(a, "+%d" % chain_bonus, Powerup.COLORS[Powerup.Kind.SHIFT])
		if shifted:
			_shift_kill_slowmo()
		if bounty > 0:
			hud.notice(tr("BOUNTY") % bounty, 2.0)
			fx.popup(a, "+%d" % bounty, Hole.CROWN_COLOR)
			Sfx.play("bounty")
	if _me(b):
		# The player is gone: the chain is broken.
		_shift_chain = 0
		Sfx.play("eaten")
		GameState.vibrate(200)
		fx.add_shake(0.8)
	if _respawns():
		b.respawn_timer = RESPAWN_TIME
		b.set_points(b.points / 2)
		if _me(b):
			hud.notice(tr("EATEN_RESPAWN"), RESPAWN_TIME)
	elif _me(b):
		hud.notice(tr("ELIMINATED"), 3.0)


## Eaten holes come back in Classic and Team.
func _respawns() -> bool:
	return mode == GameState.Mode.CLASSIC or mode == GameState.Mode.TEAM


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
		if o == me or not o.alive or me.is_ally(o):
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
		if o == me or not o.alive or me.is_ally(o) or not o.can_be_eaten():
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
	# Teammates spread out: food next to where one is heading is worth less.
	var claims := team.claims_for(me)
	for p in field.powerups:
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
			if score > best_score and not claims.is_empty():
				score *= TeamRules.claim_factor(e.position.x, e.position.z, claims)
			if score > best_score:
				best_score = score
				best = Vector3(e.position.x, 0, e.position.z)
	return best


# --- Rendering / HUD -------------------------------------------------------

func _update_ground() -> void:
	# Every frame, at the place the hole is drawn at: with the plain physics
	# position the cut-out trembles against the camera on a fast screen.
	# Reused arrays: this must not allocate.
	var part := Engine.get_physics_interpolation_fraction() if running else 1.0
	var n := 0
	# Every pixel of the ground loops over these: leave out holes off screen.
	var reach := view_reach()
	for i in holes.size():
		var h := holes[i]
		if not h.alive or n >= MAX_HOLES:
			continue
		var pad := h.radius * 1.4 + 6.0
		if absf(h.position.x - player.position.x) > reach.x + pad \
				or absf(h.position.z - player.position.z) > reach.y + pad:
			continue
		var at := h.get_global_transform_interpolated().origin
		_ground_pos[n] = Vector4(at.x, at.z, lerpf(h.last_radius, h.radius, part), i * 2.3)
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
	goal.step()
	if mode == GameState.Mode.BATTLE and player.alive and player.out_of_zone > 0.0:
		hud.set_zone(maxf(ZONE_OUT_LIMIT - player.out_of_zone, 0.0))
	else:
		hud.set_zone(-1.0)
	match mode:
		GameState.Mode.SOLO:
			hud.set_info(tr("CITY_EATEN") % _percent())
		GameState.Mode.BATTLE:
			hud.set_info(tr("ALIVE") % _alive_count())
		GameState.Mode.TEAM:
			var sum := team.totals()
			hud.set_team_score(sum[0], sum[1])
	if mode == GameState.Mode.SOLO:
		hud.set_board([])
		return
	var rows := []
	var rank := _ranking()
	for i in rank.size():
		var h := rank[i]
		if i < 4 or h == player:
			rows.append({"place": i + 1, "name": h.hole_name, "points": h.points, "color": h.color, "me": h == player,
				"crown": h == crown.leader, "team": h.team})
	hud.set_board(rows)


func _percent() -> float:
	# By value, not by item count: a skyscraper is worth more than a pedestrian.
	return minf(100.0, 100.0 * eaten_points / maxf(total_points, 1))


# --- End of match ----------------------------------------------------------

func _check_end() -> void:
	if attract:
		return
	var over := time_left <= 0.0
	if mode == GameState.Mode.BATTLE:
		over = over or not player.alive or _alive_count() <= 1
	if over:
		results.finish()
