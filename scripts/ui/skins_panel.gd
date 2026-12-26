class_name SkinsPanel
extends VBoxContainer
## Tabs of cosmetics: hole skins, trails and swallow effects. Tap an unlocked one
## to wear it; locked ones show their condition.

signal changed

enum Tab { SKINS, TRAILS, EFFECTS }

const TAB_KEYS := ["SKINS", "TAB_TRAILS", "TAB_EFFECTS"]
const CELL := 108
const GAP := 14
const COLUMNS := 5

## Tab shown when the panel opens.
var tab := Tab.SKINS
var _tabs: Array[Button] = []
var _built := -1

var _grid: GridContainer
var _name: Label
var _status: Label
var _shown := 0


func _ready() -> void:
	add_theme_constant_override("separation", 20)
	add_child(_make_tabs())
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", GAP)
	_grid.add_theme_constant_override("v_separation", GAP)
	# As tall as the skins on every tab, so switching does not resize the sheet.
	var rows := ceili(float(Skins.count()) / COLUMNS)
	_grid.custom_minimum_size = Vector2(COLUMNS * (CELL + GAP) - GAP, rows * (CELL + GAP) - GAP)
	_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(_grid)
	_name = UiTheme.label("", 38, HORIZONTAL_ALIGNMENT_CENTER, 800)
	add_child(_name)
	_status = UiTheme.label("", 28, HORIZONTAL_ALIGNMENT_CENTER)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	_shown = _worn()
	_build_grid()


func _make_tabs() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	for i in TAB_KEYS.size():
		var b := Button.new()
		b.text = tr(TAB_KEYS[i])
		b.custom_minimum_size.y = 84
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 32)
		b.pressed.connect(_show_tab.bind(i))
		row.add_child(b)
		_tabs.append(b)
	return row


func _show_tab(i: int) -> void:
	Sfx.play("ui")
	tab = i as Tab
	_shown = _worn()
	_build_grid()


func _list() -> Array:
	match tab:
		Tab.TRAILS:
			return Cosmetics.TRAILS
		Tab.EFFECTS:
			return Cosmetics.EFFECTS
	return Skins.LIST


func _worn() -> int:
	match tab:
		Tab.TRAILS:
			return GameState.trail
		Tab.EFFECTS:
			return GameState.swallow_fx
	return GameState.skin


func _unlocked(i: int) -> bool:
	return Skins.is_unlocked(i) if tab == Tab.SKINS else Cosmetics.is_unlocked(_list(), i)


func _build_grid() -> void:
	for i in _tabs.size():
		var fill := UiTheme.rounded(UiTheme.BUTTON if i == tab else Color(1, 1, 1, 0.08), 22)
		UiTheme.style_button(_tabs[i], fill)
	var count := _list().size()
	if _built != tab or _grid.get_child_count() != count:
		# Another tab (or a changed list): make the cells once.
		for c in _grid.get_children():
			_grid.remove_child(c)
			c.queue_free()
		for i in count:
			var b := Button.new()
			b.custom_minimum_size = Vector2(CELL, CELL)
			b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			var prev: Control
			if tab == Tab.SKINS:
				prev = SkinPreview.new()
				prev.skin = i
			else:
				prev = CosmeticPreview.new()
				prev.effect = tab == Tab.EFFECTS
				prev.index = i
			prev.set_anchors_preset(Control.PRESET_FULL_RECT)
			prev.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(prev)
			b.pressed.connect(_pick.bind(i))
			_grid.add_child(b)
		_built = tab
	# Picking only changes how the cells look, so restyle them in place:
	# new buttons added beside the queued-for-deletion old ones would leave 22
	# cells in a 5-column grid for a frame and make it jump.
	for i in count:
		var b := _grid.get_child(i) as Button
		var bg := UiTheme.rounded(Color(1, 1, 1, 0.16 if i == _shown else 0.06), 24)
		if i == _worn():
			bg.border_color = UiTheme.ACCENT
			bg.set_border_width_all(5)
		UiTheme.style_button(b, bg)
		b.get_child(0).set("locked", not _unlocked(i))
		(b.get_child(0) as Control).queue_redraw()
	_update_info()


func _pick(i: int) -> void:
	_shown = i
	if _unlocked(i):
		match tab:
			Tab.SKINS:
				GameState.set_option("skin", "skin", i)
			Tab.TRAILS:
				GameState.set_option("trail", "trail", i)
			Tab.EFFECTS:
				GameState.set_option("swallow_fx", "swallow_fx", i)
		Sfx.play("powerup", 1.4, -6.0)
		changed.emit()
	else:
		Sfx.play("ui", 0.7)
	_build_grid()


func _update_info() -> void:
	var entry: Dictionary = _list()[_shown]
	_name.text = tr(entry.name)
	var tint: Color = (entry.color as Color).lightened(0.2) if tab == Tab.SKINS else UiTheme.ACCENT
	_name.add_theme_color_override("font_color", tint)
	if not _unlocked(_shown):
		_status.text = Skins.need_text(_shown) if tab == Tab.SKINS \
			else Cosmetics.need_text(_list(), _shown, Cosmetics.current_stats())
		_status.modulate = Color(1, 1, 1, 0.7)
	else:
		# A space keeps the line's height, so the sheet does not jump.
		_status.text = tr("SELECTED") if _shown == _worn() else " "
		_status.modulate = Color.WHITE


## A hole seen from above with the skin's rim, roughly matching ground.gdshader.
class SkinPreview extends Control:
	var skin := 0
	var locked := false
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		var p: int = Skins.get_skin(skin).pattern
		if p != Skins.Pattern.SOLID and p != Skins.Pattern.DOTS:
			queue_redraw()

	func _draw() -> void:
		var sk := Skins.get_skin(skin)
		var c := size / 2.0
		var r := minf(size.x, size.y) * 0.36
		var col: Color = sk.color
		draw_circle(c, r + 2.0, Color(0, 0, 0, 0.35))
		var seg := 48
		for i in seg:
			var a0 := TAU * i / seg
			var a1 := TAU * (i + 1) / seg
			var am := (a0 + a1) / 2.0
			var k := col
			match sk.pattern:
				Skins.Pattern.STRIPES:
					var x := fposmod(am / TAU * 16.0 + _t * 0.25, 1.0)
					k = col.darkened(0.65) if x < 0.25 else col
				Skins.Pattern.DOTS:
					k = col.darkened(0.5) if i % 3 != 0 else col.lightened(0.35)
				Skins.Pattern.RAINBOW:
					k = Color.from_hsv(fposmod(am / TAU + _t * 0.15, 1.0), 0.85, 1.0)
				Skins.Pattern.PULSE:
					k = col.darkened(0.55).lerp(col.lightened(0.3), 0.5 + 0.5 * sin(_t * 5.0))
				Skins.Pattern.SHIMMER:
					k = col.lerp(Color.WHITE, smoothstep(0.8, 1.0, cos(am - _t * 2.5)) * 0.85)
			draw_arc(c, r, a0, a1 + 0.02, 3, k, r * 0.28, true)
		draw_circle(c, r * 0.86, Color(0.03, 0.02, 0.06))
		draw_circle(c, r * 0.55, Color(0, 0, 0))
		if sk.pattern == Skins.Pattern.TEETH:
			MawIcon.draw(self, c, r * 0.9, _t)
		if locked:
			draw_circle(c, r * 1.2, Color(0.05, 0.05, 0.12, 0.6))
			# Padlock.
			var w := r * 0.7
			draw_arc(c + Vector2(0, -r * 0.12), w * 0.36, PI, TAU, 16, Color.WHITE, 5.0, true)
			draw_rect(Rect2(c.x - w / 2.0, c.y - r * 0.1, w, w * 0.75), Color.WHITE)
