class_name SettingsPanel
extends VBoxContainer
## Options list. In the menu it also shows match options (bots, difficulty, map);
## in the pause screen only things that can change mid-match.

signal changed
signal language_changed

var in_menu := true
var _body: VBoxContainer
## Menu only; sized by the menu to fit the screen (UiTheme.fit_scroll).
var scroll: ScrollContainer


func _init(p_in_menu := true) -> void:
	in_menu = p_in_menu


func _ready() -> void:
	add_theme_constant_override("separation", 18)
	_build()


func _build() -> void:
	for c in get_children():
		c.queue_free()
	add_child(UiTheme.label(tr("SETTINGS"), 44, HORIZONTAL_ALIGNMENT_CENTER, 800))
	if in_menu:
		scroll = ScrollContainer.new()
		scroll.follow_focus = true
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		add_child(scroll)
		_body = VBoxContainer.new()
		_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_body.add_theme_constant_override("separation", 18)
		scroll.add_child(_body)
	else:
		_body = self

	if in_menu:
		_row(tr("LANGUAGE"), _cycler(
			func(): return "English" if TranslationServer.get_locale().begins_with("en") else "Українська",
			func(dir: int):
				GameState.set_language("uk" if dir > 0 else "en")
				language_changed.emit()))

	_row(tr("SOUND"), VolumeSlider.new("volume", "volume"))
	_row(tr("MUSIC"), VolumeSlider.new("music_volume", "music"))

	_toggle(tr("VIBRATION"), "vibration", "vibration")
	_toggle(tr("CAMERA_SHAKE"), "shake", "shake")
	_toggle(tr("SHOW_FPS"), "show_fps", "fps")

	_row(tr("QUALITY"), _cycler(
		func(): return tr(GraphicsQuality.name_key(GameState.graphics)),
		func(dir: int): GameState.set_option("graphics", "graphics",
			posmod(GameState.graphics + dir, GraphicsQuality.level_count(OS.has_feature("mobile"))))))
	_toggle(tr("LEFT_HANDED"), "left_handed", "left_handed")
	_toggle(tr("FLASHES"), "flashes", "flashes")
	_row(tr("JOY_SIZE"), _cycler(
		func(): return tr(JoystickPrefs.NAMES[GameState.joystick_size]),
		func(dir: int): GameState.set_option("joystick_size", "joystick_size",
			JoystickPrefs.clamp_index(GameState.joystick_size + dir))))
	_row(tr("JOY_SENS"), _cycler(
		func(): return tr(JoystickPrefs.NAMES[GameState.joystick_gain]),
		func(dir: int): GameState.set_option("joystick_gain", "joystick_gain",
			JoystickPrefs.clamp_index(GameState.joystick_gain + dir))))

	if not in_menu:
		return
	_body.add_child(_separator())
	_row(tr("DIFFICULTY"), _cycler(func(): return tr(GameState.DIFFICULTY_KEYS[GameState.difficulty]),
		func(dir: int): GameState.set_option("difficulty", "difficulty", posmod(GameState.difficulty + dir, 3))))
	_row(tr("BOTS"), _cycler(func(): return str(GameState.bot_count),
		func(dir: int): GameState.set_option("bot_count", "bots",
			clampi(GameState.bot_count + dir, GameState.MIN_BOTS, GameState.MAX_BOTS))))
	_row(tr("MAP_THEME"), _cycler(
		func(): return tr(GameState.THEME_KEYS[GameState.map_theme]),
		func(dir: int): GameState.set_option("map_theme", "theme",
			posmod(GameState.map_theme + dir, GameState.THEME_KEYS.size()))))

	var seed_edit := LineEdit.new()
	seed_edit.text = str(GameState.map_seed)
	seed_edit.custom_minimum_size = Vector2(200, 0)
	seed_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	seed_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	seed_edit.editable = not GameState.random_seed
	seed_edit.text_changed.connect(func(t: String):
		if t.is_valid_int():
			GameState.map_seed = t.to_int())
	var random := CheckButton.new()
	random.button_pressed = GameState.random_seed
	random.toggled.connect(func(on: bool):
		GameState.random_seed = on
		seed_edit.editable = not on
		Sfx.play("ui"))
	_row(tr("RANDOM_MAP"), random)
	_row(tr("SEED"), seed_edit)
	_toggle(tr("GHOST_SHOW"), "ghost", "ghost")


func _row(text: String, control: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var l := UiTheme.label(text, 30, HORIZONTAL_ALIGNMENT_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Long translations wrap instead of pushing the panel off a narrow screen.
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 260
	row.add_child(l)
	if control is HSlider:
		control.custom_minimum_size.x = 260
		control.size_flags_horizontal = Control.SIZE_FILL
	row.add_child(control)
	_body.add_child(row)


func _toggle(text: String, var_name: String, save_key: String) -> void:
	var cb := CheckButton.new()
	cb.button_pressed = GameState.get(var_name)
	cb.toggled.connect(func(on: bool):
		GameState.set_option(var_name, save_key, on)
		Sfx.play("ui")
		if on and var_name == "vibration":
			GameState.vibrate(30)
		changed.emit())
	_row(text, cb)


## "‹ value ›" selector. `get_text` returns the label, `step` is called with -1/+1.
func _cycler(get_text: Callable, step: Callable) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var value := UiTheme.label(get_text.call(), 30, HORIZONTAL_ALIGNMENT_CENTER, 700)
	value.custom_minimum_size.x = 190
	for dir in [-1, 1]:
		var b := Button.new()
		b.text = "‹" if dir < 0 else "›"
		b.custom_minimum_size = Vector2(68, 68)
		b.add_theme_font_size_override("font_size", 40)
		b.pressed.connect(func():
			step.call(dir)
			value.text = get_text.call()
			Sfx.play("ui")
			changed.emit())
		box.add_child(b)
		if dir < 0:
			box.add_child(value)
	return box


func _separator() -> Control:
	var c := ColorRect.new()
	c.color = Color(1, 1, 1, 0.1)
	c.custom_minimum_size.y = 2
	return c


## A 0..1 slider over a GameState volume, applied at once and saved with a delay.
class VolumeSlider extends HSlider:
	var _var_name: String
	var _save_key: String
	## The slider moved and the save file does not have the value yet.
	var _dirty := false
	## Last time the value was written to the save file.
	var _saved_at := 0
	var _timer := Timer.new()

	func _init(var_name: String, save_key: String) -> void:
		_var_name = var_name
		_save_key = save_key
		max_value = 1.0
		step = 0.05
		value = GameState.get(var_name)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		custom_minimum_size.y = 56
		_timer.wait_time = 0.5
		_timer.one_shot = true
		_timer.timeout.connect(_save)
		add_child(_timer)
		# Apply at once, but write at most twice a second. The trailing timer keeps
		# the last step made by keyboard or gamepad, which emits no drag_ended signal.
		value_changed.connect(func(v: float):
			GameState.set(_var_name, v)
			GameState.apply_volume()
			_dirty = true
			if Time.get_ticks_msec() - _saved_at > 500:
				_timer.stop()
				_save()
			else:
				_timer.start())
		drag_ended.connect(func(_c: bool):
			_timer.stop()
			_save()
			Sfx.play("ui"))

	## The panel can be freed before the trailing timer fires.
	func _exit_tree() -> void:
		if _dirty:
			_save()

	func _save() -> void:
		_dirty = false
		_saved_at = Time.get_ticks_msec()
		Save.set_setting(_save_key, GameState.get(_var_name))
