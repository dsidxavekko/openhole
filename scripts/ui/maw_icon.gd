class_name MawIcon
extends RefCounted
## Flat version of the Maw skin (teeth and a tongue) for previews in the menu.


## Draws over a hole of radius `r` centred at `c`; `t` is the time in seconds.
static func draw(on: CanvasItem, c: Vector2, r: float, t: float) -> void:
	_row(on, c, r * 0.86, r * 0.42, 9, -t * 1.2, Color(0.56, 0.54, 0.5))
	# The tongue swings out over the lower rim.
	var out := 0.55 + 0.45 * sin(t * 2.2)
	var dir := Vector2.from_angle(PI / 2.0 + 0.35 * sin(t * 3.1))
	var end := c + dir * r * (0.35 + 0.75 * out)
	var flesh := Color(0.93, 0.27, 0.38)
	_row(on, c, r, r * 0.62, 12, t * 0.9, Color(0.96, 0.94, 0.86))
	on.draw_line(c, end, flesh, r * 0.34, true)
	on.draw_circle(end, r * 0.19, flesh)
	on.draw_line(c, end, flesh.darkened(0.3), r * 0.06, true)


static func _row(on: CanvasItem, c: Vector2, root: float, point: float, count: int, turn: float, color: Color) -> void:
	var half := TAU / count * 0.45
	var points := PackedVector2Array()
	for i in count:
		var a := TAU * i / count + turn
		points.append_array([c + Vector2.from_angle(a - half) * root,
			c + Vector2.from_angle(a + half) * root, c + Vector2.from_angle(a) * point])
	SkinIcons.triangles(on, points, color)
