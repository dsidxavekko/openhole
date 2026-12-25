class_name PerkPicker
extends VBoxContainer
## One row of perk toggles for the main menu, with a line saying what the chosen
## one does. The choice is remembered; "No perk" is the default.

signal changed

var _buttons := {}  # perk id -> Button
var _desc: Label
var _on := UiTheme.rounded(UiTheme.BUTTON, 18)
var _off := UiTheme.rounded(Color(0, 0, 0, 0.45), 18)


func _ready() -> void:
	add_theme_constant_override("separation", 4)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	for p: Dictionary in Perks.LIST:
		var b := Button.new()
		b.text = tr(p.name)
		b.custom_minimum_size.y = 64
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 24)
		b.pressed.connect(_pick.bind(p.id))
		row.add_child(b)
		_buttons[p.id] = b
	_desc = UiTheme.label("", 20, HORIZONTAL_ALIGNMENT_CENTER, 600)
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.modulate = Color(1, 1, 1, 0.75)
	add_child(_desc)
	_refresh()


func _pick(id: String) -> void:
	Sfx.play("ui")
	if id == GameState.perk:
		return
	GameState.set_option("perk", "perk", id)
	_refresh()
	changed.emit()


func _refresh() -> void:
	for id: String in _buttons:
		var box: StyleBox = _on if id == GameState.perk else _off
		UiTheme.style_button(_buttons[id], box)
	_desc.text = tr(Perks.get_perk(GameState.perk).desc)
