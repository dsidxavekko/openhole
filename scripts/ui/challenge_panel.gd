class_name ChallengePanel
extends VBoxContainer
## "Friend's code" sheet: type or paste a code (or the whole shared message),
## see what it holds and play it. The sheet is kept tall so the field stays
## above the phone keyboard.

signal play(data: Dictionary)

## Share of the screen height the sheet's content takes.
const HEIGHT := 0.66

var _edit: LineEdit
var _status: Label


func _ready() -> void:
	add_theme_constant_override("separation", 18)
	custom_minimum_size.y = get_viewport_rect().size.y * HEIGHT
	add_child(UiTheme.label(tr("CHALLENGE_TITLE"), 44, HORIZONTAL_ALIGNMENT_CENTER, 800))
	add_child(_wrapped(tr("CHALLENGE_HINT"), 26))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	_edit = LineEdit.new()
	_edit.placeholder_text = "OH2-…"
	_edit.max_length = ShareCode.MAX_TEXT
	_edit.add_theme_font_size_override("font_size", 28)
	_edit.custom_minimum_size.y = 90
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit.text_changed.connect(func(_t: String): _show(false))
	_edit.text_submitted.connect(func(_t: String): _submit())
	row.add_child(_edit)
	var paste := Button.new()
	paste.text = tr("CHALLENGE_PASTE")
	paste.custom_minimum_size = Vector2(180, 90)
	paste.pressed.connect(func():
		Sfx.play("ui")
		set_text(DisplayServer.clipboard_get()))
	row.add_child(paste)

	var go := Button.new()
	go.text = tr("CHALLENGE_PLAY")
	go.custom_minimum_size.y = 96
	go.pressed.connect(_submit)
	add_child(go)
	_status = _wrapped("", 28)
	add_child(_status)


## Fills the field from a pasted message, keeping only the code when there is one.
func set_text(text: String) -> void:
	var codes := ShareCode.find_codes(text)
	for code in codes:
		if not ShareCode.decode(code).is_empty():
			text = code
			break
	_edit.text = text.strip_edges()
	_edit.caret_column = 0
	_show(true)


func _submit() -> void:
	var data := _show(true)
	if not data.is_empty():
		Sfx.play("ui")
		play.emit(data)


## Describes the code in the field and returns it when it can be played.
## Errors only appear once the player is done typing (`complain`).
func _show(complain: bool) -> Dictionary:
	var data := ShareCode.parse(_edit.text)
	var error: String = data.get("error", "")
	if error == "" and not GameState.challenge_supported(data):
		error = ShareCode.ERR_NEWER
	if error != "":
		_status.text = tr(error) if complain else ""
		_status.modulate = Color("ff8a8e")
		return {}
	_status.text = _describe(data)
	_status.modulate = Color.WHITE
	return data


func _describe(data: Dictionary) -> String:
	var mode_key: String = ShareCode.MODE_KEY_OF[data.mode]
	var parts := PackedStringArray()
	var daily := ChallengeRules.is_daily(data)
	if daily:
		var day: int = data.seed
		parts.append("%s %02d.%02d.%d" % [tr("DAILY"), day % 100, day / 100 % 100, day / 10000])
	else:
		parts.append(tr("MODE_" + mode_key.to_upper()))
	parts.append(tr(GameState.THEME_KEYS[data.theme]))
	if daily:
		parts.append(tr(DailyMods.NAMES[DailyMods.for_seed(data.seed)]))
	elif mode_key != "solo":
		parts.append(tr(GameState.DIFFICULTY_KEYS[data.difficulty]))
		if mode_key == "team":
			var size := TeamRules.clamp_size((data.bots + 1) / 2)
			parts.append("%d×%d" % [size, size])
		else:
			parts.append("%s: %d" % [tr("BOTS"), data.bots])
	var text := " · ".join(parts) + "\n" + tr("CHALLENGE_GOAL") % ShareCode.score_text(data.mode, data.score)
	if daily:
		text += "\n\n" + tr("CHALLENGE_DAILY_NOTE")
	return text


func _wrapped(text: String, font_size: int) -> Label:
	var l := UiTheme.label(text, font_size, HORIZONTAL_ALIGNMENT_CENTER, 600)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 600
	return l
