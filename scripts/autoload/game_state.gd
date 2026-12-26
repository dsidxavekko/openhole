extends Node
## Match settings shared between the menu and the game scene, plus player options.

signal graphics_changed

enum Mode { CLASSIC, SOLO, BATTLE, TEAM }
enum MapTheme { CITY, SUBURB, NIGHT, MEXICO, WINTER, RAILWAY, PORT, AIRPORT }
enum Difficulty { EASY, NORMAL, HARD }

## tr() keys per MapTheme value, in order.
const THEME_KEYS := ["THEME_CITY", "THEME_SUBURB", "THEME_NIGHT", "THEME_MEXICO", "THEME_WINTER", "THEME_RAILWAY", "THEME_PORT", "THEME_AIRPORT"]

const MODE_KEYS := ["classic", "solo", "battle", "team"]
const DIFFICULTY_KEYS := ["DIFF_EASY", "DIFF_NORMAL", "DIFF_HARD"]
## Bot skill range and how soon bots start hunting other holes, per difficulty.
const BOT_SKILL := [Vector2(0.2, 0.45), Vector2(0.3, 0.7), Vector2(0.6, 0.95)]
const BOT_CHASE_START := [25.0, 15.0, 8.0]
## Minimum seconds between a bot's Shift uses, per difficulty (0 = whenever).
## Easy bots never shift; Normal ones shift sparingly; Hard ones freely.
const BOT_SHIFT_GAP := [9999.0, 30.0, 0.0]
## Share of city points bots keep at the start of a match (see BotAI.start_gain).
const BOT_START_GAIN := [0.1, 0.4, 1.0]
const MIN_BOTS := 3
const MAX_BOTS := 11

var mode: int = Mode.CLASSIC
var map_theme: int = MapTheme.CITY
var random_seed := true
var map_seed := 1
## One-shot: the next match reuses `map_seed` although maps are random.
var replay_seed := false
## Daily challenge: Solo on a map that is the same for everyone on that date.
var daily := false
## Day key the running match started on, 0 outside a match. Everything about a
## match uses this day, even when it finishes after midnight.
var match_day := 0
## Set by "-- --autoplay": the player hole is driven by a bot (smoke tests).
var autoplay := false

# Options (saved).
var bot_count := 7
## Holes per side in the Team mode (2 or 3).
var team_size := 2
var difficulty: int = Difficulty.NORMAL
var vibration := true
var volume := 0.8
## Music only; `volume` is the master.
var music_volume := 0.5
var shake := true
var show_fps := false
var skin := 0
## Indices into Cosmetics.TRAILS and Cosmetics.EFFECTS.
var trail := 0
var swallow_fx := 0
var graphics := 2
var left_handed := false
var flashes := true
## Solo and Daily show the best run on the same city as a ghost.
var ghost := true
## Perk picked in the menu (a Perks id); matches ask active_perk().
var perk := Perks.NONE
var joystick_size := JoystickPrefs.DEFAULT
var joystick_gain := JoystickPrefs.DEFAULT
## Achievements unlocked in the last match, shown as a toast in the menu.
var pending_achievements: Array[String] = []
## The friend's code being played (a ShareCode.decode() result), empty otherwise.
## Its settings replace the player's own until end_challenge(); nothing is saved.
var challenge := {}
var _own_settings := {}


func _ready() -> void:
	Gamepad.setup_actions()
	autoplay = "--autoplay" in OS.get_cmdline_user_args()
	var lang: String = Save.get_setting("lang", "")
	if lang == "":
		lang = "uk" if OS.get_locale_language() == "uk" else "en"
	# Dev helper for screenshots: "-- --lang=en" overrides the language without saving it.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--lang="):
			lang = arg.trim_prefix("--lang=")
	TranslationServer.set_locale(lang)
	map_theme = clampi(Save.get_setting("theme", MapTheme.CITY), 0, THEME_KEYS.size() - 1)
	# Dev helper for screenshots: "-- --theme=city|suburb|night|mexico|winter|railway|port|airport" overrides the theme without saving.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--theme="):
			map_theme = clampi(["city", "suburb", "night", "mexico", "winter", "railway", "port", "airport"].find(arg.trim_prefix("--theme=").to_lower()), 0, THEME_KEYS.size() - 1)
	bot_count = clampi(Save.get_setting("bots", 7), MIN_BOTS, MAX_BOTS)
	team_size = TeamRules.clamp_size(Save.get_setting("team_size", 2))
	# Dev helper: "-- --team-size=2|3" without saving.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--team-size="):
			team_size = TeamRules.clamp_size(arg.trim_prefix("--team-size=").to_int())
	difficulty = clampi(Save.get_setting("difficulty", Difficulty.NORMAL), 0, 2)
	vibration = Save.get_setting("vibration", true)
	volume = Save.get_setting("volume", 0.8)
	music_volume = Save.get_setting("music", 0.5)
	shake = Save.get_setting("shake", true)
	show_fps = Save.get_setting("fps", false)
	skin = clampi(Save.get_setting("skin", 0), 0, Skins.count() - 1)
	var mobile := OS.has_feature("mobile")
	graphics = GraphicsQuality.allowed_level(Save.get_setting("graphics", GraphicsQuality.default_level(mobile)), mobile)
	left_handed = Save.get_setting("left_handed", false)
	flashes = Save.get_setting("flashes", true)
	ghost = Save.get_setting("ghost", true)
	joystick_size = JoystickPrefs.clamp_index(Save.get_setting("joystick_size", JoystickPrefs.DEFAULT))
	joystick_gain = JoystickPrefs.clamp_index(Save.get_setting("joystick_gain", JoystickPrefs.DEFAULT))
	# Dev helper for screenshots: "-- --quality=low|medium|high".
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--quality="):
			graphics = GraphicsQuality.allowed_level(["low", "medium", "high"].find(arg.trim_prefix("--quality=").to_lower()), mobile)
	# Dev helper for screenshots: "-- --left-handed" previews the mirrored HUD.
	if "--left-handed" in OS.get_cmdline_user_args():
		left_handed = true
	# Smoke runs ignore the saved perk. Dev flag, not saved: "-- --perk=shift|level|magnet".
	if not autoplay:
		perk = Perks.valid(str(Save.get_setting("perk", Perks.NONE)))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--perk="):
			perk = Perks.valid(arg.trim_prefix("--perk=").to_lower())
	if not Skins.is_unlocked(skin):
		skin = 0
	_load_cosmetics()
	apply_volume()
	apply_graphics()


func _load_cosmetics() -> void:
	trail = clampi(Save.get_setting("trail", 0), 0, Cosmetics.TRAILS.size() - 1)
	if not Cosmetics.is_unlocked(Cosmetics.TRAILS, trail):
		trail = 0
	swallow_fx = clampi(Save.get_setting("swallow_fx", 0), 0, Cosmetics.EFFECTS.size() - 1)
	if not Cosmetics.is_unlocked(Cosmetics.EFFECTS, swallow_fx):
		swallow_fx = 0
	# Dev helpers for screenshots: "-- --skin=N --trail=N --effect=N", locked or not, not saved.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--skin="):
			skin = clampi(arg.trim_prefix("--skin=").to_int(), 0, Skins.count() - 1)
		elif arg.begins_with("--trail="):
			trail = clampi(arg.trim_prefix("--trail=").to_int(), 0, Cosmetics.TRAILS.size() - 1)
		elif arg.begins_with("--effect="):
			swallow_fx = clampi(arg.trim_prefix("--effect=").to_int(), 0, Cosmetics.EFFECTS.size() - 1)


func _exit_tree() -> void:
	UiTheme.clear_cache()


func set_language(code: String) -> void:
	TranslationServer.set_locale(code)
	Save.set_setting("lang", code)


## Changes an option and saves it. `key` is the variable name, `save_key` the config key.
func set_option(key: String, save_key: String, value: Variant) -> void:
	set(key, value)
	Save.set_setting(save_key, value)
	if key == "volume":
		apply_volume()
	elif key == "graphics":
		apply_graphics()


## Applies the chosen quality preset to rendering and notifies the live scene.
func apply_graphics() -> void:
	var p := GraphicsQuality.preset(graphics)
	Engine.max_fps = int(p["fps"])
	RenderingServer.directional_shadow_atlas_set_size(int(p["shadow"]), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(int(p["soft"]))
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.msaa_3d = int(p["msaa"])
		tree.root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		_apply_render_scale()
		if not tree.root.size_changed.is_connected(_apply_render_scale):
			tree.root.size_changed.connect(_apply_render_scale)
	graphics_changed.emit()


func _apply_render_scale() -> void:
	var root := get_tree().root
	var scale := GraphicsQuality.render_scale(graphics, mini(root.size.x, root.size.y), OS.has_feature("mobile"))
	if not is_equal_approx(root.scaling_3d_scale, scale):
		root.scaling_3d_scale = scale


func apply_volume() -> void:
	var bus := AudioServer.get_bus_index("Master")
	# Dev runs from the editor binary are silent; exported builds (even
	# debug-signed ones) keep sound.
	AudioServer.set_bus_mute(bus, volume <= 0.01 or OS.has_feature("editor"))
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume, 0.01)))


func vibrate(ms: int) -> void:
	if vibration:
		Input.vibrate_handheld(ms)


func mode_key() -> String:
	return MODE_KEYS[mode]


## The perk that applies to the match being set up or played. Everything about
## perks asks here: add further bans to this condition.
func active_perk() -> String:
	var banned := daily or challenge_active()
	return Perks.NONE if banned else perk


## Key for records: daily runs have their own record per date, perk matches
## their own per perk.
func record_key() -> String:
	return daily_key() if daily else Perks.record_key(mode_key(), active_perk())


func daily_key() -> String:
	return "daily_%d" % daily_seed()


## Shift uses accumulated in today's Daily runs.
func daily_shifts_key() -> String:
	return "daily_shifts_%d" % daily_seed()


## Today's day key by the system clock.
func today() -> int:
	return DailyDate.key(Time.get_date_dict_from_system())


func begin_match_day() -> void:
	match_day = today()


func end_match_day() -> void:
	match_day = 0


## The day of the running match; today outside one.
func daily_seed() -> int:
	return match_day if match_day > 0 else today()


## Day key `days` before daily_seed() (1 = yesterday).
func daily_seed_offset(days: int) -> int:
	return DailyDate.days_before(daily_seed(), days)


## Days in a row with a finished Daily; 0 once the streak is broken.
func daily_streak() -> int:
	var last := int(Save.get_setting("daily_last", 0))
	if last != daily_seed() and last != daily_seed_offset(1):
		return 0
	return int(Save.get_setting("daily_streak", 0))


## Today's Daily twist, or NONE outside the Daily.
func daily_mod() -> int:
	if ChallengeRules.is_daily(challenge):
		return DailyMods.for_seed(challenge.seed)
	return DailyMods.for_seed(daily_seed()) if daily and mode == Mode.SOLO else DailyMods.Kind.NONE


func challenge_active() -> bool:
	return not challenge.is_empty()


func challenge_supported(data: Dictionary) -> bool:
	return ChallengeRules.supported(data, MODE_KEYS, THEME_KEYS.size())


## Switches to the settings of a friend's code; false when this build lacks them.
func begin_challenge(data: Dictionary) -> bool:
	end_challenge()
	if not challenge_supported(data):
		return false
	challenge = data
	_own_settings = ChallengeRules.apply(self, data, MODE_KEYS)
	return true


func end_challenge() -> void:
	ChallengeRules.restore(self, _own_settings)
	_own_settings = {}
	challenge = {}


## The weekly goal and how far this week has got, as {stat, text, need, progress}.
func weekly_status() -> Dictionary:
	var week := DailyDate.monday_of(daily_seed())
	var out := WeeklyChallenge.for_week(week)
	out.progress = WeeklyChallenge.progress_in(int(Save.get_setting("weekly_week", 0)),
		int(Save.get_setting("weekly_progress", 0)), week)
	return out


## Adds a finished match to the week it started in; returns its results lines.
func submit_weekly(match_stats: Dictionary) -> Array:
	var next := WeeklyChallenge.after_match(int(Save.get_setting("weekly_week", 0)),
		int(Save.get_setting("weekly_progress", 0)), bool(Save.get_setting("weekly_paid", false)),
		daily_seed(), today(), match_stats)
	if next.is_empty():
		return []
	Save.set_setting("weekly_week", next.week)
	Save.set_setting("weekly_progress", next.progress)
	Save.set_setting("weekly_paid", next.paid)
	var goal := WeeklyChallenge.for_week(next.week)
	if next.completed:
		Save.add_counter("weekly_done")
		return [tr("WEEKLY_COMPLETE") % (tr(goal.text) % goal.need)]
	return [tr("WEEKLY_PROGRESS") % [next.progress, goal.need]]


## Bitmask of today's finished missions (0 on a new day).
func missions_mask() -> int:
	if int(Save.get_setting("missions_day", 0)) != daily_seed():
		return 0
	return int(Save.get_setting("missions_mask", 0))


func match_time() -> float:
	return DailyMods.match_time(150.0 if mode == Mode.BATTLE else 120.0, daily_mod())


func city_blocks() -> int:
	return 5 if mode == Mode.SOLO else 6


func match_theme() -> int:
	return daily_seed() % THEME_KEYS.size() if daily else map_theme


func resolve_seed() -> int:
	if daily:
		map_seed = daily_seed()
	elif random_seed and not replay_seed:
		map_seed = randi() % 1000000
	replay_seed = false
	return map_seed


func bot_skill_range() -> Vector2:
	return BOT_SKILL[difficulty]


func bot_chase_start() -> float:
	return BOT_CHASE_START[difficulty]


func bot_start_gain() -> float:
	return BOT_START_GAIN[difficulty]


func bot_shift_gap() -> float:
	return BOT_SHIFT_GAP[difficulty]


## The focus ring only shows while the player navigates with keys or a pad;
## touches and the mouse hide it.
func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton \
			or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		UiTheme.set_nav_visible(true)
	elif event is InputEventMouseButton or event is InputEventScreenTouch:
		UiTheme.set_nav_visible(false)
