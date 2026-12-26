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
		b.get_child(0).set("shown", i == _shown)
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
	## Points of the rim, drawn as one line: an arc per colour step cost
	## thousands of draw calls for the whole grid and made phones lag.
	const RIM := 96
	## Living skins are drawn anew every this many frames, taking turns.
	const EVERY := 3

	var skin := 0
	var locked := false:
		set(value):
			locked = value
			if _lock:
				_lock.visible = value
	## The cell whose name is shown under the grid.
	var shown := false
	var _t := 0.0
	## Three layers, so that moving one does not draw the others again: the rim
	## (drawn once, then only turned or tinted), the living part, the padlock.
	var _rim := Node2D.new()
	var _face := Node2D.new()
	var _lock := Node2D.new()

	func _ready() -> void:
		_rim.draw.connect(_draw_rim)
		_face.draw.connect(_draw_face)
		_lock.draw.connect(_draw_lock)
		_lock.visible = locked
		for layer: Node2D in [_rim, _face, _lock]:
			add_child(layer)
		resized.connect(_place)
		_place()

	func _place() -> void:
		for layer: Node2D in [_rim, _face, _lock]:
			layer.position = size / 2.0
			layer.queue_redraw()

	func _radius() -> float:
		return minf(size.x, size.y) * 0.36

	func _process(delta: float) -> void:
		# A locked skin is a still picture until it is tapped.
		if locked and not shown:
			return
		_t += delta
		match Skins.get_skin(skin).pattern:
			Skins.Pattern.STRIPES:
				_rim.rotation = -_t * 0.25 / 16.0 * TAU
			Skins.Pattern.RAINBOW:
				_rim.rotation = -_t * 0.15 * TAU
			Skins.Pattern.SHIMMER:
				_rim.rotation = _t * 2.5
			Skins.Pattern.PULSE:
				var glow := 0.5 + 0.5 * sin(_t * 5.0)
				_rim.modulate = Color.WHITE.darkened(0.55 * (1.0 - glow))
			Skins.Pattern.TEETH, Skins.Pattern.EYE, Skins.Pattern.VORTEX, Skins.Pattern.KRAKEN:
				if (Engine.get_process_frames() + skin) % EVERY == 0:
					_face.queue_redraw()

	func _draw_rim() -> void:
		var sk := Skins.get_skin(skin)
		var col: Color = sk.color
		var r := _radius()
		_rim.draw_circle(Vector2.ZERO, r + 2.0, Color(0, 0, 0, 0.35))
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for i in RIM + 1:
			var a := TAU * i / RIM
			var k := fposmod(a / TAU + 0.001, 1.0)
			points.append(Vector2.from_angle(a) * r)
			match sk.pattern:
				Skins.Pattern.STRIPES:
					colors.append(col.darkened(0.65) if fposmod(k * 16.0, 1.0) < 0.25 else col)
				Skins.Pattern.DOTS:
					colors.append(col.darkened(0.5) if int(k * 48.0) % 3 != 0 else col.lightened(0.35))
				Skins.Pattern.RAINBOW:
					colors.append(Color.from_hsv(k, 0.85, 1.0))
				Skins.Pattern.SHIMMER:
					colors.append(col.lerp(Color.WHITE, smoothstep(0.8, 1.0, cos(a)) * 0.85))
				Skins.Pattern.PULSE:
					colors.append(col.lightened(0.3))
				_:
					colors.append(col)
		_rim.draw_polyline_colors(points, colors, r * 0.28, true)
		_rim.draw_circle(Vector2.ZERO, r * 0.86, Color(0.03, 0.02, 0.06))
		_rim.draw_circle(Vector2.ZERO, r * 0.55, Color(0, 0, 0))

	func _draw_face() -> void:
		SkinIcons.draw(_face, Skins.get_skin(skin).pattern, Vector2.ZERO, _radius() * 0.9, _t)

	func _draw_lock() -> void:
		var r := _radius()
		_lock.draw_circle(Vector2.ZERO, r * 1.2, Color(0.05, 0.05, 0.12, 0.6))
		var w := r * 0.7
		_lock.draw_arc(Vector2(0, -r * 0.12), w * 0.36, PI, TAU, 16, Color.WHITE, 5.0, true)
		_lock.draw_rect(Rect2(-w / 2.0, -r * 0.1, w, w * 0.75), Color.WHITE)
