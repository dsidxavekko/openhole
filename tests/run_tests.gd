extends SceneTree
## Headless logic tests: godot --headless -s tests/run_tests.gd

var _fails := 0


func _check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		print("  FAIL ", what)
		_fails += 1


func _hash(specs: Array) -> int:
	var s := ""
	for sp in specs:
		s += "%s%.2f%.2f%.2f%.2f;" % [sp.k, sp.p.x, sp.p.z, sp.s.y, sp.r]
	return s.hash()


## First surface material in the tree, for model tint checks.
func _first_material(n: Node) -> BaseMaterial3D:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh \
			and (n as MeshInstance3D).mesh.get_surface_count() > 0:
		return (n as MeshInstance3D).mesh.surface_get_material(0) as BaseMaterial3D
	for c in n.get_children():
		var m := _first_material(c)
		if m:
			return m
	return null


func _area(soups: Array) -> float:
	var a := 0.0
	for s in soups:
		for i in range(0, s.p.size(), 3):
			a += (s.p[i + 1] - s.p[i]).cross(s.p[i + 2] - s.p[i]).length() * 0.5
	return a


func _init() -> void:
	print("HoleRules")
	_check(HoleRules.points_for_level(1) == 0, "level 1 needs 0 points")
	var monotonic := true
	for l in range(2, HoleRules.MAX_LEVEL + 1):
		if HoleRules.points_for_level(l) <= HoleRules.points_for_level(l - 1):
			monotonic = false
		if HoleRules.radius_for_level(l) <= HoleRules.radius_for_level(l - 1):
			monotonic = false
	_check(monotonic, "points and radius grow every level")
	for l in range(1, HoleRules.MAX_LEVEL + 1):
		if HoleRules.level_for_points(HoleRules.points_for_level(l)) != l:
			_check(false, "level_for_points round-trip at %d" % l)
	_check(HoleRules.level_for_points(10_000_000) == HoleRules.MAX_LEVEL, "level is capped")
	_check(HoleRules.fits(0.45, HoleRules.BASE_RADIUS), "a person fits a new hole")
	_check(not HoleRules.fits(4.0, HoleRules.BASE_RADIUS), "a car does not fit a new hole")
	_check(HoleRules.fits(4.0, HoleRules.radius_for_level(6)), "a car fits at level 6")
	var tower := HoleRules.fit_size(6.0, 40.0)
	_check(not HoleRules.fits(tower, HoleRules.radius_for_level(6)), "a 6x40 m tower does not fit at level 6")
	_check(HoleRules.fits(tower, HoleRules.radius_for_level(11)), "a 6x40 m tower fits at level 11")
	_check(HoleRules.fits(HoleRules.fit_size(0.4, 4.5), HoleRules.BASE_RADIUS), "a lamp post fits a new hole")
	_check(HoleRules.can_eat_hole(3.0, 1.0, 0.5), "big hole eats small hole on top of it")
	_check(not HoleRules.can_eat_hole(3.0, 2.8, 0.0), "similar sizes do not eat each other")
	_check(not HoleRules.can_eat_hole(3.0, 1.0, 5.0), "far holes do not eat")

	_check(is_equal_approx(HoleRules.combo_multiplier(1), 1.0), "no combo bonus for a single item")
	_check(HoleRules.combo_multiplier(5) > 1.0, "combo grows")
	_check(is_equal_approx(HoleRules.combo_multiplier(1000), 1.5), "combo bonus is capped at +50 %")

	_check(is_equal_approx(HoleRules.speed_for_radius(0.0), HoleRules.SPEED_BASE), "speed starts at the base")
	_check(HoleRules.speed_for_radius(HoleRules.SPEED_CAP_RADIUS) > HoleRules.speed_for_radius(0.0), "speed grows with the rim")
	_check(is_equal_approx(HoleRules.speed_for_radius(30.0), HoleRules.speed_for_radius(HoleRules.SPEED_CAP_RADIUS)), "speed plateaus for big holes")
	_check(HoleRules.speed_for_radius(30.0) < 7.0 + 30.0 * 0.45, "a max hole is slower than on the old linear curve")

	print("Solo goals")
	_check(SoloGoals.tier_for(0.0) == -1, "an empty city earns no medal")
	_check(SoloGoals.tier_for(25.0) == 0, "25 percent is bronze")
	_check(SoloGoals.tier_for(44.9) == 0, "just below silver is still bronze")
	_check(SoloGoals.tier_for(45.0) == 1, "45 percent is silver")
	_check(SoloGoals.tier_for(65.0) == 2, "65 percent is gold")
	_check(SoloGoals.tier_for(100.0) == 2, "a full city stays gold")
	_check(SoloGoals.progress_line(10.0) != "" and SoloGoals.progress_line(70.0) != "", "goal lines are built")

	print("Bot styles")
	_check(BotAI.profile(BotAI.Style.HUNTER)["chase"] > BotAI.profile(BotAI.Style.BALANCED)["chase"], "hunters chase more eagerly")
	_check(BotAI.profile(BotAI.Style.COLLECTOR)["food"] > BotAI.profile(BotAI.Style.BALANCED)["food"], "collectors look further for food")
	_check(BotAI.profile(BotAI.Style.CAUTIOUS)["flee"] > BotAI.profile(BotAI.Style.BALANCED)["flee"], "cautious bots flee earlier")
	_check(BotAI.profile(99)["chase"] == 1.0, "an unknown style falls back to balanced")
	_check(BotAI.PROFILES.size() == 4, "every style has a profile")

	print("Achievements")
	_check(Achievements.count() == Achievements.LIST.size(), "every achievement is listed")
	_check(Achievements.earned_set({}).is_empty(), "a fresh save has no achievements")
	_check(Achievements.earned_set({"total_eaten": 1}).has(0), "the first bite is an achievement")
	var everything := {"total_eaten": 1e9, "shift_kills": 1e9, "classic": 1e9, "solo": 100,
		"battle_wins": 1e9, "matches": 1e9, "best_daily_streak": 1e9}
	_check(Achievements.earned_set(everything).size() == Achievements.count(), "every achievement can be earned")
	_check(Achievements.new_set({}, {"total_eaten": 1}) == [0], "a new achievement is reported once")
	_check(Achievements.new_set({"total_eaten": 1}, {"total_eaten": 1}).is_empty(), "nothing new without progress")
	_check(Achievements.progress_text(8, {"solo": 12.5}) == "12/40%", "solo progress uses percent")
	var secret_i := Achievements.LIST.find_custom(func(a): return a.get("secret", false))
	_check(secret_i >= 0, "at least one achievement is secret")
	_check(Achievements.is_hidden(secret_i, {}), "a secret achievement is hidden before it is earned")
	_check(not Achievements.is_hidden(0, {}), "an ordinary achievement is never hidden")
	_check(not Achievements.is_hidden(secret_i, everything), "a secret achievement shows once earned")

	print("Weather")
	_check(WeatherRules.kind_for(0.0) == WeatherRules.Kind.CLEAR, "the lowest roll is clear weather")
	_check(WeatherRules.kind_for(0.999) == WeatherRules.Kind.WIND, "the highest roll is wind")
	_check(WeatherRules.seed_roll(42) == WeatherRules.seed_roll(42), "the same seed rolls the same weather")
	var clear_count := 0
	var rain_count := 0
	for seed_value in 1000:
		if WeatherRules.kind_for(WeatherRules.seed_roll(seed_value)) == WeatherRules.Kind.CLEAR:
			clear_count += 1
		if WeatherRules.kind_for(WeatherRules.seed_roll(seed_value)) == WeatherRules.Kind.RAIN:
			rain_count += 1
	_check(clear_count > 640 and clear_count < 860, "clear weather is common but not every match")
	_check((rain_count > 0) == WeatherRules.RAIN_ENABLED, "rain is rolled only while it is enabled")
	_check(WeatherRules.traffic_scale(WeatherRules.Kind.WIND) > 1.0, "wind speeds up the traffic")
	_check(WeatherRules.traffic_scale(WeatherRules.Kind.RAIN) == 1.0, "rain leaves the traffic alone")
	_check(WeatherRules.sun_scale(WeatherRules.Kind.RAIN) < 1.0, "rain dims the sun")
	_check(WeatherRules.sun_scale(WeatherRules.Kind.CLEAR) == 1.0, "clear weather keeps the sun")
	_check(WeatherRules.forced("rain") == WeatherRules.Kind.RAIN, "the dev flag names a weather")
	_check(WeatherRules.forced("snow") == WeatherRules.Kind.CLEAR, "an unknown dev flag means clear")

	print("Storm")
	var storm_pts := 100
	var storm_acc := 0.0
	for tick in 60:
		var step_r := StormRules.drain(storm_pts, 1.0 / 60.0, storm_acc)
		storm_pts = int(step_r[0])
		storm_acc = float(step_r[1])
	_check(storm_pts == 97, "a hole loses the drain share of its points each second")
	_check(StormRules.covers(Vector2.ZERO, Vector2(10, 0)), "a point near the storm is inside it")
	_check(not StormRules.covers(Vector2.ZERO, Vector2(StormRules.RADIUS + 5.0, 0)), "a point far from the storm is outside")
	_check(StormRules.roll(7) == StormRules.roll(7), "the same seed rolls the same storm")
	var storm_hits := 0
	for seed_value in 1000:
		if StormRules.roll(seed_value)["hit"]:
			storm_hits += 1
	_check(storm_hits > 40 and storm_hits < 130, "a storm is rare, not every match")
	var storm_from := Vector2(-1, 0.5)
	var storm_to := Vector2(1, -0.5)
	_check(StormRules.centre_at(0.0, storm_from, storm_to) == storm_from, "the storm starts at its entry point")
	_check(StormRules.centre_at(StormRules.DURATION, storm_from, storm_to) == storm_to, "the storm ends at its exit point")

	print("GIF encoder")
	var white := PackedByteArray([255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255])
	_check(GifEncoder.indices(white, 4) == PackedByteArray([255, 255, 255, 255]), "white maps to the last palette entry")
	var black := PackedByteArray([0, 0, 0, 255, 0, 0, 0, 255, 0, 0, 0, 255, 0, 0, 0, 255])
	_check(GifEncoder.indices(black, 4) == PackedByteArray([0, 0, 0, 0]), "black maps to the first palette entry")
	var gif := GifEncoder.encode(2, 2, 10, [white])
	_check(gif.slice(0, 6).get_string_from_ascii() == "GIF89a", "a GIF starts with the GIF89a signature")
	_check(gif[gif.size() - 1] == 0x3B, "a GIF ends with the trailer byte")
	var flat := PackedByteArray()
	flat.resize(1000)
	_check(GifEncoder.lzw(flat).size() < 200, "a run of one colour compresses well")
	var noise := RandomNumberGenerator.new()
	noise.seed = 3
	var mixed := PackedByteArray()
	for i in 30000:
		mixed.append(noise.randi() % 256)
	_check(GifEncoder.lzw(mixed).size() > 0, "long noisy data fills and resets the code table without failing")

	print("Graphics quality")
	_check(GraphicsQuality.KEYS.size() == 3, "three quality presets")
	_check(GraphicsQuality.preset(0)["shadow"] < GraphicsQuality.preset(2)["shadow"], "low uses a smaller shadow atlas")
	_check(GraphicsQuality.preset(0)["scale"] < GraphicsQuality.preset(2)["scale"], "low renders fewer pixels")
	_check(not GraphicsQuality.preset(0)["shadows"] and GraphicsQuality.preset(2)["shadows"], "low skips dynamic shadows")
	_check(GraphicsQuality.preset(0)["simple_ground"], "low skips procedural ground detail")
	_check(GraphicsQuality.preset(0)["fps"] == 30 and GraphicsQuality.preset(2)["fps"] == 0, "low caps rendering at 30 FPS")
	_check(GraphicsQuality.render_scale(2, 1440, true) == 0.75 and GraphicsQuality.render_scale(2, 1440, false) == 1.0,
		"phones render at most so many 3D pixels, desktops all of them")
	_check(GraphicsQuality.render_scale(1, 720, true) == 0.9, "a small phone screen keeps the preset's scale")
	var wide := ViewRules.ground_reach(50.0, 1.78)
	var tall := ViewRules.ground_reach(50.0, 0.46)
	_check(wide.x > tall.x and wide.y == tall.y and tall.x >= 50.0 * 0.3, "a wide screen sees more ground to the sides")
	_check(GraphicsQuality.allowed_level(2, true) == 1 and GraphicsQuality.allowed_level(0, true) == 0
		and GraphicsQuality.allowed_level(2, false) == 2, "a phone saved on High moves to Medium")
	_check(GraphicsQuality.level_count(true) == 2 and GraphicsQuality.default_level(true) == 1
		and GraphicsQuality.preset(GraphicsQuality.default_level(true))["fps"] == 60, "phones offer Low and Medium, 60 FPS by default")
	_check(GraphicsQuality.particle_count(0, 20) == 10, "low emits half the particles")
	_check(GraphicsQuality.particle_count(2, 20) == 20, "high keeps every particle")
	_check(GraphicsQuality.particle_count(0, 1) == 1, "a particle effect never gets a negative count")
	_check(GraphicsQuality.name_key(9) == "QUALITY_HIGH", "an out-of-range level clamps")
	var fps_monitor := GraphicsQuality.LowFpsMonitor.new()
	var early_hint := false
	for i in 59:
		early_hint = fps_monitor.add_frame(0.1) or early_hint
	_check(not early_hint, "the low-FPS hint waits for six sustained seconds")
	_check(fps_monitor.add_frame(0.1), "six seconds below 24 FPS trigger the hint")
	_check(not fps_monitor.add_frame(0.1), "the low-FPS hint reports only once per match")
	var recovered_monitor := GraphicsQuality.LowFpsMonitor.new()
	for i in 20:
		recovered_monitor.add_frame(0.1)
	for i in 100:
		recovered_monitor.add_frame(0.02)
	var recovered_hint := false
	for i in 40:
		recovered_hint = recovered_monitor.add_frame(0.1) or recovered_hint
	_check(not recovered_hint, "a healthy FPS window breaks the slow streak")

	print("Skins")
	_check(Skins.unlocked_with({}, 0) and Skins.unlocked_with({}, 1), "first skins are free")
	_check(not Skins.unlocked_with({}, Skins.count() - 1), "last skin starts locked")
	var all := {"classic": 1e9, "solo": 100, "battle_wins": 1e9, "total_eaten": 1e9, "shift_kills": 1e9, "weekly_done": 1e9}
	_check(Skins.unlocked_set(all).size() == Skins.count(), "every skin can be unlocked")
	var phase := -1
	for i in Skins.count():
		if Skins.get_skin(i).name == "SKIN_PHASE":
			phase = i
	_check(phase >= 0, "the shift-kill skin exists")
	_check(not Skins.unlocked_with({}, phase), "the shift-kill skin starts locked")
	_check(Skins.unlocked_with({"shift_kills": 3}, phase), "three shift kills unlock the skin")
	var patterns_ok := true
	for i in Skins.count():
		if Skins.get_skin(i).pattern < 0 or Skins.get_skin(i).pattern > Skins.Pattern.KRAKEN:
			patterns_ok = false
	_check(patterns_ok, "skin patterns are known to the shader")

	print("Match highlights")
	var combo_hole := Hole.new()
	combo_hole._ready()
	combo_hole.combo_points(10)
	combo_hole.combo_points(10)
	combo_hole.combo_points(10)
	_check(combo_hole.best_combo == 3, "best combo follows the streak")
	combo_hole.combo = 0
	_check(combo_hole.best_combo == 3, "best combo survives a reset")

	print("F-Droid metadata")
	var code := 0
	for line in FileAccess.get_file_as_string("res://export_presets.cfg").split("\n"):
		if line.begins_with("version/code="):
			code = int(line.trim_prefix("version/code="))
	for loc in ["en-US", "uk"]:
		var base := "res://fastlane/metadata/android/%s/" % loc
		var short_text := FileAccess.get_file_as_string(base + "short_description.txt").strip_edges()
		_check(short_text.length() > 0 and short_text.length() <= 80, "%s short description fits 80 characters" % loc)
		_check(FileAccess.get_file_as_string(base + "title.txt").strip_edges().length() <= 50, "%s title fits 50 characters" % loc)
		_check(FileAccess.get_file_as_string(base + "full_description.txt").length() <= 4000, "%s full description fits 4000 characters" % loc)
		var log := FileAccess.get_file_as_string(base + "changelogs/%d.txt" % code)
		_check(log.length() > 0 and log.to_utf8_buffer().size() <= 500, "%s changelog for versionCode %d exists and fits 500 bytes" % [loc, code])

	print("Gamepad")
	_check(Gamepad.apply_deadzone(Vector2(0.1, -0.1)) == Vector2.ZERO, "a stick inside the dead zone gives nothing")
	_check(Gamepad.apply_deadzone(Vector2(1, 0)).is_equal_approx(Vector2(1, 0)), "full tilt reaches 1")
	_check(Gamepad.apply_deadzone(Vector2(1, 1)).length() <= 1.0001, "a diagonal never exceeds 1")
	var mid := Gamepad.apply_deadzone(Vector2(0.6, 0)).x
	_check(mid > 0.0 and mid < 0.6, "the dead zone rescales the range")
	Gamepad.setup_actions()
	var shift_events := InputMap.action_get_events("shift_button").size()
	Gamepad.setup_actions()
	_check(InputMap.action_get_events("shift_button").size() == shift_events, "binding the pad twice adds nothing")
	_check(shift_events >= 4, "shift has the keyboard plus pad bindings")
	_check(InputMap.has_action("pause_button"), "pause has an action")

	print("Powerup")
	var no_shield := true
	for i in 300:
		if Powerup.random_kind(false, true) == Powerup.Kind.SHIELD:
			no_shield = false
	_check(no_shield, "solo never spawns a shield")

	print("Shift")
	var base := HoleRules.BASE_RADIUS
	var top := HoleRules.radius_for_level(HoleRules.MAX_LEVEL)
	_check(HoleRules.shifted_radius(base) < base, "shift makes a new hole smaller")
	_check(HoleRules.shifted_radius(top) >= base and HoleRules.shifted_radius(top) < top, "a max hole shrinks but stays above base size")
	_check(HoleRules.shifted_speed(10.0) > 10.0, "shift is faster")
	_check(HoleRules.shifted_speed(HoleRules.speed_for_radius(HoleRules.BASE_RADIUS), true) \
		> HoleRules.speed_for_radius(100.0) * 1.1, "the smallest shifted player outruns a giant")
	_check(HoleRules.shifted_speed(7.0) < 9.0, "bots get no speed floor on shift")
	_check(HoleRules.can_shift_eat(1.0, 10.0, 2.0), "shifted hole eats a much bigger one it dives into")
	_check(HoleRules.can_shift_eat(1.0, top, top * 0.3), "no size limit for a shifted hole")
	_check(not HoleRules.can_shift_eat(1.0, 10.0, 6.0), "a shifted hole must dive into the inner half")
	_check(not HoleRules.can_shift_eat(1.0, 10.0, 9.5), "shifted hole on the rim does not eat yet")
	_check(not HoleRules.can_shift_eat(1.0, 0.5, 9.0), "far holes are not eaten")
	_check(HoleRules.chain_bonus(10, 1) == 0, "the first shift kill has no chain bonus")
	_check(HoleRules.chain_bonus(10, 2) == 5, "the second shift kill pays +50 %")
	_check(HoleRules.chain_bonus(9, 3) == 9, "the third shift kill pays +100 %")
	_check(HoleRules.SHIFT_CHAIN_WINDOW > HoleRules.SHIFT_COOLDOWN + Powerup.DURATIONS[Powerup.Kind.SHIFT],
		"the chain window allows back-to-back shifts")
	_check(HoleRules.blast_reach(top) > HoleRules.blast_reach(base), "a bigger victim makes a bigger blast")
	_check(HoleRules.blast_power(0.0, 10.0) == 1.0 and HoleRules.blast_power(10.0, 10.0) == 0.0, "blast power fades from 1 to 0")
	_check(HoleRules.blast_power(3.0, 10.0) > HoleRules.blast_power(7.0, 10.0), "blast is weaker farther out")
	_check(HoleRules.blast_power(50.0, 10.0) == 0.0, "no blast beyond the reach")
	var k := Powerup.Kind.SHIFT
	_check(Powerup.DURATIONS.has(k) and Powerup.COLORS.has(k) and Powerup.NAMES.has(k), "SHIFT has duration, colour and name")
	_check(Powerup.WEIGHTS.get(k, 0) == 0, "SHIFT has no spawn weight")
	var never_shift := true
	for i in 1000:
		if Powerup.random_kind(true, true) == k:
			never_shift = false
	_check(never_shift, "SHIFT is never spawned on the map")

	var hole := Hole.new()
	hole._ready()
	hole.set_points(HoleRules.points_for_level(8))
	hole.snap_radius()
	var normal_r := hole.radius
	var normal_speed := hole.speed()
	hole.give_effect(Powerup.Kind.SPEED, 6.0)
	_check(hole.shift_ready() and hole.start_shift(), "shift starts when ready")
	_check(hole.is_shifted() and not hole.can_be_eaten(), "shifted hole cannot be eaten")
	_check(not hole.has_effect(Powerup.Kind.SPEED), "other power-ups are paused while shifted")
	_check(hole.speed() > normal_speed and hole.target_radius < normal_r, "shifted hole is faster and smaller")
	_check(not hole.start_shift(), "shift cannot start twice")
	hole.step(1.0, 100.0)
	_check(is_equal_approx(hole.effects[Powerup.Kind.SPEED], 6.0), "paused power-up time stands still")
	hole.step(Powerup.DURATIONS[Powerup.Kind.SHIFT], 100.0)
	_check(not hole.is_shifted() and hole.has_effect(Powerup.Kind.SPEED), "shift ends, power-ups resume")
	_check(not hole.shift_ready() and hole.shift_cooldown > 0.0, "cooldown starts after shift ends")
	hole.step(HoleRules.SHIFT_COOLDOWN + 0.1, 100.0)
	_check(hole.shift_ready(), "shift is ready after the cooldown")
	hole.start_shift()
	hole.set_alive(false)
	hole.set_alive(true)
	_check(hole.shift_ready() and not hole.is_shifted(), "respawn clears shift and its cooldown")
	hole.give_effect(Powerup.Kind.SHIELD, 5.0)
	_check(not hole.can_be_eaten(), "shield still protects")
	hole.free()

	print("Bot shift rules")
	_check(HoleRules.shift_escape_reach(2.0) > HoleRules.shift_escape_reach(1.0),
		"bigger holes keep a wider escape berth")
	_check(HoleRules.can_shift_dive(1.0, 3.0, 12.0), "a bot dives at a bigger hole it can reach")
	_check(not HoleRules.can_shift_dive(1.0, 3.0, 60.0), "a far bigger hole is not worth the dive")
	_check(not HoleRules.can_shift_dive(4.0, 4.5, 1.0), "no dive at a hole it could eat the usual way")

	print("CityGen")
	var a := CityGen.generate(42, 5, 0)
	var b := CityGen.generate(42, 5, 0)
	var c := CityGen.generate(43, 5, 0)
	var s := CityGen.generate(42, 5, 1)
	_check(a.size() > 2800, "city is dense (%d objects)" % a.size())
	_check(_hash(a) == _hash(b), "same seed gives same city")
	_check(_hash(a) != _hash(c), "different seed gives different city")
	_check(_hash(a) != _hash(s), "suburb theme differs from city")
	# Pinned layout fingerprints: a change to the rng draw order in CityGen would
	# silently rebuild every old seed, so it has to fail loudly instead.
	_check(_hash(a) == 3394065743, "city seed 42 layout is pinned")
	_check(_hash(s) == 2573031902, "suburb seed 42 layout is pinned")
	var mex := CityGen.generate(42, 5, 3)
	_check(_hash(mex) == 3598521703, "mexico seed 42 layout is pinned")
	_check(_hash(mex) != _hash(a) and _hash(mex) != _hash(s), "mexico theme differs from city and suburb")
	var mex_houses := 0
	var mex_builds := 0
	var mex_tallest := 0.0
	for sp in mex:
		if sp.k == "house":
			mex_houses += 1
		elif sp.k == "building":
			mex_builds += 1
			mex_tallest = maxf(mex_tallest, sp.s.y)
	_check(mex_houses == 0 and mex_builds > 100,
		"mexico is all low blocks (%d blocks, %d houses)" % [mex_builds, mex_houses])
	_check(mex_tallest < 20.0, "mexico stays low-rise (%.1f)" % mex_tallest)
	_check(CityGen.generate(7, 2, 0).size() > 300, "menu background city has enough objects")
	var half := CityGen.map_extent(5) / 2.0
	var inside := true
	for sp in a:
		if absf(sp.p.x) > half or absf(sp.p.z) > half:
			inside = false
	_check(inside, "everything is inside the map")
	var in_crossing := 0
	for sp in a + s + mex:
		if sp.k != "person":
			continue
		var mx := fposmod(sp.p.x + half, CityGen.PITCH)
		var mz := fposmod(sp.p.z + half, CityGen.PITCH)
		if mx < CityGen.ROAD and mz < CityGen.ROAD:
			in_crossing += 1
	_check(in_crossing == 0, "nobody stands inside a crossing (%d)" % in_crossing)
	var pal_a := CityGen.generate(42, 5, 0)
	var colored := 0
	for sp in pal_a:
		if sp.k == "building" and sp.c != Color.WHITE:
			colored += 1
	_check(colored > 40, "city buildings carry palette colours (%d)" % colored)
	var stock_house := true
	for sp in s:
		if sp.k == "house" and sp.c != Color.WHITE:
			stock_house = false
	_check(stock_house, "suburb houses keep the stock look")

	print("Railway")
	var rail := CityGen.generate(42, 5, 5)
	_check(_hash(rail) == 3636656865, "railway seed 42 layout is pinned")
	_check(_hash(rail) == _hash(CityGen.generate(42, 5, 5)) and _hash(rail) != _hash(CityGen.generate(43, 5, 5)),
		"railway is deterministic per seed")
	_check(_hash(CityGen.generate(42, 5, 0)) == 3394065743, "building the railway leaves the city alone")
	for blocks in [2, 5, 6]:
		var rx := TrainRules.rail_x(blocks)
		var deck := TrainRules.platform(blocks)
		var on_track := 0
		var on_platform := 0
		for sp in CityGen.generate(42, blocks, 5):
			var hx: float = (absf(cos(sp.r)) * sp.s.x + absf(sin(sp.r)) * sp.s.z) / 2.0
			if absf(sp.p.x - rx) - hx < TrainRules.CLEARANCE:
				on_track += 1
			if sp.p.x > deck.x and sp.p.x < deck.z and sp.p.z > deck.y and sp.p.z < deck.w:
				on_platform += 1
		_check(absf(rx) <= CityGen.PITCH / 2.0 + 0.01, "the track is central with %d blocks" % blocks)
		_check(on_track == 0, "nothing stands on the track with %d blocks (%d)" % [blocks, on_track])
		_check(on_platform >= 20, "the station is furnished with %d blocks (%d)" % [blocks, on_platform])
	var wagon := TrainRules.WAGON_SIZE
	var loco := TrainRules.LOCO_SIZE
	var wagon_fit := HoleRules.fit_size(wagon.z, wagon.y)
	var loco_fit := HoleRules.fit_size(loco.z, loco.y)
	_check(HoleRules.fits(wagon_fit, HoleRules.radius_for_level(7))
		and not HoleRules.fits(wagon_fit, HoleRules.radius_for_level(6)), "a wagon needs level 7")
	_check(HoleRules.fits(loco_fit, HoleRules.radius_for_level(8))
		and not HoleRules.fits(loco_fit, HoleRules.radius_for_level(7)), "the locomotive needs level 8")
	_check(TrainRules.points(wagon) == 3 * HoleRules.points_for_size(wagon)
		and TrainRules.points(loco) > TrainRules.points(wagon), "train cars are worth chasing")
	_check(TrainRules.braking([false, false, true, false, false]) == [false, false, false, true, true],
		"cars behind a taken one brake, the front drives on")
	_check(TrainRules.braking([true, false, false]) == [false, true, true], "losing the locomotive stops the train")
	_check(TrainRules.braking([false, true, false, true, false]) == [false, false, true, false, true],
		"a second gap changes nothing behind the first")
	var v := TrainRules.SPEED
	var rolled := 0.0
	var ticks := 0
	while v > 0.0 and ticks < 600:
		v = TrainRules.brake_speed(v, 1.0 / 60.0)
		rolled += v / 60.0
		ticks += 1
	_check(v == 0.0 and ticks > 45 and ticks < 120, "braking is smooth (%d ticks)" % ticks)
	_check(absf(rolled - TrainRules.stop_distance(TrainRules.SPEED)) < 0.2
		and rolled < wagon.z + TrainRules.COUPLING, "a braked car stops within one car length (%.1f)" % rolled)
	_check(TrainRules.closes(0.0, 6.4, 1.0, 8.0, false, 20.0), "a crossing closes ahead of the train")
	_check(not TrainRules.closes(0.0, 6.4, 1.0, 8.0, false, -20.0), "and opens behind it")
	_check(TrainRules.closes(0.0, 6.4, 1.0, 0.0, true, 6.0)
		and not TrainRules.closes(0.0, 6.4, 1.0, 0.0, true, 12.0), "a standing car closes only its own crossing")
	_check(TrainRules.under_car(1.0, 2.0, 3.5, 6.4) and not TrainRules.under_car(5.0, 0.0, 3.5, 6.4),
		"a hole beside the track does not take a wagon")

	print("ThemePalettes")
	var pal_city := ThemePalettes.for_theme(0)
	var pal_mexico := ThemePalettes.for_theme(3)
	_check(pal_city.building.size() >= 6, "city palette has building colours")
	_check(pal_mexico.building.size() >= 4, "mexico palette has building colours")
	_check(pal_mexico.car_tint != Color.WHITE and pal_mexico.prop_tint != Color.WHITE, "mexico washes models")
	_check(ThemePalettes.for_theme(2) == pal_city, "night keeps the city palette")
	var keys_mexico := ["building", "car", "shirt", "car_tint", "person_tint", "prop_tint"]
	for key in keys_mexico:
		if not pal_mexico.has(key):
			_check(false, "mexico palette has %s" % key)
	_check(not pal_mexico.has("house"), "mexico palette has no house colours")

	print("Winter theme")
	var pal_winter := ThemePalettes.for_theme(4)
	_check(pal_winter != pal_city, "winter has its own palette")
	_check(pal_winter.building.size() >= 4 and pal_winter.car.size() >= 4, "winter palette has building and car colours")
	_check(pal_winter.car_tint != Color.WHITE and pal_winter.prop_tint != Color.WHITE, "winter washes models cool")

	print("ModelLibrary")
	var lib := ModelLibrary.new()
	var stock_car: Dictionary = lib.pick("car", Vector3(3, 0, 7))
	var warm_car: Dictionary = lib.pick("car", Vector3(3, 0, 7), Color(1.0, 0.9, 0.7))
	_check(stock_car.scene != warm_car.scene, "a tinted model packs its own scene")
	_check(lib.pick("car", Vector3(3, 0, 7), Color(1.0, 0.9, 0.7)).scene == warm_car.scene, "tinted scenes are cached")
	var stock_inst: Node = (stock_car.scene as PackedScene).instantiate()
	var warm_inst: Node = (warm_car.scene as PackedScene).instantiate()
	var m_stock := _first_material(stock_inst)
	var m_warm := _first_material(warm_inst)
	var tinted := m_stock != null and m_warm != null \
		and m_warm.albedo_color.is_equal_approx(m_stock.albedo_color * Color(1.0, 0.9, 0.7))
	_check(tinted, "tint multiplies the albedo")
	var stock_untouched := m_stock != null and m_stock.albedo_color.is_equal_approx(Color.WHITE)
	_check(stock_untouched, "stock materials stay untouched")
	stock_inst.free()
	warm_inst.free()
	var fitted: Dictionary = lib.pick_fit("building", Vector3(1, 0, 2), Vector3(9, 12, 9))
	var ff: float = ModelLibrary.fit_spec(fitted.aabb, Vector3(9, 12, 9)).f
	_check(absf(log(ff)) < 0.6, "picked building needs little stretch (%.2f)" % ff)
	_check(lib.pick_fit("building", Vector3(1, 0, 2), Vector3(9, 12, 9)).scene == fitted.scene,
		"fit pick is deterministic")

	print("Debris tint")
	var src := StandardMaterial3D.new()
	src.albedo_color = Color(0.8, 0.8, 0.8)
	var warm := ThemePalettes.chunk_material(src, Color(1.0, 0.5, 0.5)) as BaseMaterial3D
	var stock := ThemePalettes.chunk_material(src, Color.WHITE) as BaseMaterial3D
	_check(warm.albedo_color.is_equal_approx(Color(0.8, 0.4, 0.4)), "chunk materials take the tint")
	_check(src.albedo_color.is_equal_approx(Color(0.8, 0.8, 0.8)), "chunk source material stays untouched")
	_check(warm.cull_mode == BaseMaterial3D.CULL_DISABLED and stock != warm, "chunks stay double-sided per tint")

	print("Paint jobs")
	_test_paint_jobs()

	print("Fracture")
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(2, 6, 2)
	var mi := MeshInstance3D.new()
	mi.mesh = box_mesh
	var model := Fracture.extract(mi)
	mi.free()
	var whole := Fracture.soup_aabb(model.soups)
	var pieces := Fracture.split(model.soups, 8, 42)
	_check(pieces.size() == 8, "a box splits into 8 pieces (%d)" % pieces.size())
	var area := 0.0
	var inside_box := true
	var capped := true
	for pc in pieces:
		area += _area(pc.soups)
		if not whole.grow(0.001).encloses(pc.aabb):
			inside_box = false
		if pc.cap.p.is_empty() or pc.hull.size() < 4:
			capped = false
	_check(inside_box, "pieces stay inside the model")
	_check(capped, "every piece has a cap and a hull")
	var full := _area(model.soups)
	_check(absf(area - full) < full * 0.001, "cutting keeps the surface area (%.2f of %.2f)" % [area, full])
	var again := Fracture.split(model.soups, 8, 42)
	var same := again.size() == pieces.size()
	for i in mini(again.size(), pieces.size()):
		if not again[i].aabb.is_equal_approx(pieces[i].aabb):
			same = false
	_check(same, "same seed gives the same pieces")
	var inst: Node = (load("res://assets/kenney/commercial/building-a.glb") as PackedScene).instantiate()
	var real := Fracture.split(Fracture.extract(inst).soups, 10, 7)
	inst.free()
	_check(real.size() == 10, "a real building splits into 10 pieces (%d)" % real.size())

	print("DebrisRules")
	var stack: Array[Edible] = []
	for y in 3:
		var chunk := Edible.new()
		chunk.position = Vector3(0, 1.0 + y * 2.0, 0)
		chunk.height = 2.0
		chunk.extent = 2.0
		stack.append(chunk)
	var aside := Edible.new()
	aside.position = Vector3(8, 1.0, 0)
	aside.height = 2.0
	aside.extent = 2.0
	stack.append(aside)
	DebrisRules.link_supports(stack)
	_check(stack[0].grounded and not stack[1].grounded and not stack[2].grounded, "only the bottom chunk is grounded")
	_check(stack[0].supports.has(stack[1]) and stack[1].supports.has(stack[2]), "each chunk holds up the one above")
	_check(not stack[0].supports.has(aside) and aside.supporters == 0, "a chunk aside is not held up")
	for chunk in stack:
		chunk.free()
	_check(DebrisRules.breakable_kind("building", Vector3(10, 30, 10)), "buildings break")
	_check(not DebrisRules.breakable_kind("person", Vector3.ONE), "people do not break")
	_check(not DebrisRules.breakable_kind("tree", Vector3(2, 3, 2)), "small trees do not break")

	# A chunk hanging high above another one must not be linked as resting on it.
	var loose: Array[Edible] = []
	var floor_chunk := Edible.new()
	floor_chunk.position = Vector3(0, 0.5, 0)
	floor_chunk.height = 1.0
	floor_chunk.extent = 1.0
	loose.append(floor_chunk)
	var high := Edible.new()
	high.position = Vector3(0, 12.0, 0)
	high.height = 1.0
	high.extent = 1.0
	loose.append(high)
	DebrisRules.link_supports(loose)
	_check(not floor_chunk.supports.has(high), "a chunk hanging high above is not held up by a lower one")
	for chunk in loose:
		chunk.free()

	# Chunks that touch each other's faces (no vertical overlap) still stack up.
	var touching: Array[Edible] = []
	var lower := Edible.new()
	lower.position = Vector3(0, 0.5, 0)
	lower.height = 1.0
	lower.extent = 1.0
	touching.append(lower)
	var upper := Edible.new()
	upper.position = Vector3(0, 1.55, 0)
	upper.height = 1.0
	upper.extent = 1.0
	touching.append(upper)
	DebrisRules.link_supports(touching)
	_check(lower.supports.has(upper) and upper.supporters == 1, "face-to-face neighbours stack up")
	_check(not upper.grounded, "the upper face-to-face chunk is not grounded")
	for chunk in touching:
		chunk.free()

	print("Debris weight")
	var chunk := Edible.new()
	_check(is_equal_approx(chunk.weight, 1.0), "a normal item weighs one city object")
	chunk.free()

	print("HUD kill feed")
	var feed := VBoxContainer.new()
	root.add_child(feed)
	for i in 6:
		feed.add_child(Label.new())
	UiTheme.trim_rows(feed, 4)
	_check(feed.get_child_count() == 4, "the kill feed keeps the newest four lines (4)")
	UiTheme.trim_rows(feed, 4)
	_check(feed.get_child_count() == 4, "trimming an already short feed changes nothing")
	UiTheme.trim_rows(feed, 0)
	_check(feed.get_child_count() == 0, "the whole feed can be cleared (0)")
	root.remove_child(feed)
	feed.free()

	print("Model roots")
	# Fracture.extract() cuts in the space of the scene root, while ModelLibrary
	# measures a model with that root's transform applied. Both agree only while
	# the root itself is identity, which holds for every model shipped today.
	var shifted_roots := []
	for kind in ModelLibrary.MODELS:
		for path: String in ModelLibrary.MODELS[kind]:
			var model_scene: PackedScene = load("res://assets/kenney/%s.glb" % path)
			var model_root: Node3D = model_scene.instantiate() if model_scene != null else null
			if model_root == null or not model_root.transform.is_equal_approx(Transform3D.IDENTITY):
				shifted_roots.append(path)
			if model_root != null:
				model_root.free()
	_check(shifted_roots.is_empty(), "every model scene root is identity (%d bad)" % shifted_roots.size())

	print("Battle zone limits")
	_check(is_equal_approx(HoleRules.zone_limit(100.0), 94.0), "zone limit keeps a margin (94)")
	_check(is_equal_approx(HoleRules.zone_limit(5.0), 4.0), "zone limit never drops below the minimum (4)")
	_check(HoleRules.in_zone_limit(10.0, 10.0, 30.0), "a point inside the zone is in play")
	_check(not HoleRules.in_zone_limit(30.0, 0.0, 30.0), "a point on the zone edge is out of play")

	print("Daily twists")
	var seen := {}
	for d in 60:
		var kind := DailyMods.for_seed(20261101 + d)
		seen[kind] = true
		if d < 2:
			_check(kind >= 0 and kind < DailyMods.COUNT, "twist %d for day %d is a valid kind" % [kind, d])
			_check(kind == DailyMods.for_seed(20261101 + d), "the twist is stable for a date")
	_check(seen.size() >= 4, "two months of dailies show at least four different twists (%d)" % seen.size())
	_check(is_equal_approx(DailyMods.match_time(120.0, DailyMods.Kind.SPRINT), 90.0), "sprint shortens the match")
	_check(is_equal_approx(DailyMods.match_time(120.0, DailyMods.Kind.NONE), 120.0), "no twist keeps the time")
	_check(DailyMods.powerup_count(6, DailyMods.Kind.NO_POWERUPS) == 0, "no-power-ups days spawn none")
	_check(DailyMods.powerup_count(6, DailyMods.Kind.POWER_RAIN) > 6, "power rain spawns more bonuses")
	_check(DailyMods.start_level(DailyMods.Kind.HEAD_START) > 1, "head start begins above level 1")
	_check(not DailyMods.counts_for_solo(DailyMods.Kind.HEAD_START), "easier twists skip the shared Solo record")
	_check(DailyMods.counts_for_solo(DailyMods.Kind.SPRINT), "harder twists count for the Solo record")
	for kind in DailyMods.COUNT:
		_check(DailyMods.NAMES.has(kind) and DailyMods.DESCS.has(kind), "twist %d has name and description keys" % kind)

	print("Joystick prefs")
	_check(JoystickPrefs.size_for(-3) == JoystickPrefs.SIZES[0] and JoystickPrefs.size_for(9) == JoystickPrefs.SIZES[2], "joystick size index is clamped")
	_check(JoystickPrefs.apply_gain(Vector2.ZERO, 2.0) == Vector2.ZERO, "no drag means no movement")
	_check(is_equal_approx(JoystickPrefs.apply_gain(Vector2(0.5, 0), 1.0).length(), 0.5), "gain 1 keeps the drag length")
	_check(is_equal_approx(JoystickPrefs.apply_gain(Vector2(0.9, 0), 2.4).length(), 1.0), "a high gain saturates at full speed")
	_check(JoystickPrefs.apply_gain(Vector2(0.2, 0), 2.4).length() > JoystickPrefs.apply_gain(Vector2(0.2, 0), 1.2).length(), "a higher gain reacts sooner")
	_check(JoystickPrefs.GAINS[JoystickPrefs.DEFAULT] == 1.6, "the default gain keeps the old feel (1.6)")

	print("Instant power-ups")
	_check(Powerup.is_instant(Powerup.Kind.TIME) and Powerup.is_instant(Powerup.Kind.FREEZE), "Time and Freeze are instant")
	_check(not Powerup.is_instant(Powerup.Kind.MAGNET) and not Powerup.is_instant(Powerup.Kind.SHIFT), "timed bonuses are not instant")
	_check(not Powerup.can_spawn(Powerup.Kind.FREEZE, false, true), "Freeze needs rivals (no Solo)")
	_check(not Powerup.can_spawn(Powerup.Kind.TIME, true, false), "Battle has no extra time")
	_check(not Powerup.can_spawn(Powerup.Kind.SHIELD, false, true), "the shield still needs rivals")
	var spawned := {}
	for i in 600:
		spawned[Powerup.random_kind(false, true)] = true
	_check(not spawned.has(Powerup.Kind.FREEZE) and not spawned.has(Powerup.Kind.SHIELD) and spawned.has(Powerup.Kind.TIME), "Solo draws time but never freeze or shield")
	var battle_kinds := {}
	for i in 600:
		battle_kinds[Powerup.random_kind(true, false)] = true
	_check(not battle_kinds.has(Powerup.Kind.TIME) and battle_kinds.has(Powerup.Kind.FREEZE), "Battle draws freeze but never time")
	for kind in [Powerup.Kind.TIME, Powerup.Kind.FREEZE]:
		_check(Powerup.COLORS.has(kind) and Powerup.NAMES.has(kind), "instant bonus %d has colour and name" % kind)
	_check(not Powerup.WEIGHTS.has(Powerup.Kind.SHIFT), "Shift still never spawns")

	print("Daily missions")
	var ms := DailyMissions.for_seed(20261127)
	_check(ms.size() == DailyMissions.PER_DAY, "a day has %d missions" % DailyMissions.PER_DAY)
	_check(DailyMissions.for_seed(20261127) == ms, "the missions are stable for a date")
	var kinds_today := {}
	for m in ms:
		kinds_today[m.kind] = true
	_check(kinds_today.size() == DailyMissions.PER_DAY, "the missions of a day are distinct kinds")
	var all_kinds := {}
	for d in 40:
		for m in DailyMissions.for_seed(20261101 + d):
			all_kinds[m.kind] = true
			_check(m.need > 0, "a mission target is positive") if d == 0 else null
	_check(all_kinds.size() >= 5, "a month of days uses most mission kinds (%d)" % all_kinds.size())
	var big := {"eaten": 99999, "combo": 99, "shift_kills": 99, "powerups": 99, "points": 999999, "shifts": 99}
	_check(DailyMissions.met_mask(ms, big) == 7, "huge stats meet every mission")
	_check(DailyMissions.met_mask(ms, {}) == 0, "empty stats meet nothing")
	var part := {ms[1].stat: ms[1].need}
	_check(DailyMissions.met_mask(ms, part) == 2, "exactly the target meets the mission (bit 1)")
	_check(DailyMissions.newly_done(2, 7) == 5, "newly done leaves out earlier bits")
	_check(DailyMissions.count_bits(5) == 2 and DailyMissions.is_done(5, 2) and not DailyMissions.is_done(5, 1), "bit helpers agree")
	for kind in DailyMissions.KINDS:
		_check(kind.has("stat") and kind.has("text") and int(kind.base) > 0 and int(kind.step) > 0, "mission kind %s is complete" % kind.stat)

	print("Sheet scroll height")
	_check(UiTheme.scroll_height(200.0, 1264.0, 300.0) == 200.0, "short content stays compact")
	_check(UiTheme.scroll_height(2000.0, 1264.0, 300.0) == 964.0, "long content is capped to the screen")
	_check(UiTheme.scroll_height(2000.0, 200.0, 300.0) == 0.0, "scroll height never goes negative")

	print("DailyDate")
	_check(DailyDate.key({"year": 2026, "month": 11, "day": 7}) == 20261107, "day key from a date")
	_check(DailyDate.days_before(20261127, 1) == 20261126, "yesterday")
	_check(DailyDate.days_before(20270101, 1) == 20261231, "yesterday across a year")
	_check(DailyDate.days_before(20280301, 1) == 20280229, "yesterday across a leap day")
	_check(DailyDate.is_superseded(20261128, 20261127, 20261128), "a newer stored day wins over a late result")
	_check(not DailyDate.is_superseded(20261127, 20261127, 20261128), "the same day is not superseded")
	_check(not DailyDate.is_superseded(20270101, 20261127, 20261127), "a day from a wrong clock is ignored")
	_check(DailyDate.streak_after(20261126, 3, 20261127, 20261127) == {"last": 20261127, "streak": 4}, "streak grows day after day")
	_check(DailyDate.streak_after(20261124, 3, 20261127, 20261127) == {"last": 20261127, "streak": 1}, "a missed day restarts the streak")
	_check(DailyDate.streak_after(20261126, 3, 20261127, 20261128) == {"last": 20261127, "streak": 4}, "finishing after midnight counts for the start day")
	_check(DailyDate.streak_after(20261127, 4, 20261127, 20261127).is_empty(), "one streak step per day")
	_check(DailyDate.streak_after(20261128, 1, 20261127, 20261128).is_empty(), "a late result keeps the newer streak")

	print("Gamepad devices")
	Gamepad.setup_actions()
	var pad_x := InputEventJoypadButton.new()
	pad_x.device = 1
	pad_x.button_index = JOY_BUTTON_X
	pad_x.pressed = true
	_check(InputMap.event_is_action(pad_x, "shift_button"), "a second pad can shift")
	var pad_start := InputEventJoypadButton.new()
	pad_start.device = 1
	pad_start.button_index = JOY_BUTTON_START
	pad_start.pressed = true
	_check(InputMap.event_is_action(pad_start, "pause_button"), "a second pad can pause")
	var pad_rt := InputEventJoypadMotion.new()
	pad_rt.device = 1
	pad_rt.axis = JOY_AXIS_TRIGGER_RIGHT
	pad_rt.axis_value = 1.0
	_check(InputMap.event_is_action(pad_rt, "shift_button"), "a second pad's trigger can shift")

	print("Bot shift rolls")
	var rolls := {}
	_check(BotAI.shift_roll_due(rolls, 1, 0.5), "a new hole is rolled at once")
	_check(not BotAI.shift_roll_due(rolls, 1, 0.5), "the same hole is not rolled again on the next tick")
	_check(BotAI.shift_roll_due(rolls, 2, 0.5), "another hole gets its own roll")
	BotAI.tick_shift_rolls(rolls, 0.3)
	_check(not BotAI.shift_roll_due(rolls, 1, 0.5), "no new roll within the interval")
	BotAI.tick_shift_rolls(rolls, 0.3)
	_check(rolls.is_empty() and BotAI.shift_roll_due(rolls, 1, 0.5), "a new roll after the interval")

	print("Debris points")
	for case in [[100, [1.0, 2.0, 3.0]], [3, [1.0, 1.0, 1.0, 1.0, 1.0]], [8, [9.0, 0.1, 0.1, 0.1]],
			[1, [5.0, 1.0]], [1000, [0.3, 0.3, 0.4]], [7, [0.0, 0.0]]]:
		var shares := DebrisRules.split_points(case[0], PackedFloat64Array(case[1]))
		var share_sum := 0
		for share in shares:
			share_sum += share
		_check(shares.size() == case[1].size() and share_sum == case[0],
			"chunk points add up to %d over %d chunks" % [case[0], case[1].size()])
		_check(Array(shares).min() >= (1 if case[0] >= case[1].size() else 0),
			"no chunk of %d points is short-changed or negative" % case[0])

	print("Debris resting")
	var under := Edible.new()
	under.position = Vector3(0, 0.5, 0)
	var over := Edible.new()
	over.position = Vector3(0.2, 1.4, 0)
	_check(DebrisRules.on_ground(under) and not DebrisRules.on_ground(over), "only the lower chunk is on the ground")
	_check(DebrisRules.rests_on(over, under), "a chunk on top of another rests on it")
	_check(not DebrisRules.rests_on(under, over), "the lower chunk does not rest on the upper one")
	over.position.y = 6.0
	_check(not DebrisRules.rests_on(over, under), "a chunk far above does not rest on the lower one")
	over.position = Vector3(3.0, 1.4, 0)
	_check(not DebrisRules.rests_on(over, under), "a chunk off to the side does not rest on it")
	over.size = Vector3(1, 4, 1)
	over.transform = Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0, 1.4, 0))
	_check(is_equal_approx(DebrisRules.half_bounds(over).y, 0.5), "a toppled chunk is as tall as it lies")

	DebrisRules.link(under, over)
	DebrisRules.unlink_holders(over)
	DebrisRules.link(under, over)
	_check(under.supports.size() == 1 and over.supporters == 1, "relinking does not count a support twice")
	DebrisRules.unlink_holders(over)
	_check(under.supports.is_empty() and over.supporters == 0 and over.held_by.is_empty(),
		"unlinking clears both sides")
	under.free()
	over.free()

	print("View rules")
	var eye := Vector3(0, 25, 12)
	var view_tower := Rect2(-4, 3, 8, 8)
	_check(ViewRules.hides(view_tower, 30.0, eye, Vector3.ZERO), "a tower in front of the hole hides it")
	_check(not ViewRules.hides(view_tower, 4.0, eye, Vector3.ZERO), "low things never count")
	_check(not ViewRules.hides(Rect2(-4, -20, 8, 8), 30.0, eye, Vector3.ZERO), "a tower behind the hole stays solid")
	_check(ViewRules.hides(Rect2(-3, 13, 6, 6), 30.0, eye, Vector3.ZERO), "a tower around the camera counts")
	var edge := Rect2(1.0, 3, 8, 8)
	_check(not ViewRules.hides(edge, 30.0, Vector3(-2, 25, 12), Vector3(0, 0, 0)) \
		and ViewRules.hides(edge, 30.0, Vector3(-2, 25, 12), Vector3(0, 0, 0), true), "a ghost keeps its state at the edge")

	print("Bot growth ramp")
	_check(is_equal_approx(BotAI.gain_at(0.0, 0.4), 0.4), "bots start with the reduced share")
	_check(is_equal_approx(BotAI.gain_at(BotAI.GAIN_RAMP, 0.4), 1.0), "the ramp ends at full points")
	_check(is_equal_approx(BotAI.gain_at(10.0, 1.0), 1.0), "a full start share changes nothing")
	var ramp_hole := Hole.new()
	var ramp_bot := BotAI.new(ramp_hole, null, 0.5)
	_check(ramp_bot.scale_gain(7) == 7, "bots keep everything by default")
	ramp_bot.start_gain = 0.4
	var kept := 0
	for i in 100:
		kept += ramp_bot.scale_gain(1)
	_check(absi(kept - 40) <= 1, "fractions of one-point things add up (%d)" % kept)
	ramp_hole.free()

	print("Music")
	_check(is_equal_approx(MusicSynth.tempo_for(60.0), 1.0), "normal tempo until the last seconds")
	_check(is_equal_approx(MusicSynth.tempo_for(0.0), MusicSynth.TEMPO_MAX), "fastest at the end")
	_check(MusicSynth.tempo_for(5.0) > MusicSynth.tempo_for(15.0), "the tempo rises")
	for track in MusicSynth.TRACKS:
		var job := MusicSynth.render(track)
		var wave := job.samples
		var seconds := float(wave.size()) / MusicSynth.RATE
		var peak := 0.0
		var power := 0.0
		var jump := 0.0
		for i in wave.size():
			peak = maxf(peak, absf(wave[i]))
			power += wave[i] * wave[i]
			jump = maxf(jump, absf(wave[i] - wave[i - 1 if i else 0]))
		var seam := absf(wave[0] - wave[wave.size() - 1])
		_check(seconds >= 12.0 and seconds <= 20.01, "%s loop is 12-20 s (%.1f)" % [track, seconds])
		_check(job.stream.loop_end == wave.size()
			and job.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, track + " stream loops as a whole")
		# The engine reads the sample at loop_end: past the data, Android crashes.
		var tail: PackedByteArray = job.stream.data
		_check(tail.size() > job.stream.loop_end * 2
			and tail.decode_s16(job.stream.loop_end * 2) == tail.decode_s16(0), track + " has samples past the loop end")
		_check(seam < 0.05 and seam <= jump, "%s loop point has no click (%.3f)" % [track, seam])
		_check(is_equal_approx(snappedf(peak, 0.001), MusicSynth.PEAK), "%s leaves headroom (%.3f)" % [track, peak])
		_check(sqrt(power / wave.size()) > 0.05, track + " is not silent")
		var sliced := MusicSynth.new(track)
		var frames := 1
		while not sliced.step(3000):
			frames += 1
		_check(frames > 1 and sliced.stream.data == job.stream.data, track + " is the same built in slices")

	print("Leader crown")
	_check(not HoleRules.takes_crown(HoleRules.CROWN_MIN_POINTS - 1, 0), "no crown below the minimum points")
	_check(HoleRules.takes_crown(HoleRules.CROWN_MIN_POINTS, 0), "a free crown goes to the leader")
	_check(not HoleRules.takes_crown(1040, 1000), "a small lead does not move the crown")
	_check(HoleRules.takes_crown(1060, 1000), "a clear lead takes the crown")
	_check(not HoleRules.takes_crown(1000, 1000), "a tie leaves the crown where it is")
	var far := HoleRules.bounty(1000, 10000)
	_check(far >= 2000 and far <= 3000, "1000 against 10000 pays a comeback bounty (%d)" % far)
	_check(HoleRules.bounty(1000, 13000) > far, "a bigger gap pays more")
	_check(HoleRules.bounty(10000, 1000) == 0 and HoleRules.bounty(500, 500) == 0, "no bounty without a gap")
	var bounty_safe := true
	for leader in [300, 1000, 7000, 13000, 100000]:
		for eater in range(0, leader + 1, leader / 10):
			var pay := HoleRules.bounty(eater, leader)
			bounty_safe = bounty_safe and pay >= 0 and eater + pay <= leader
	_check(bounty_safe, "the bounty alone never passes the leader")
	var king := Hole.new()
	king._ready()
	king.set_crown(true)
	var crowned := king.has_crown()
	king.set_crown(false)
	_check(crowned and not king.has_crown(), "the crown can be put on and taken off")
	king.free()

	print("Weekly challenge")
	_check(DailyDate.monday_of(20261224) == 20261221, "a Thursday belongs to its Monday")
	_check(DailyDate.monday_of(20261221) == 20261221, "a Monday is its own week")
	_check(DailyDate.monday_of(20261227) == 20261221, "Sunday closes the week")
	_check(DailyDate.monday_of(20270102) == 20261228, "a week runs across the year end")
	_check(DailyDate.monday_of(20270301) == 20270301 and DailyDate.monday_of(20270228) == 20270222,
		"a week turns over at a month end")
	_check(WeeklyChallenge.days_left(20261221) == 7 and WeeklyChallenge.days_left(20261227) == 1, "days left count today")
	var goal := WeeklyChallenge.for_week(20261221)
	_check(WeeklyChallenge.for_week(20261221) == goal, "the goal is stable for a week")
	for flag in [false, true]:
		var repeated := false
		var kinds_seen := {}
		var previous := ""
		var week := 20261005
		for i in 80:
			var stat: String = WeeklyChallenge.for_week(week, flag).stat
			repeated = repeated or stat == previous
			previous = stat
			kinds_seen[stat] = true
			week = DailyDate.days_before(week, -7)
		_check(not repeated, "no kind repeats in 80 weeks (leaders %s)" % flag)
		_check(kinds_seen.size() == WeeklyChallenge.KINDS.size() - (0 if flag else 1), "every allowed kind comes up (leaders %s)" % flag)
		_check(kinds_seen.has("leaders") == flag, "leader weeks follow the flag (%s)" % flag)
	var need: int = goal.need
	var half_gain := {goal.stat: need / 2}
	var first := WeeklyChallenge.after_match(0, 0, false, 20261221, 20261221, half_gain)
	_check(first.week == 20261221 and first.progress == need / 2 and not first.completed, "a match adds progress")
	var second := WeeklyChallenge.after_match(first.week, first.progress, first.paid, 20261227, 20261227, {goal.stat: need})
	_check(second.progress == need and second.completed and second.paid, "progress accumulates and completes")
	_check(WeeklyChallenge.after_match(second.week, second.progress, second.paid, 20261227, 20261227, half_gain).is_empty(),
		"a week pays out once")
	_check(WeeklyChallenge.after_match(0, 0, false, 20261221, 20261221, {}).is_empty(), "no gain, nothing to store")
	_check(WeeklyChallenge.after_match(20261228, 3, false, 20261227, 20261228, half_gain).is_empty(),
		"a late result leaves the newer week alone")
	var crossed := WeeklyChallenge.after_match(20261221, 1, false, 20261227, 20261228, {goal.stat: 1})
	_check(crossed.week == 20261221 and crossed.progress == 2, "a match across midnight counts for its starting week")
	var next_goal := WeeklyChallenge.for_week(20261228)
	var week_rolled := WeeklyChallenge.after_match(20261221, need, true, 20261228, 20261228, {next_goal.stat: 1})
	_check(week_rolled.week == 20261228 and week_rolled.progress == 1 and not week_rolled.paid, "a new week starts from zero")
	_check(WeeklyChallenge.progress_in(20261221, need, 20261228) == 0, "old progress is not shown in a new week")
	var weekly_skins := 0
	for i in Skins.count():
		var n: Array = Skins.get_skin(i).need
		if n[0] == "weekly_done":
			weekly_skins += 1
			_check(Skins.unlocked_with({"weekly_done": n[1]}, i) and not Skins.unlocked_with({}, i), "weekly skin %d unlocks" % i)
	_check(weekly_skins == 2 and Skins.get_skin(11).name == "SKIN_COBALT" and Skins.get_skin(12).name == "SKIN_EMERALD", "weekly skins keep their saved index")
	_check(Skins.get_skin(13).name == "SKIN_MAW" and Skins.unlocked_with({"total_eaten": 2000}, 13)
		and not Skins.unlocked_with({"total_eaten": 1999}, 13), "the Maw skin unlocks at 2000 things eaten")
	_check(MawMesh.teeth(14, 1.0, 0.7, 0.0, 1.0).get_faces().size() == 14 * 9, "three faces per tooth")
	_check(MawMesh.tongues().surface_get_array_len(0) == MawMesh.TONGUES * (MawMesh.SEGMENTS + 1) * MawMesh.SIDES, "every tongue is in the one mesh")

	_test_ghost()
	_test_flat_models()
	_test_port()
	_test_events()

	_test_team()
	_test_challenge()
	_test_perks()
	_test_cosmetics()
	_test_living_skins()
	_test_explosives()
	_test_replay()
	_test_airport()

	print("FAILED: %d" % _fails if _fails else "ALL PASSED")
	quit(1 if _fails else 0)


func _test_ghost() -> void:
	print("Ghost")
	var run := GhostRun.new()
	run.key = GhostRun.city_key("solo", 5, 1, 5, 120.0)
	_check(run.key != GhostRun.city_key("solo", 5, 2, 5, 120.0) and run.key != GhostRun.city_key("solo", 6, 1, 5, 120.0)
		and run.key != GhostRun.city_key("daily_5", 5, 1, 5, 120.0) and run.key != GhostRun.city_key("solo", 5, 1, 6, 120.0)
		and run.key != GhostRun.city_key("solo", 5, 1, 5, 90.0), "every city property changes the key")
	for i in 6:
		run.record(i * GhostRun.STEP + 0.0001, i * 2.0, -i * 2.0, 1.0 + i * 0.2, i * 4.0)
	run.finish(1.1, 11.0, -11.0, 2.1, 30.0)
	_check(run.count() == 7 and is_equal_approx(run.duration, 1.1), "five samples a second and a closing one")
	var mid := run.state_at(0.3)
	_check(absf(mid.x - 3.0) < 0.02 and absf(mid.y + 3.0) < 0.02 and absf(mid.z - 1.3) < 0.02 and absf(mid.w - 6.0) < 0.02, "the state is interpolated")
	_check(absf(run.state_at(1.05).x - 10.5) < 0.02, "the short last segment interpolates")
	_check(run.state_at(-1.0).x == 0.0 and absf(run.state_at(99.0).w - 30.0) < 0.01, "both ends are held")
	var bytes := run.encode()
	var back := GhostRun.decode(bytes)
	_check(back != null and back.key == run.key and back.count() == run.count()
		and back.state_at(0.5) == run.state_at(0.5) and back.final_percent == 30.0, "a run survives a round trip")
	var all_cut := true
	for n in bytes.size():
		all_cut = all_cut and GhostRun.decode(bytes.slice(0, n)) == null
	_check(all_cut, "every truncated run is refused")
	var runs: Array[GhostRun] = [run]
	var file := GhostRun.pack(runs)
	_check(GhostRun.unpack(file).size() == 1, "a file round trip")
	var tolerant := true
	for n in file.size():
		tolerant = tolerant and GhostRun.unpack(file.slice(0, n)).is_empty()
		var bad := file.duplicate()
		bad[n] = bad[n] ^ 0x5A
		# Only the run count may change without consequence.
		tolerant = tolerant and (GhostRun.unpack(bad).is_empty() or n == 6 or n == 7)
	_check(tolerant, "truncated and damaged files are ignored")
	_check(GhostRun.unpack("[settings]\nvolume=0.8\n".to_utf8_buffer()).is_empty(), "a foreign file is ignored")

	var path := "user://test_ghosts.bin"
	DirAccess.remove_absolute(path)
	_check(GhostRun.find(path, run.key) == null, "no file, no ghost")
	_check(GhostRun.submit(path, run) and GhostRun.find(path, run.key) != null, "the first run is kept")
	var worse := _ghost_of(run.key, 20.0)
	_check(not GhostRun.submit(path, worse) and GhostRun.find(path, run.key).final_percent == 30.0, "a worse run is not")
	_check(GhostRun.submit(path, _ghost_of(run.key, 40.0)) and GhostRun.load_all(path).size() == 1, "a better run replaces it")
	GhostRun.submit(path, _ghost_of("daily_1|a", 5.0))
	for i in 20:
		GhostRun.submit(path, _ghost_of("solo|%d" % i, 5.0))
	_check(GhostRun.load_all(path).size() == GhostRun.KEEP_SOLO + 1 and GhostRun.find(path, "daily_1|a") != null
		and GhostRun.find(path, "solo|19") != null and GhostRun.find(path, "solo|0") == null, "old runs are capped, Daily apart")
	FileAccess.open(path, FileAccess.WRITE).store_string("garbage")
	_check(GhostRun.load_all(path).is_empty() and GhostRun.submit(path, run), "a garbage file is replaced")
	DirAccess.remove_absolute(path)


func _ghost_of(key: String, percent: float) -> GhostRun:
	var run := GhostRun.new()
	run.key = key
	run.record(0.5, 0.0, 0.0, 1.0, 0.0)
	run.finish(1.0, 1.0, 1.0, 1.0, percent)
	return run


func _footprint_of(sp: Dictionary) -> Rect2:
	var c := absf(cos(sp.r))
	var n := absf(sin(sp.r))
	var size := Vector2(c * sp.s.x + n * sp.s.z, n * sp.s.x + c * sp.s.z)
	return Rect2(Vector2(sp.p.x, sp.p.z) - size / 2.0, size)


func _test_port() -> void:
	print("Port")
	var port := CityGen.generate(42, 6, PortRules.THEME)
	_check(_hash(port) == 2443636890, "port seed 42 layout is pinned (%d)" % _hash(port))
	_check(_hash(port) == _hash(CityGen.generate(42, 6, PortRules.THEME))
		and _hash(port) != _hash(CityGen.generate(43, 6, PortRules.THEME)), "port is deterministic per seed")
	_check(_hash(CityGen.generate(42, 5, 0)) == 3394065743, "building the port leaves the city alone")
	for blocks in [2, 5, 6]:
		var specs := CityGen.generate(42, blocks, PortRules.THEME)
		var edge := PortRules.water_x(blocks)
		var half := CityGen.map_extent(blocks) / 2.0
		var wet := 0
		var ships := 0
		var bad_ships := 0
		var too_big := 0
		var loose := 0
		var overlaps := 0
		var at := {}
		var cargo: Array = []
		for sp in specs:
			var rect := _footprint_of(sp)
			if sp.k == "ship":
				ships += 1
				if rect.position.x < edge or rect.end.x > half:
					bad_ships += 1
			elif rect.end.x > edge:
				# Only the quay cranes reach out over the water, high above it.
				if not (sp.k == "crane_beam" and sp.p.y > PortRules.SHIPS.freighter.y):
					wet += 1
			if not HoleRules.fits(HoleRules.fit_size(maxf(sp.s.x, sp.s.z), sp.s.y), HoleRules.radius_for_level(11)) \
					and sp.k != "building":
				too_big += 1
			for base: Vector3 in sp.get("on", []):
				if not at.has(base) or absf(base.y + at[base].s.y - sp.p.y) > 0.001:
					loose += 1
			if sp.has("base"):
				at[sp.p] = sp
			if sp.k == "container":
				for other in cargo:
					if absf(other.p.y - sp.p.y) < 0.1 and other.p != sp.p \
							and _footprint_of(other).grow(-0.05).intersects(rect):
						overlaps += 1
				cargo.append(sp)
		var city := CityGen.generate(42, blocks, 0)
		_check(wet == 0, "nothing but ships is in the water with %d blocks (%d)" % [blocks, wet])
		_check(ships >= blocks and bad_ships == 0, "ships are moored inside the map with %d blocks" % blocks)
		_check(too_big == 0, "every port object fits a level 11 hole with %d blocks" % blocks)
		_check(loose == 0, "stacked things rest exactly on their holders with %d blocks (%d)" % [blocks, loose])
		_check(overlaps == 0, "containers do not overlap with %d blocks (%d)" % [blocks, overlaps])
		_check(specs.size() > city.size() * 0.7 and specs.size() < city.size() * 1.5,
			"port object count is near the city's with %d blocks (%d / %d)" % [blocks, specs.size(), city.size()])
		var movers_wet := specs.filter(func(sp) -> bool: return sp.get("m", false) and sp.p.x > edge - 2.0)
		_check(movers_wet.is_empty(), "no car starts in the water with %d blocks" % blocks)
	var low := Edible.new()
	var high := Edible.new()
	_check(not PortStacks.link(high, [Vector3.ZERO], {}), "nothing stacks on a missing holder")
	_check(PortStacks.link(high, [Vector3.ZERO], {Vector3.ZERO: low}) and low.supports == [high]
		and high.supporters == 1 and not high.grounded, "a stacked thing hangs on its holder")
	low.free()
	high.free()


func _test_events() -> void:
	print("Match events")
	_check(EventRules.allowed(true, false, false), "Classic and Battle get events")
	_check(not EventRules.allowed(false, false, false) and not EventRules.allowed(true, true, false)
		and not EventRules.allowed(true, false, true), "no events in Solo, the Daily or the menu")
	_check(is_equal_approx(EventRules.start_time(120.0, 0.0), 42.0)
		and is_equal_approx(EventRules.start_time(120.0, 1.0), 66.0), "the event starts mid-match")
	var kinds := {}
	for i in 30:
		kinds[EventRules.kind_for(i / 30.0)] = true
	_check(kinds.size() == 3 and EventRules.kind_for(1.0) == EventRules.Kind.BOSS, "every kind can come up")
	_check(EventRules.kind_from_flag("Meteor") == EventRules.Kind.METEOR
		and EventRules.kind_from_flag("cow") == -1, "--event names")
	_check(EventRules.can_start(50.0, 45.0, 70.0, false), "starts when its time has come")
	_check(not EventRules.can_start(40.0, 45.0, 80.0, false) and not EventRules.can_start(50.0, 45.0, 70.0, true)
		and not EventRules.can_start(100.0, 45.0, 20.0, false), "not early, in the Shift lesson or at the end")
	_check(EventRules.push_distance(0.0) == EventRules.METEOR_PUSH
		and EventRules.push_distance(EventRules.METEOR_REACH) == 0.0, "the impact push fades with distance")
	var turns := EventRules.truck_turns(Vector2i(0, 0), Vector2i(-1, 0), 7)
	_check(turns == [Vector2i(0, 1)], "the truck turns at a corner of the map")
	_check(not EventRules.truck_turns(Vector2i(3, 3), Vector2i(1, 0), 7).has(Vector2i(-1, 0)), "no U-turns")
	_check(EventRules.road_columns(7, -1, false).size() == 7, "events use every road of a plain city")
	_check(not EventRules.road_columns(7, 3, false).has(3), "no event on the railway")
	_check(EventRules.road_columns(7, -1, true) == [0, 1, 2, 3, 4, 5], "no event on the port's water")
	_check(not EventRules.truck_turns(Vector2i(5, 3), Vector2i(0, 1), 7, -1, true).has(Vector2i(1, 0))
		and EventRules.truck_turns(Vector2i(5, 3), Vector2i(0, 1), 7).has(Vector2i(1, 0)), "the truck never turns onto the water")
	var rail := EventRules.truck_turns(Vector2i(3, 3), Vector2i(1, 0), 7, 3)
	_check(rail == [Vector2i(1, 0)], "the truck never drives along the railway")
	_check(EventRules.car_limit(0.0, 2.0, 1.0, 20.0, 2.0) == 1.0, "a far obstacle does not stop a car")
	_check(EventRules.car_limit(15.0, 2.0, 16.0, 20.0, 2.0) == 15.5, "a car stops before an obstacle")
	_check(EventRules.car_limit(19.0, 2.0, 19.2, 20.0, 2.0) == 19.2, "a car already there drives on")
	var inner := Rect2(48, 48, 624, 1184)
	_check(EventRules.edge_point(inner, Vector2.RIGHT) == Vector2(672, 640)
		and EventRules.edge_point(inner, Vector2.UP) == Vector2(360, 48), "the pointer sits on the screen edge")
	var props := EventProps.new()
	var bodies: Array[Edible] = [props.truck(), props.meteorite()]
	for i in EventProps.ROBOT.size():
		bodies.append(props.robot_part(i))
	var ok := true
	var reachable := true
	for e in bodies:
		ok = ok and e.has_meta("bonus") and e.has_meta("event") and not e.breakable
		reachable = reachable and HoleRules.fits(e.fit_size, HoleRules.radius_for_level(6))
	_check(ok, "event objects are extra food and never fracture")
	_check(reachable, "every event object fits a level 6 hole")
	var apart := true
	for i in EventProps.ROBOT.size():
		for j in i:
			var a: Array = EventProps.ROBOT[i]
			var b: Array = EventProps.ROBOT[j]
			var gap: Vector3 = (a[2] - b[2]).abs() - (a[1] + b[1]) * 0.5
			apart = apart and maxf(gap.x, gap.z) > 0.05
	_check(apart, "robot parts do not overlap")
	for e in bodies:
		e.free()


func _test_team() -> void:
	print("Team rules")
	_check(TeamRules.allies(TeamRules.OWN, TeamRules.OWN) and TeamRules.allies(TeamRules.RIVALS, TeamRules.RIVALS), "one side is allied")
	_check(not TeamRules.allies(TeamRules.OWN, TeamRules.RIVALS), "the two sides are not")
	_check(not TeamRules.allies(TeamRules.NONE, TeamRules.NONE), "holes without a team have no allies")
	for size: int in TeamRules.SIZES:
		var own := 0
		for i in TeamRules.hole_count(size):
			if TeamRules.team_of(i, size) == TeamRules.OWN:
				own += 1
		_check(TeamRules.team_of(0, size) == TeamRules.OWN and own == size and TeamRules.hole_count(size) == size * 2,
			"%dv%d splits evenly, the player in the own team" % [size, size])
		for skin in Skins.count():
			var taken: Color = Skins.get_skin(skin).color
			var seen := {}
			for i in range(1, TeamRules.hole_count(size)):
				var c := TeamRules.color_of(i, size, taken)
				seen[c] = true
				_check(c != taken and TeamRules.COLORS[TeamRules.team_of(i, size)].has(c), "bot %d wears its team colour" % i)
			_check(seen.size() == size * 2 - 1, "no two bots share a colour")
	_check(TeamRules.clamp_size(0) == 2 and TeamRules.clamp_size(9) == 3, "the team size stays 2 or 3")
	_check(TeamRules.totals([1, 1, 2, 2], [10, 20, 5, 7]) == [30, 12], "team totals add up")
	_check(TeamRules.outcome(2, 1) == 1 and TeamRules.outcome(1, 2) == -1 and TeamRules.outcome(3, 3) == 0, "win, loss, draw")
	_check(TeamRules.share(25, 100) == 25 and TeamRules.share(0, 0) == 0, "the player's part in percent")
	var claims := PackedVector2Array([Vector2(10, 10)])
	_check(TeamRules.claim_factor(11, 10, claims) < 1.0 and TeamRules.claim_factor(40, 10, claims) == 1.0,
		"food next to a teammate's goal is worth less")
	var share := ShareCode.encode(ShareCode.letter_for("team", false), 5, 40)
	_check(share == "OH2-T-5-40-0-1-7" and ShareCode.decode(share).get("mode") == "T", "Team share codes use T")


func _test_challenge() -> void:
	print("Share codes")
	var code := ShareCode.encode("C", 123456, 4159, 3, 2, 9)
	_check(code == "OH2-C-123456-4159-3-2-9", "a code reads mode, seed, score and settings (%s)" % code)
	var full := {"mode": "C", "seed": 123456, "score": 4159, "theme": 3, "difficulty": 2, "bots": 9}
	_check(ShareCode.decode(" oh2-c-123456-4159-3-2-9 ") == full, "a code decodes, ignoring case and spaces")
	var round_trips := true
	for letter in ShareCode.MODES:
		var map_seed: int = 20261225 if letter == "D" else 987654
		for theme in ShareCode.MAX_THEME + 1:
			for difficulty in ShareCode.MAX_DIFFICULTY + 1:
				for bots in range(ShareCode.MIN_BOTS, ShareCode.MAX_BOTS + 1):
					var back := ShareCode.decode(ShareCode.encode(letter, map_seed, 652, theme, difficulty, bots))
					round_trips = round_trips and back == {"mode": letter, "seed": map_seed, "score": 652,
						"theme": theme, "difficulty": difficulty, "bots": bots}
	_check(round_trips, "every mode and setting survives a round trip")
	_check(ShareCode.decode(ShareCode.encode("C", -42, 1)).get("seed") == -42, "a negative typed seed survives")
	_check(ShareCode.decode(ShareCode.encode("C", 0, 0)).get("score") == 0, "zeros survive")

	var old := ShareCode.decode("OH1-C-123456-4159")
	_check(old == {"mode": "C", "seed": 123456, "score": 4159, "theme": 0, "difficulty": 1, "bots": 7},
		"an OH1 code decodes with the default settings")
	_check(ShareCode.decode("OH1-D-20261225-652").get("theme") == 20261225 % 6, "an OH1 Daily keeps its theme of the day")

	var message := "I scored 4159 in OpenHole! Beat it: OH2-C-123456-4159-3-2-9"
	_check(ShareCode.decode(message) == full, "the code is found in the English message")
	_check(ShareCode.decode("Мій результат в OpenHole: 4159! Побий: OH2-C-123456-4159-3-2-9.\nОсь!") == full,
		"the code is found in the Ukrainian message")
	_check(ShareCode.decode("(OH2\u2013C\u2011123456\u20144159-3-2-9)") == full, "dashes changed by a messenger still work")
	_check(ShareCode.decode("\u043e\u043d2-\u0441-123456-4159-3-2-9") == full, "Cyrillic look-alikes still work")
	_check(ShareCode.decode("OH2-C-1 or OH1-S-5-10").get("seed") == 5, "a broken code does not hide a good one")

	var bad := ["", "hello", "OH2", "OH2-C-1-1", "OH2-C-1-1-0-1", "OH2-C-1-1-0-1-7-7", "OH1-C-1", "OH1-C-1-1-1",
		"OH1-X-1-1", "OH1-T-1-1", "OH1-C-abc-1", "OH1-C--5-1", "OH1-C-5--1", "OH1-C-+5-1", "OH1-C-5-1x",
		"xOH1-C-5-1", "OH0-C-5-1", "OH01-C-5-1", "OH1-S-5-1001", "OH1-D-5-10", "OH1-D-20260230-10",
		"OH1-C-99999999999999999999-1", "OH1-C-9999999999999999999-1", "OH1-C-1-1000000000",
		"OH2-C-1-1-0-3-7", "OH2-C-1-1-0-1-2", "OH2-C-1-1-0-1-12", "a".repeat(5000) + " OH1-C-5-1"]
	var rejected := true
	for text: String in bad:
		if ShareCode.parse(text) != {"error": ShareCode.ERR_INVALID}:
			rejected = false
			print("  accepted or misreported: ", text.left(60))
	_check(rejected, "malformed codes are invalid")
	_check(ShareCode.parse("OH3-C-1-1").get("error") == ShareCode.ERR_NEWER, "a later version asks for an update")
	_check(ShareCode.parse("OH2-C-1-1-%d-1-7" % (ShareCode.MAX_THEME + 1)).get("error") == ShareCode.ERR_NEWER, "an unknown theme asks for an update")

	_check(ShareCode.letter_for("classic", true) == "D", "a Daily run is always mode D")
	_check(ShareCode.letter_for("battle", false) == "B" and ShareCode.letter_for("team", false) == "T", "Battle is B, Team is T")
	_check(ShareCode.score_text("S", 652) == "65.2%", "solo scores read as a percentage")
	_check(ShareCode.score_text("C", 4159) == "4159", "other scores read as points")
	_check(ShareCode.score_of(true, 65.24, 9) == 652 and ShareCode.score_of(false, 65.24, 9) == 9, "Solo scores are tenths")

	print("Challenge")
	var modes := ["classic", "solo", "battle"]
	_check(ChallengeRules.supported(full, modes, 6), "a known mode and theme can be played")
	_check(not ChallengeRules.supported(ShareCode.decode("OH2-T-1-1-0-1-7"), modes, 6)
		and ChallengeRules.supported(ShareCode.decode("OH2-T-1-1-0-1-7"), modes + ["team"], 6), "Team needs the Team mode")
	_check(not ChallengeRules.supported(ShareCode.decode("OH2-C-1-1-6-1-7"), modes, 6)
		and ChallengeRules.supported(ShareCode.decode("OH2-C-1-1-6-1-7"), modes, 7), "a new theme needs that theme")
	_check(not ChallengeRules.supported({}, modes, 6), "nothing is not playable")

	var settings := FakeSettings.new()
	var own := ChallengeRules.apply(settings, ShareCode.decode("OH2-D-20261201-500-4-2-9"), modes)
	_check(settings.mode == 1 and not settings.daily and settings.map_seed == 20261201 and not settings.random_seed
		and settings.map_theme == 4 and settings.difficulty == 2 and settings.bot_count == 9,
		"a past Daily is played as a plain Solo match on its seed")
	ChallengeRules.restore(settings, own)
	_check(settings.mode == 2 and settings.daily and settings.map_seed == 11 and settings.random_seed
		and settings.map_theme == 1 and settings.difficulty == 0 and settings.bot_count == 5,
		"the player's own settings come back")
	_check(not ChallengeRules.counts_for_records(ShareCode.decode("OH1-D-20261201-5")), "a Daily code writes no records")
	_check(ChallengeRules.counts_for_records(full) and ChallengeRules.counts_for_records({}), "other matches count as usual")
	_check(ChallengeRules.outcome(2, 1) == 1 and ChallengeRules.outcome(1, 1) == 0 and ChallengeRules.outcome(0, 1) == -1,
		"won, tied and lost against the goal")
	own = ChallengeRules.apply(settings, ShareCode.decode("OH2-T-1-1-0-1-5"), modes + ["team"])
	_check(settings.team_size == 3 and settings.bot_count == 5, "a Team code brings its team size and no bot count")
	ChallengeRules.restore(settings, own)
	_check(settings.team_size == 2, "the team size comes back")


class FakeSettings:
	var mode := 2
	var daily := true
	var map_theme := 1
	var team_size := 2
	var difficulty := 0
	var bot_count := 5
	var random_seed := true
	var map_seed := 11


func _test_perks() -> void:
	print("Perks")
	var ids := {}
	for p: Dictionary in Perks.LIST:
		ids[p.id] = true
		_check(p.has("name") and p.has("desc"), "perk %s has its strings" % p.id)
	_check(ids.size() == Perks.LIST.size() and Perks.LIST[0].id == Perks.NONE, "perk ids are unique, none first")
	_check(Perks.valid("bogus") == Perks.NONE and Perks.valid("magnet") == "magnet", "unknown perk ids fall back to none")
	_check(Perks.shift_bonus(Perks.NONE) == 0.0 and Perks.start_level(Perks.NONE) == 1
		and Perks.magnet_reach(Perks.NONE) == 1.0 and Perks.magnet_pull(Perks.NONE) == 1.0, "no perk changes nothing")
	_check(Perks.shift_bonus("shift") > 0.0 and Perks.start_level("level") == 2
		and Perks.magnet_reach("magnet") > 1.0 and Perks.magnet_pull("magnet") > 1.0, "each perk has its numbers")
	_check(HoleRules.level_for_points(HoleRules.points_for_level(Perks.start_level("level"))) == 2, "head start reaches level 2")
	_check(Perks.record_key("solo", Perks.NONE) == "solo" and Perks.record_key("solo", "shift") == "solo_perk_shift"
		and Perks.record_key("classic", "level") == "classic_perk_level", "perk matches have their own record keys")
	_check(Perks.counts_for_wins(Perks.NONE) and not Perks.counts_for_wins("magnet"), "a perk win is not a battle win")
	var plain := Hole.new()
	var perked := Hole.new()
	perked.shift_bonus = Perks.shift_bonus("shift")
	perked.magnet_reach = Perks.magnet_reach("magnet")
	perked.magnet_pull = Perks.magnet_pull("magnet")
	_check(is_equal_approx(perked.shift_duration() - plain.shift_duration(), Perks.shift_bonus("shift")), "Shift perk lengthens Shift")
	var composes := true
	for level in range(1, HoleRules.MAX_LEVEL + 1):
		plain.radius = HoleRules.radius_for_level(level)
		perked.radius = plain.radius
		var weak := perked.magnet_radius()
		var weak_pull := perked.magnet_strength()
		composes = composes and weak > plain.magnet_radius() and weak_pull > plain.magnet_strength()
		perked.effects[Powerup.Kind.MAGNET] = 1.0
		plain.effects[Powerup.Kind.MAGNET] = 1.0
		composes = composes and perked.magnet_radius() == plain.magnet_radius() and perked.magnet_radius() > weak \
			and perked.magnet_strength() == plain.magnet_strength() and perked.magnet_strength() > weak_pull
		perked.effects.clear()
		plain.effects.clear()
	_check(composes, "Magnet perk is stronger than the own pull and weaker than the bonus, at every level")
	plain.free()
	perked.free()


func _test_cosmetics() -> void:
	print("Cosmetics")
	_check(Cosmetics.TRAILS.size() == Cosmetics.Trail.size() and Cosmetics.EFFECTS.size() == Cosmetics.Swallow.size(),
		"one entry per enum value")
	_check(SwallowStyle.MAX_AMOUNT.size() == Cosmetics.EFFECTS.size(), "every effect has a particle cap")
	var names := {}
	var csv := FileAccess.get_file_as_string("res://i18n/strings.csv")
	for list in [Cosmetics.TRAILS, Cosmetics.EFFECTS]:
		var all := {}
		for i in list.size():
			var need: Array = list[i].need
			names[list[i].name] = true
			_check(csv.contains("\n%s," % list[i].name), "%s is translated" % list[i].name)
			_check(need[0] == "" or Cosmetics.NEED_TEXT.has(need[0]), "%s has condition text" % list[i].name)
			if need[0] != "":
				all[need[0]] = maxf(all.get(need[0], 0), need[1])
				_check(not Cosmetics.unlocked_with(list, {need[0]: need[1] - 1}, i), "%s is locked below the goal" % list[i].name)
				_check(Cosmetics.unlocked_with(list, {need[0]: need[1]}, i), "%s unlocks at the goal" % list[i].name)
		_check(list[0].need[0] == "" and Cosmetics.unlocked_with(list, {}, 0), "the default is free")
		for i in list.size():
			_check(Cosmetics.unlocked_with(list, all, i), "%s can be unlocked" % list[i].name)
		_check(Cosmetics.item(list, -1) == list[0] and Cosmetics.item(list, 99) == list[list.size() - 1],
			"indexes out of range are clamped")
	_check(names.size() == Cosmetics.TRAILS.size() + Cosmetics.EFFECTS.size(), "names are unique")
	var lines := Cosmetics.new_lines({}, {"total_eaten": 1500})
	_check(lines.size() == 2, "a trail and an effect unlocked together give two result lines")
	_check(Cosmetics.new_lines({"total_eaten": 1500}, {"total_eaten": 1600}).is_empty(), "nothing is announced twice")


func _test_flat_models() -> void:
	print("Flat models")
	var lib := ModelLibrary.new()
	for kind in ["car", "person", "tree", "building"]:
		var info := lib.pick(kind, Vector3(3, 0, 7))
		var mesh := lib.flat_mesh(info)
		var box: AABB = info.aabb
		_check(mesh.get_surface_count() <= 3 and mesh.surface_get_material(0) != null, "%s is one mesh with its materials" % kind)
		_check(mesh.get_aabb().get_center().length() < box.size.length() * 0.2, "%s is centred" % kind)
		_check(absf(mesh.get_aabb().size.y / box.size.y - 1.0) < 0.15, "%s keeps its height" % kind)
		_check(lib.flat_mesh(info) == mesh, "%s is joined once" % kind)


func _test_paint_jobs() -> void:
	var sedan := "res://assets/kenney/cars/sedan.glb"
	_check(PaintJobs.count(sedan) == PaintJobs.PER_CAR and PaintJobs.count("res://assets/kenney/cars/taxi.glb") == 1,
		"cars come in many colours, taxis stay taxis")
	var cars := {}
	for model: String in PaintJobs.CAR_BODY:
		var own := {}
		for i in PaintJobs.PER_CAR:
			own[PaintJobs.swaps("res://assets/kenney/cars/%s.glb" % model, i)[0][1]] = true
		_check(own.size() == PaintJobs.PER_CAR, "%s: every look is another colour" % model)
		cars.merge(own)
	_check(cars.size() == PaintJobs.CAR_COLORS.size(), "together the cars use every colour")
	var uv := PackedVector2Array([Vector2(6.75, 1.5) / PaintJobs.GRID, Vector2(1.2, 2.5) / PaintJobs.GRID])
	var target: Vector2i = PaintJobs.swaps(sedan, 1)[0][1]
	var painted := PaintJobs.repaint(uv, sedan, 1)
	_check(Vector2i((painted[0] * PaintJobs.GRID).floor()) == target and painted[1] == uv[1], "only the body is repainted")
	_check(PaintJobs.pick(sedan, Vector3(3, 0, 7)) == PaintJobs.pick(sedan, Vector3(3, 0, 7)), "the colour follows the position")
	var lib := ModelLibrary.new()
	for kind in ["car", "house"]:
		for x in 40:
			var info := lib.pick(kind, Vector3(x * 3.7, 0, 7))
			var paint := PaintJobs.pick(info.path, Vector3(x * 3.7, 0, 7))
			var mesh := lib.painted_mesh(info, paint)
			if mesh != lib.painted_mesh(info, paint) or mesh.get_surface_count() != lib.flat_mesh(info).get_surface_count() \
					or mesh.surface_get_material(0) != lib.flat_mesh(info).surface_get_material(0):
				_check(false, "%s keeps its material and is painted once" % info.path)
	var walls := {}
	for x in 200:
		walls[ThemePalettes.vary(Color.WHITE, ThemePalettes.CITY, Vector3(x * 1.7, 0, 5))] = true
	_check(walls.size() == ThemePalettes.MORE_CITY.size() + 1, "every extra wall colour gets used")


func _test_living_skins() -> void:
	print("Living skins")
	var names := ["SKIN_EYE", "SKIN_VORTEX", "SKIN_KRAKEN"]
	var patterns := [Skins.Pattern.EYE, Skins.Pattern.VORTEX, Skins.Pattern.KRAKEN]
	var needs := [["classic", 2000], ["shift_kills", 10], ["battle_wins", 3]]
	var csv := FileAccess.get_file_as_string("res://i18n/strings.csv")
	for k in names.size():
		var i := 14 + k
		var skin := Skins.get_skin(i)
		var need: Array = needs[k]
		_check(skin.name == names[k] and skin.pattern == patterns[k] and skin.need == need, "%s keeps its index" % names[k])
		_check(Skins.unlocked_with({need[0]: need[1]}, i) and not Skins.unlocked_with({need[0]: need[1] - 1}, i),
			"%s unlocks at its goal" % names[k])
		_check(csv.contains("\n%s," % names[k]), "%s is translated" % names[k])
		for team: int in TeamRules.COLORS:
			_check(not TeamRules.COLORS[team].has(skin.color), "%s is not a team colour" % names[k])
	_check(MawMesh.tongues(SkinMeshes.ARMS, SkinMeshes.ARM_SEGMENTS).surface_get_array_len(0)
		== SkinMeshes.ARMS * (SkinMeshes.ARM_SEGMENTS + 1) * MawMesh.SIDES, "every tentacle is in the one mesh")
	var vortex := SkinMeshes.vortex()
	_check(vortex.get_surface_count() == 1 and vortex.get_aabb().size.x > 2.4, "the vortex is one mesh, its disc wider than the hole")


func _test_explosives() -> void:
	print("Explosives")
	var plot := ExplosiveRules.footprint(ExplosiveRules.Kind.BARREL, CityGen.map_extent(6) / 2.0 - CityGen.ROAD - 15.0, 0.0)
	plot.position.y = -CityGen.map_extent(6) / 2.0 + CityGen.ROAD + 10.0
	_check(not ExplosiveRules.forbidden(plot, 6) and ExplosiveRules.forbidden(plot, 6, AirportRules.road_edge(6)),
		"no fuel on the airfield")
	var half := CityGen.map_extent(4) / 2.0
	var block := -half + CityGen.ROAD + CityGen.BLOCK / 2.0
	_check(not ExplosiveRules.forbidden(Rect2(block - 1, block - 1, 2, 2), 4), "a block is free ground")
	_check(ExplosiveRules.forbidden(Rect2(-half + 1, block, 2, 2), 4), "roads are forbidden")
	_check(ExplosiveRules.forbidden(Rect2(block, -half + CityGen.ROAD - 1, 2, 2), 4), "no overhang onto a road")
	_check(ExplosiveRules.forbidden(Rect2(half + 5, block, 1, 1), 4), "off the map is forbidden")
	_check(ExplosiveRules.forbidden(Rect2(PortRules.water_x(4) + 2, block, 1, 1), 4), "water is forbidden")
	_check(ExplosiveRules.chain_delay(10.0) > ExplosiveRules.chain_delay(1.0), "farther charges go off later")
	_check(ExplosiveRules.chain_delay(0.0) > ExplosiveRules.BLOW_GAP, "a chain is spread over time")
	_check(HoleRules.fits(HoleRules.fit_size(0.95, 1.25), HoleRules.radius_for_level(1)), "a starting hole swallows a barrel")
	var factory := EdibleFactory.new()
	var meshes := ExplosiveMeshes.new()
	var station := meshes.build(factory, ExplosiveRules.Kind.STATION, Vector3.ZERO)
	_check(station.has_meta("bonus"), "explosives are outside the city totals")
	_check(HoleRules.radius_for_level(ExplosiveRules.STATION_TRIGGER_LEVEL) < station.fit_size,
		"a station goes off before a hole can swallow it whole")
	_check(not ExplosiveRules.sets_off_station(4) and ExplosiveRules.sets_off_station(5), "stations go off from level 5")
	var parts := meshes.parts(factory, station)
	var sum := 0
	var overlap := false
	var boxes: Array[AABB] = []
	for p in parts:
		sum += p.points
		var box := AABB(p.position - p.size / 2.0, p.size)
		for other in boxes:
			overlap = overlap or other.intersects(box)
		boxes.append(box)
		p.free()
	_check(absi(sum - station.points) <= parts.size(), "a wrecked station is worth what it was")
	_check(not overlap, "station parts do not start inside each other")
	station.free()


func _test_replay() -> void:
	print("Replay")
	var ring := FrameRing.new(4)
	for i in 6:
		ring.push()
	_check(ring.count == 4 and ring.slot(0) == 2 and ring.slot(3) == 1, "a full ring keeps the newest frames in order")
	ring.clear()
	_check(ring.count == 0 and ring.push() == 0, "a cleared ring starts over")
	_check(ReplayRules.bite(0, 500, false) == 0.0, "a shifted bite that paid nothing is worth nothing")
	_check(ReplayRules.bite(50, 40, false) > ReplayRules.bite(50, 5, false), "a big bite beats the same points in crumbs")
	_check(ReplayRules.bite(50, 40, true) == 50.0, "a chunk is not a big bite")
	var plain := ReplayRules.kill(100, false, false)
	_check(ReplayRules.kill(100, true, false) > plain and ReplayRules.kill(100, false, true) > plain,
		"Shift and crown kills beat a plain kill")
	var finder := MomentFinder.new()
	finder.add(1.0, ReplayRules.MIN_SCORE * 0.5)
	_check(not finder.pending(), "a small bite is no moment")
	finder.add(1.5, ReplayRules.MIN_SCORE)
	_check(finder.pending() and not finder.due(1.6) and finder.due(1.5 + ReplayRules.TAIL),
		"a moment is copied after its tail")
	finder.take()
	var first := finder.best
	_check(is_equal_approx(first, ReplayRules.MIN_SCORE * 1.5) and not finder.pending(), "points close together add up")
	_check(is_equal_approx(finder.recent(20.0), 0.0), "old points leave the window")
	finder.add(20.0, first * 1.05)
	_check(not finder.pending(), "a barely better moment keeps the old clip")
	finder.add(40.0, first * 2.0)
	_check(finder.pending(), "a clearly better moment replaces it")
	for i in 40:
		finder.add(60.0 + i * 0.5, ReplayRules.MIN_SCORE)
	_check(finder.recent(79.5) <= ReplayRules.MIN_SCORE * MomentFinder.SPAN, "a moment spans only part of a clip")


func _test_airport() -> void:
	print("Airport")
	var theme := AirportRules.THEME
	var a := CityGen.generate(42, 6, theme)
	_check(_hash(a) == _hash(CityGen.generate(42, 6, theme))
		and _hash(a) != _hash(CityGen.generate(43, 6, theme)), "airport is deterministic per seed")
	_check(_hash(CityGen.generate(42, 5, 0)) == 3394065743, "building the airport leaves the city alone")
	for blocks in [2, 5, 6]:
		var specs := CityGen.generate(42, blocks, theme)
		var x0 := AirportRules.field_x(blocks)
		var half := CityGen.map_extent(blocks) / 2.0
		var runway := AirportRules.runway_x(blocks)
		var outside := 0
		var cars := 0
		var too_big := 0
		var loose := 0
		var on_runway := 0
		var overlaps := 0
		var at := {}
		var placed: Array = []
		var count := {}
		for sp in specs:
			var rect := _footprint_of(sp)
			count[sp.k] = count.get(sp.k, 0) + 1
			if AirportMeshes.KINDS.has(sp.k):
				if rect.position.x < x0 or rect.end.x > half or absf(sp.p.z) > half:
					outside += 1
				if rect.end.x > runway - 8.0 and rect.position.x < runway + 8.0 and sp.k != "runway_light":
					on_runway += 1
				if not sp.has("on"):
					for other: Rect2 in placed:
						if other.intersects(rect.grow(-0.05)):
							overlaps += 1
							break
					placed.append(rect)
			elif (sp.k in ["car", "bus", "building", "house", "tree", "lamp"] and rect.end.x > x0) \
					or (sp.get("m", false) and absf(sin(sp.r)) > 0.5 and sp.p.x > x0 - CityGen.ROAD):
				cars += 1
			if not HoleRules.fits(HoleRules.fit_size(maxf(sp.s.x, sp.s.z), sp.s.y), HoleRules.radius_for_level(11)) \
					and sp.k != "building":
				too_big += 1
			for base: Vector3 in sp.get("on", []):
				if not at.has(base) or absf(base.y + at[base].s.y - sp.p.y) > 0.001:
					loose += 1
			if sp.has("base"):
				at[sp.p] = sp
		var city := CityGen.generate(42, blocks, 0)
		_check(outside == 0, "airfield things stay on the airfield with %d blocks (%d)" % [blocks, outside])
		_check(cars == 0, "the city and its traffic stay off the airfield with %d blocks (%d)" % [blocks, cars])
		_check(on_runway == 0, "the runway is clear with %d blocks (%d)" % [blocks, on_runway])
		_check(overlaps == 0, "airfield things do not overlap with %d blocks (%d)" % [blocks, overlaps])
		_check(too_big == 0, "every airport object fits a level 11 hole with %d blocks" % blocks)
		_check(loose == 0, "stacked things rest exactly on their holders with %d blocks (%d)" % [blocks, loose])
		_check(count.get("prop", 0) > 0, "there are light aircraft with %d blocks" % blocks)
		if blocks > 2:
			_check(count.get("jet", 0) >= 3 and count.get("tower_cab", 0) == 1 and count.get("terminal", 0) > 5
				and count.get("hangar_roof", 0) >= 2, "airliners, terminal, tower and hangars with %d blocks" % blocks)
		_check(specs.size() > city.size() * 0.6 and specs.size() < city.size() * 1.5,
			"airport object count is near the city's with %d blocks (%d / %d)" % [blocks, specs.size(), city.size()])
	var half := CityGen.map_extent(6) / 2.0
	_check(AirportRules.altitude(-half - AirportRules.LEAD, half) > 10.0 and AirportRules.altitude(0.0, half) == 0.0
		and AirportRules.altitude(half + AirportRules.LEAD, half) > 10.0, "the plane lands, rolls and takes off")
	_check(AirportRules.plane_speed(0.0, half) >= AirportRules.ROLL_SPEED, "it never stops on the runway")
	_check(EventRules.road_columns(7, -1, true, 2) == [0, 1, 2, 3, 4], "no event on the airfield")
	_check(not EventRules.truck_turns(Vector2i(4, 3), Vector2i(0, 1), 7, -1, true, 2).has(Vector2i(1, 0)),
		"the truck never turns onto the airfield")
	var factory := EdibleFactory.new()
	for kind: String in AirportMeshes.KINDS:
		var size := AirportRules.size_of(kind)
		var e := factory.build({"k": kind, "p": Vector3.ZERO, "r": 0.0, "s": size, "c": Color.RED})
		var mesh: Mesh = (e.get_child(1) as MeshInstance3D).mesh
		var box := mesh.get_aabb()
		_check(e.transform.basis.is_equal_approx(Basis.IDENTITY) and mesh.get_surface_count() == 1
			and box.size.x <= size.x * 1.12 and box.size.y <= size.y * 1.12 and box.size.z <= size.z * 1.12
			and box.position.y > -size.y / 2.0 - 0.08,
			"%s is one mesh inside its collider %s / %s" % [kind, box.size, size])
		e.free()

