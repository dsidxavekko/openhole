class_name Hud
extends CanvasLayer
## In-game overlay: timer, level bar, power-ups, combo, leaderboard, notices,
## off-screen pointers, pause screen and results panel.

signal play_again
signal to_menu
signal resume
signal shift_pressed
signal pause_pressed

const BOARD_ROWS := 5

var joystick: FloatingJoystick
var _root: Control
var _timer_label: Label
var _level_label: Label
var _level_bar: ProgressBar
var _effects_label: Label
var _combo_label: Label
var _board_labels: Array[Label] = []
var _info_label: Label
var _ghost_label: Label
## Set before show_results to offer a rematch on the same map.
var on_same_map := Callable()
## Set before show_results when there is a best moment to replay.
var on_replay := Callable()
var replay_button: Button
var _notice: Label
var _results: PanelContainer
var _results_box: VBoxContainer
var _pause: Control
var _pause_box: VBoxContainer
var _pause_in_settings := false
var _pause_button: Button
var _pointers: PointerLayer
var _feed_box: VBoxContainer
var _notice_time := 0.0
var _fps: Label
var _last_combo := 0
var shift_button: Button
var _team_score: TeamScore
var _shift_fill: ShiftFill
var _shift_label: Label
var _shift_banner: Label
var _zone_label: Label
var _hint: ShiftHint
var _flash: ColorRect
var _fade: ColorRect
var _shift_was_ready := true
var _shift_styles := {}
var _goal_label: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiTheme.make()
	add_child(_root)
	UiTheme.apply_safe_area(_root)

	_pointers = PointerLayer.new()
	_root.add_child(_pointers)

	joystick = FloatingJoystick.new()
	_root.add_child(joystick)

	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.position = Vector2(-170, 20)
	top.custom_minimum_size = Vector2(340, 0)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 4)
	_root.add_child(top)
	_timer_label = UiTheme.label("", 58, HORIZONTAL_ALIGNMENT_CENTER, 800)
	top.add_child(_timer_label)
	_level_label = UiTheme.label("", 26, HORIZONTAL_ALIGNMENT_CENTER, 600)
	top.add_child(_level_label)
	_level_bar = ProgressBar.new()
	_level_bar.custom_minimum_size = Vector2(340, 18)
	_level_bar.show_percentage = false
	_level_bar.max_value = 1.0
	_level_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_level_bar)
	_effects_label = UiTheme.label("", 26, HORIZONTAL_ALIGNMENT_CENTER, 700)
	top.add_child(_effects_label)
	_combo_label = UiTheme.label("", 34, HORIZONTAL_ALIGNMENT_CENTER, 800)
	_combo_label.add_theme_color_override("font_color", Color("ffd60a"))
	top.add_child(_combo_label)

	var board := VBoxContainer.new()
	board.position = Vector2(16, 250)
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(board)
	for i in BOARD_ROWS:
		var l := UiTheme.label("", 26, HORIZONTAL_ALIGNMENT_LEFT, 600)
		board.add_child(l)
		_board_labels.append(l)
		var crown := CrownIcon.new()
		crown.name = "Crown"
		l.add_child(crown)

	_pause_button = Button.new()
	_pause_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_pause_button.position = Vector2(-100, 24)
	_pause_button.custom_minimum_size = Vector2(80, 80)
	_pause_button.size = Vector2(80, 80)
	UiTheme.style_button(_pause_button, UiTheme.round_button(Color(0, 0, 0, 0.35)),
		UiTheme.round_button(Color(0, 0, 0, 0.6)))
	var icon := PauseIcon.new()
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_button.add_child(icon)
	_pause_button.focus_mode = Control.FOCUS_NONE
	# One path for the button and the Esc/Start key (the pause screen covers the
	# button anyway, so it can never be a resume toggle).
	_pause_button.pressed.connect(func(): pause_pressed.emit())
	_root.add_child(_pause_button)
	joystick.blockers.append(_pause_button)

	_build_shift_button()
	_info_label = UiTheme.label("", 28, HORIZONTAL_ALIGNMENT_RIGHT, 600)
	_info_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_info_label.position = Vector2(-280, 120)
	_info_label.custom_minimum_size = Vector2(260, 0)
	_root.add_child(_info_label)

	# How far ahead of or behind the ghost, where Solo has no leaderboard.
	_ghost_label = UiTheme.label("", 24, HORIZONTAL_ALIGNMENT_LEFT, 700)
	_ghost_label.position = Vector2(16, 250)
	_root.add_child(_ghost_label)

	# Kill feed: the last hole-vs-hole events, right under the info label.
	_feed_box = VBoxContainer.new()
	_feed_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_feed_box.position = Vector2(-300, 168)
	_feed_box.custom_minimum_size = Vector2(284, 0)
	_feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed_box.add_theme_constant_override("separation", 2)
	_root.add_child(_feed_box)

	_notice = UiTheme.label("", 42, HORIZONTAL_ALIGNMENT_CENTER, 800)
	_notice.set_anchors_preset(Control.PRESET_CENTER)
	_notice.position = Vector2(-340, -220)
	_notice.custom_minimum_size = Vector2(680, 0)
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_root.add_child(_notice)
	# The pop-in must grow from the middle; size is only known after a layout.
	_notice.resized.connect(func(): _notice.pivot_offset = _notice.size / 2.0)

	_fps = UiTheme.label("", 20, HORIZONTAL_ALIGNMENT_LEFT)
	# Bottom-right: the SHIFT button takes the bottom-left corner.
	_fps.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_fps.position = Vector2(-110, -36)
	_fps.modulate = Color(1, 1, 1, 0.6)
	_root.add_child(_fps)
	_apply_handedness()

	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	_root.add_child(_flash)

	_pause = _overlay()
	_pause_box = _pause.get_meta("box")
	_root.add_child(_pause)

	_results = PanelContainer.new()
	# Zero offsets and growth both ways keep it centred at any height.
	_results.set_anchors_preset(Control.PRESET_CENTER)
	_results.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_results.grow_vertical = Control.GROW_DIRECTION_BOTH
	_results.custom_minimum_size = Vector2(580, 0)
	_results.visible = false
	_root.add_child(_results)
	_results_box = VBoxContainer.new()
	_results_box.add_theme_constant_override("separation", 16)
	_results.add_child(_results_box)
	_results.resized.connect(func(): _results.pivot_offset = _results.size / 2.0)

	# Fade in from black on top of everything at the start of the match.
	_fade = ColorRect.new()
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.color = Color(0, 0, 0, 1)
	_root.add_child(_fade)
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, 0.4)


## Big round SHIFT button in the bottom-left corner; the fill shows the cooldown.
func _build_shift_button() -> void:
	const SIZE := 150.0
	var c: Color = Powerup.COLORS[Powerup.Kind.SHIFT]
	shift_button = Button.new()
	shift_button.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	shift_button.position = Vector2(32, -SIZE - 48)
	shift_button.custom_minimum_size = Vector2(SIZE, SIZE)
	shift_button.size = Vector2(SIZE, SIZE)
	shift_button.focus_mode = Control.FOCUS_NONE
	_shift_styles = {"normal": UiTheme.round_button(Color(0, 0, 0, 0.4)),
		"pressed": UiTheme.round_button(Color(0, 0, 0, 0.6))}
	UiTheme.style_button(shift_button, _shift_styles.normal, _shift_styles.pressed)
	_shift_fill = ShiftFill.new()
	_shift_fill.color = c
	_shift_fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shift_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shift_button.add_child(_shift_fill)
	_shift_label = UiTheme.label(tr("PU_SHIFT").to_upper(), 34, HORIZONTAL_ALIGNMENT_CENTER, 800)
	_shift_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shift_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_shift_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shift_button.add_child(_shift_label)
	# React on touch down, not on release: it is an action button.
	shift_button.button_down.connect(func(): shift_pressed.emit())
	_root.add_child(shift_button)
	joystick.blockers.append(shift_button)

	_shift_banner = UiTheme.label("", 40, HORIZONTAL_ALIGNMENT_CENTER, 800)
	_shift_banner.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_shift_banner.position = Vector2(-200, -260)
	_shift_banner.custom_minimum_size = Vector2(400, 0)
	_shift_banner.add_theme_color_override("font_color", c.lightened(0.2))
	_shift_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_shift_banner)

	# Battle only: a live countdown once the player leaves the safe zone.
	_zone_label = UiTheme.label("", 32, HORIZONTAL_ALIGNMENT_CENTER, 800)
	_zone_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_zone_label.position = Vector2(-220, -318)
	_zone_label.custom_minimum_size = Vector2(440, 0)
	_zone_label.add_theme_color_override("font_color", Color("ff5a5f"))
	_zone_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_zone_label)

	# One-time hint above the button for the very first match.
	_hint = ShiftHint.new()
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_hint.position = Vector2(16, -316)
	_hint.size = Vector2(280, 110)
	_hint.visible = false
	var hl := UiTheme.label("", 24, HORIZONTAL_ALIGNMENT_CENTER, 700)
	hl.set_anchors_preset(Control.PRESET_TOP_WIDE)
	hl.custom_minimum_size.y = 76
	hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hl.add_theme_constant_override("outline_size", 6)
	hl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	hl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_child(hl)
	hl.resized.connect(_hint.queue_redraw)
	_root.add_child(_hint)


## Moves the SHIFT button and the FPS counter for left-handed players.
func _apply_handedness() -> void:
	var w := shift_button.custom_minimum_size.x
	var right := GameState.left_handed
	var ax := 1.0 if right else 0.0
	shift_button.anchor_left = ax
	shift_button.anchor_right = ax
	shift_button.anchor_top = 1.0
	shift_button.anchor_bottom = 1.0
	shift_button.offset_left = -w - 32 if right else 32
	shift_button.offset_right = -32 if right else 32 + w
	shift_button.offset_top = -w - 48
	shift_button.offset_bottom = -48

	_fps.anchor_left = 0.0 if right else 1.0
	_fps.anchor_right = 0.0 if right else 1.0
	_fps.anchor_top = 1.0
	_fps.anchor_bottom = 1.0
	_fps.offset_left = 16 if right else -110
	_fps.offset_right = 116 if right else -10
	_fps.offset_top = -36
	_fps.offset_bottom = -12

	_hint.anchor_left = ax
	_hint.anchor_right = ax
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_left = -296 if right else 16
	_hint.offset_right = -16 if right else 296
	_hint.offset_top = -316
	_hint.offset_bottom = -206
	_hint.mirrored = right


## Pulsing "press SHIFT" pointer for players who have never used the button.
func show_shift_hint(text := "") -> void:
	_hint.visible = true
	(_hint.get_child(0) as Label).text = text if text != "" else tr("SHIFT_HINT")


func hide_shift_hint() -> void:
	_hint.visible = false


## Seconds left before the zone eliminates the player; negative hides the line.
func set_zone(seconds: float) -> void:
	if seconds < 0.0:
		_zone_label.text = ""
		return
	_zone_label.text = tr("ZONE_LEAVING") % int(ceil(seconds))
	_zone_label.modulate.a = 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.012)


## ready: can press now; cooldown_left: seconds until ready; active: shifted, active_left: seconds left.
func set_shift(ready: bool, cooldown_left: float, active: bool, active_left: float, duration: float) -> void:
	# Never disabled: a disabled button drops the finger release, and the next tap
	# is lost. Game refuses the press; only the pressed look is removed here.
	if ready != _shift_was_ready:
		var pressed: StyleBox = _shift_styles["pressed" if ready else "normal"]
		shift_button.add_theme_stylebox_override("pressed", pressed)
		shift_button.add_theme_stylebox_override("hover_pressed", pressed)
	if active:
		_shift_fill.value = active_left / duration
		_shift_fill.active = true
		_shift_label.text = tr("PU_SHIFT").to_upper()
		_shift_banner.text = "%s  %.1f" % [tr("PU_SHIFT").to_upper(), active_left]
	else:
		_shift_fill.active = false
		_shift_fill.value = 1.0 if ready else 1.0 - clampf(cooldown_left / HoleRules.SHIFT_COOLDOWN, 0.0, 1.0)
		_shift_label.text = tr("PU_SHIFT").to_upper() if ready or cooldown_left <= 0.0 \
			else "%d" % int(ceil(cooldown_left))
		_shift_banner.text = ""
	_shift_label.modulate.a = 1.0 if ready or active else 0.7
	_shift_fill.queue_redraw()
	if ready and not _shift_was_ready:
		UiTheme.bounce(shift_button)
	_shift_was_ready = ready


## The goal of a friend's code, under the level bar; green once beaten.
func set_goal(text: String, beaten: bool) -> void:
	if _goal_label == null:
		_goal_label = UiTheme.label("", 28, HORIZONTAL_ALIGNMENT_CENTER, 800)
		var top := _level_bar.get_parent()
		top.add_child(_goal_label)
		top.move_child(_goal_label, _level_bar.get_index() + 1)
	_goal_label.text = text
	_goal_label.modulate = Color("80ed99") if beaten else Color.WHITE


## Short full-screen colour flash.
func flash(color: Color) -> void:
	if not GameState.flashes:
		return
	_flash.color = Color(color, 0.35)
	create_tween().tween_property(_flash, "color:a", 0.0, 0.35)


## Dimmed full-screen layer with a centred panel; the panel's VBox is in meta "box".
func _overlay() -> Control:
	var o := Control.new()
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(600, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	panel.add_child(box)
	o.set_meta("box", box)
	return o


func _process(delta: float) -> void:
	_fps.visible = GameState.show_fps and not _results.visible
	if _fps.visible:
		_fps.text = "%d FPS" % Engine.get_frames_per_second()
	if _notice_time > 0.0:
		_notice_time -= delta
		if _notice_time <= 0.0:
			_notice.text = ""


func set_time(seconds: float) -> void:
	var s := int(ceil(maxf(seconds, 0.0)))
	_timer_label.text = "%d:%02d" % [s / 60, s % 60]
	_timer_label.modulate = Color(1, 0.4, 0.4) if s <= 10 else Color.WHITE


func set_level(level: int, progress: float) -> void:
	_level_label.text = tr("LEVEL") % level
	_level_bar.value = progress


## effects: Powerup.Kind -> seconds left.
func set_effects(effects: Dictionary) -> void:
	var parts: PackedStringArray = []
	var strongest := -1
	var best_left := -1.0
	for k in effects:
		parts.append("%s %d" % [tr(Powerup.NAMES[k]), int(ceil(effects[k]))])
		# The line takes the colour of the effect that lasts longest, not of
		# whichever key the dictionary happens to iterate last.
		if float(effects[k]) > best_left:
			best_left = float(effects[k])
			strongest = k
	_effects_label.text = "  ·  ".join(parts)
	if strongest >= 0:
		_effects_label.add_theme_color_override("font_color", (Powerup.COLORS[strongest] as Color).lightened(0.3))
	else:
		_effects_label.remove_theme_color_override("font_color")


func set_combo(combo: int) -> void:
	if combo < 5:
		_combo_label.text = ""
		_last_combo = 0
		return
	_combo_label.text = tr("COMBO") % [combo, HoleRules.combo_multiplier(combo)]
	if combo / 5 != _last_combo / 5:
		UiTheme.bounce(_combo_label)
	_last_combo = combo


func set_info(text: String) -> void:
	_info_label.text = text


func set_ghost(text: String, ahead: bool) -> void:
	_ghost_label.text = text
	_ghost_label.modulate = Color("80ed99") if ahead else Color("ff9b9e")


## One short line in the kill feed (top-right), tinted with the killer's colour.
func feed(text: String, color: Color) -> void:
	var l := UiTheme.label(text, 20, HORIZONTAL_ALIGNMENT_LEFT, 600)
	l.modulate = Color(color.lightened(0.35), 1.0)
	_feed_box.add_child(l)
	UiTheme.trim_rows(_feed_box, 4)
	var tw := l.create_tween()
	tw.tween_interval(3.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)


func set_board(rows: Array) -> void:
	# rows: [{place, name, points, color, me}]
	for i in BOARD_ROWS:
		var l := _board_labels[i]
		l.visible = i < rows.size()
		if not l.visible:
			continue
		var r: Dictionary = rows[i]
		l.text = "%d. %s  %d" % [r.place, r.name, r.points]
		# self_modulate keeps the row colour off the crown icon.
		l.self_modulate = (r.color as Color).lightened(0.35)
		l.add_theme_font_size_override("font_size", 31 if r.me else 26)
		_set_team_mark(l, int(r.get("team", 0)))
		var crown := l.get_node("Crown") as CrownIcon
		crown.visible = r.get("crown", false)
		if crown.visible:
			var size := l.get_theme_font_size("font_size")
			var text_w := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			crown.position = Vector2(text_w + 24.0, l.get_minimum_size().y / 2.0)


## The team marker after a leaderboard row (Team mode never shows the crown).
func _set_team_mark(l: Label, team: int) -> void:
	var mark := l.get_node_or_null("Team") as TeamMark
	if team == TeamRules.NONE:
		return
	if mark == null:
		mark = TeamMark.new(team)
		mark.name = "Team"
		l.add_child(mark)
	mark.team = team
	var size := l.get_theme_font_size("font_size")
	var text_w := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	mark.position = Vector2(text_w + 22.0, l.get_minimum_size().y / 2.0)
	mark.queue_redraw()


func set_team_score(own: int, rivals: int) -> void:
	if _team_score == null:
		_team_score = TeamScore.new()
		var top := _timer_label.get_parent()
		# Long totals widen the column evenly, so it stays centred.
		var column := top as Control
		column.offset_left = -170.0
		column.offset_right = 170.0
		column.grow_horizontal = Control.GROW_DIRECTION_BOTH
		top.add_child(_team_score)
		top.move_child(_team_score, 1)
	_team_score.set_scores(own, rivals)


## pointers: [{p: Vector2 screen position, a: angle, c: Color}]
func set_pointers(pointers: Array) -> void:
	_pointers.pointers = pointers
	_pointers.queue_redraw()


func notice_busy() -> bool:
	return _notice_time > 0.0


func notice(text: String, seconds := 2.5) -> void:
	_notice.text = text
	_notice_time = seconds
	_notice.scale = Vector2(1.25, 1.25)
	create_tween().tween_property(_notice, "scale", Vector2.ONE, 0.25) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func is_paused() -> bool:
	return _pause.visible


func has_results() -> bool:
	return _results.visible


## Escape / Start: pause, resume, or leave the results screen.
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("pause_button"):
		return
	get_viewport().set_input_as_handled()
	if has_results():
		to_menu.emit()
	elif is_paused():
		# Esc/Start first leaves the settings page, then the pause.
		if not back():
			resume.emit()
	else:
		pause_pressed.emit()


## Puts keyboard/gamepad focus on the first button of a panel.
func _focus_first(box: Control) -> void:
	for c in box.get_children():
		if c is Button and not c.is_queued_for_deletion():
			(c as Button).grab_focus()
			return


func show_pause() -> void:
	joystick.release()
	joystick.enabled = false
	_fill_pause(false)
	_pause.visible = true


func hide_pause() -> void:
	_pause.visible = false
	joystick.enabled = true


## Leaves the settings page of the pause screen; false if it was not open.
func back() -> bool:
	if not _pause.visible or not _pause_in_settings:
		return false
	_fill_pause(false)
	return true


func _fill_pause(with_settings: bool) -> void:
	_pause_in_settings = with_settings
	for c in _pause_box.get_children():
		c.queue_free()
	if with_settings:
		var settings := SettingsPanel.new(false)
		settings.changed.connect(_apply_handedness)
		_pause_box.add_child(settings)
		_pause_box.add_child(_button(tr("BACK"), func(): _fill_pause(false)))
		_focus_first.call_deferred(_pause_box)
		return
	_pause_box.add_child(UiTheme.label(tr("PAUSE"), 56, HORIZONTAL_ALIGNMENT_CENTER, 800))
	_pause_box.add_child(_button(tr("CONTINUE"), func(): resume.emit()))
	_pause_box.add_child(_button(tr("SETTINGS"), func(): _fill_pause(true)))
	_pause_box.add_child(_button(tr("MENU"), func(): to_menu.emit()))
	_focus_first.call_deferred(_pause_box)


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 96
	b.pressed.connect(func():
		Sfx.play("ui")
		action.call())
	return b


func show_results(title: String, lines: Array, share_text := "") -> void:
	joystick.release()
	joystick.enabled = false
	_pause.visible = false
	_pause_button.visible = false
	shift_button.visible = false
	_shift_banner.text = ""
	_zone_label.text = ""
	_notice.text = ""
	_combo_label.text = ""
	_ghost_label.text = ""
	_hint.visible = false
	UiTheme.trim_rows(_feed_box, 0)
	_pointers.pointers = []
	_pointers.queue_redraw()
	UiTheme.trim_rows(_results_box, 0)
	var t := UiTheme.label(title, 56, HORIZONTAL_ALIGNMENT_CENTER, 800)
	t.add_theme_color_override("font_color", UiTheme.ACCENT)
	_results_box.add_child(t)
	# Only the text scrolls, so the title and buttons stay on screen.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UiTheme.make_key_scrollable(scroll)
	_results_box.add_child(scroll)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 16)
	scroll.add_child(text)
	for line in lines:
		var l := UiTheme.label(line, 30, HORIZONTAL_ALIGNMENT_CENTER)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 500
		text.add_child(l)
	if not share_text.is_empty():
		var share := _button(tr("SHARE_RESULT"), func(): pass)
		share.pressed.connect(func():
			DisplayServer.clipboard_set(share_text)
			share.text = tr("SHARE_COPIED"))
		_results_box.add_child(share)
	if on_same_map.is_valid():
		_results_box.add_child(_button(tr("SAME_MAP"), on_same_map))
	if on_replay.is_valid():
		replay_button = _button(tr("BEST_MOMENT"), on_replay)
		_results_box.add_child(replay_button)
	_results_box.add_child(_button(tr("PLAY_AGAIN"), func(): play_again.emit()))
	_results_box.add_child(_button(tr("MENU"), func(): to_menu.emit()))
	_results.visible = true
	UiTheme.fit_scroll(scroll, _results, func(): return _root.size.y - 32.0)
	_focus_first.call_deferred(_results_box)
	_results.scale = Vector2(0.8, 0.8)
	_results.modulate.a = 0.0
	var tw := create_tween().set_parallel()
	tw.tween_property(_results, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_results, "modulate:a", 1.0, 0.2)


## Cooldown/duration disc inside the SHIFT button.
class ShiftFill extends Control:
	var color := Color.WHITE
	var value := 1.0
	var active := false

	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0 - 8.0
		if active:
			draw_circle(c, r, Color(color, 0.85))
			draw_arc(c, r + 3.0, -PI / 2.0, -PI / 2.0 + TAU * value, 48, Color.WHITE, 6.0, true)
		elif value >= 1.0:
			draw_circle(c, r, Color(color, 0.55))
			draw_arc(c, r, 0.0, TAU, 48, color.lightened(0.4), 4.0, true)
		else:
			draw_arc(c, r - 4.0, -PI / 2.0, -PI / 2.0 + TAU * value, 48, Color(color, 0.8), 8.0, true)


## Two bars of a pause icon.
class PauseIcon extends Control:
	func _draw() -> void:
		var c := size / 2.0
		for dx in [-11.0, 11.0]:
			draw_rect(Rect2(c.x + dx - 5.0, c.y - 16.0, 10.0, 32.0), Color.WHITE)


## The leader's crown, `width` pixels wide, centred on `at`.
static func draw_crown(canvas: CanvasItem, at: Vector2, width: float) -> void:
	var points := PackedVector2Array()
	# Hole.CROWN_SHAPE is y-up, 96 wide and centred on (0, 79).
	for v in Hole.CROWN_SHAPE:
		points.append(at + Vector2(v.x, 79.0 - v.y) * width / 96.0)
	canvas.draw_colored_polygon(points, Hole.CROWN_COLOR)
	points.append(points[0])
	canvas.draw_polyline(points, Color(0, 0, 0, 0.75), 3.0, true)


class CrownIcon extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		Hud.draw_crown(self, Vector2.ZERO, 28.0)


## Triangles on the screen edge pointing at holes outside the view.
class PointerLayer extends Control:
	var pointers: Array = []

	func _ready() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for ptr in pointers:
			var p: Vector2 = ptr.p - global_position
			var a: float = ptr.a
			var c: Color = ptr.c
			# The match event: a diamond with an exclamation mark.
			if ptr.get("event", false):
				var d := PackedVector2Array([p + Vector2(0, -24), p + Vector2(22, 0), p + Vector2(0, 24),
					p + Vector2(-22, 0), p + Vector2(0, -24)])
				draw_colored_polygon(d.slice(0, 4), c)
				draw_polyline(d, Color(0, 0, 0, 0.6), 3.0, true)
				draw_line(p + Vector2(0, -11), p + Vector2(0, 4), Color(0.1, 0.1, 0.1), 5.0)
				draw_circle(p + Vector2(0, 11), 3.0, Color(0.1, 0.1, 0.1))
				draw_colored_polygon(PackedVector2Array([p + Vector2.from_angle(a) * 38.0,
					p + Vector2.from_angle(a + 0.4) * 27.0, p + Vector2.from_angle(a - 0.4) * 27.0]), c)
				continue
			# Danger and prey differ by shape too, not only by colour: a big solid
			# arrow with a white dot warns, a small hollow one marks prey.
			var threat: bool = ptr.get("t", false)
			var k := 1.25 if threat else 0.9
			var tip := p + Vector2.from_angle(a) * 22.0 * k
			var l := p + Vector2.from_angle(a + 2.4) * 18.0 * k
			var r := p + Vector2.from_angle(a - 2.4) * 18.0 * k
			draw_colored_polygon(PackedVector2Array([tip, l, r]), c)
			draw_polyline(PackedVector2Array([tip, l, r, tip]), Color(0, 0, 0, 0.6), 3.0, true)
			var mid := (tip + l + r) / 3.0
			if threat:
				draw_circle(mid, 4.0 * k, Color.WHITE)
			else:
				draw_circle(mid, 4.0, Color(0, 0, 0, 0.55))
			# The leader's arrow carries a crown on its inner side.
			if ptr.get("crown", false):
				Hud.draw_crown(self, p - Vector2.from_angle(a) * 30.0, 30.0)


## Label plus an arrow pointing down at the SHIFT button; gently pulses.
class ShiftHint extends Control:
	var mirrored := false
	var _backing := StyleBoxFlat.new()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_backing.bg_color = Color(0, 0, 0, 0.7)
		_backing.set_corner_radius_all(18)
		var tw := create_tween().set_loops()
		tw.tween_property(self, "modulate:a", 0.75, 0.55).set_trans(Tween.TRANS_SINE)
		tw.tween_property(self, "modulate:a", 1.0, 0.55).set_trans(Tween.TRANS_SINE)

	func _draw() -> void:
		# Dark backing: the text must read over white sidewalks and snow.
		draw_style_box(_backing, (get_child(0) as Control).get_rect().grow_individual(6, 4, 6, 4))
		# The tip sits over the centre of the shift button (button is 150 px
		# wide at x=32; the hint starts at x=16).
		var tip := Vector2(size.x - 91.0 if mirrored else 91.0, size.y - 2.0)
		var c := Powerup.COLORS[Powerup.Kind.SHIFT]
		draw_colored_polygon(PackedVector2Array([tip + Vector2(-15, -22), tip + Vector2(15, -22), tip]), c)
		draw_polyline(PackedVector2Array([tip + Vector2(-15, -22), tip, tip + Vector2(15, -22)]),
			Color(0, 0, 0, 0.5), 3.0, true)
