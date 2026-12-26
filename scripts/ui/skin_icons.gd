class_name SkinIcons
extends RefCounted
## Flat, moving versions of the living skins for previews in the menu.


## Draws over a hole of radius `r` centred at `c`; `t` is the time in seconds.
## Other patterns draw nothing: their rim says it all.
static func draw(on: CanvasItem, pattern: int, c: Vector2, r: float, t: float) -> void:
	match pattern:
		Skins.Pattern.TEETH:
			MawIcon.draw(on, c, r, t)
		Skins.Pattern.EYE:
			_eye(on, c, r, t)
		Skins.Pattern.VORTEX:
			_vortex(on, c, r, t)
		Skins.Pattern.KRAKEN:
			_kraken(on, c, r, t)


## Every three points a triangle, all of them in one draw call.
static func triangles(on: CanvasItem, points: PackedVector2Array, color: Color) -> void:
	var index := PackedInt32Array(range(points.size()))
	RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), index, points, PackedColorArray([color]))


static func _eye(on: CanvasItem, c: Vector2, r: float, t: float) -> void:
	# A quick blink every few seconds.
	var shut := clampf(1.0 - absf(fmod(t, 3.2) - 0.15) / 0.15, 0.0, 1.0)
	var w := r * 0.92
	var h := r * 0.66 * (1.0 - shut) + 0.5
	var upper := PackedVector2Array()
	var lower := PackedVector2Array()
	for i in 13:
		var x := -1.0 + i / 6.0
		var y := (1.0 - x * x) * h
		upper.append(c + Vector2(x * w, -y))
		lower.append(c + Vector2(x * w, y))
	lower.reverse()
	var almond := upper + lower.slice(1, 12)
	on.draw_colored_polygon(almond, Color(0.93, 0.9, 0.84))
	var look := Vector2(sin(t * 1.3), sin(t * 2.1) * 0.4) * r * 0.2
	var iris := minf(r * 0.4, h * 0.95)
	on.draw_circle(c + look, iris, Color(0.34, 0.5, 0.08))
	on.draw_circle(c + look, iris * 0.78, Color(0.62, 0.84, 0.16))
	on.draw_set_transform(c + look, 0.0, Vector2(0.36 + 0.2 * maxf(sin(t * 0.9), 0.0), 1.0))
	on.draw_circle(Vector2.ZERO, iris * 0.72, Color.BLACK)
	on.draw_set_transform(Vector2.ZERO)
	on.draw_circle(c + look + Vector2(-iris, -iris) * 0.35, iris * 0.2, Color.WHITE)
	almond.append(almond[0])
	on.draw_polyline(almond, Color(0.25, 0.05, 0.08), r * 0.1, true)


static func _vortex(on: CanvasItem, c: Vector2, r: float, t: float) -> void:
	var colors := [Color(1.0, 0.62, 0.17), Color(0.62, 0.24, 1.0), Color(1.0, 0.85, 0.5)]
	for arm in 3:
		var points := PackedVector2Array()
		for i in 14:
			var k := i / 13.0
			var a := TAU * arm / 3.0 + k * 4.2 - t * 2.4
			points.append(c + Vector2.from_angle(a) * lerpf(r * 1.12, r * 0.3, k))
		on.draw_polyline(points, colors[arm], r * 0.17, true)
	on.draw_circle(c, r * 0.34, Color(1.0, 0.9, 0.65))
	on.draw_circle(c, r * 0.24, Color.BLACK)


static func _kraken(on: CanvasItem, c: Vector2, r: float, t: float) -> void:
	var flesh := Color(0.55, 0.26, 0.78)
	for arm in 5:
		var turn := 1.0 if arm % 2 == 0 else -1.0
		var a := TAU * arm / 5.0 + 0.3 + sin(t * 1.7 + arm * 2.0) * 0.18
		var p := c + Vector2.from_angle(a) * r * 0.45
		var heading := a
		var points := PackedVector2Array([p])
		for i in 12:
			heading += turn * (0.04 + 0.04 * i) * (1.0 + 0.15 * sin(t * 2.3 + arm))
			p += Vector2.from_angle(heading) * r * 0.13 * (1.0 - i / 20.0)
			points.append(p)
		# One tapering strip with a smooth outline.
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		for i in points.size():
			var along := points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
			var side := along.normalized().orthogonal() * r * lerpf(0.17, 0.04, i / 12.0)
			left.append(points[i] + side)
			right.append(points[i] - side)
		var strip := PackedVector2Array()
		for i in points.size() - 1:
			strip.append_array([left[i], right[i], left[i + 1], right[i], right[i + 1], left[i + 1]])
		triangles(on, strip, flesh)
		right.reverse()
		on.draw_polyline(left + right, flesh, 2.0, true)
		for i in [2, 4, 6, 8]:
			on.draw_circle(points[i], r * 0.065, Color(1.0, 0.75, 0.88))
	for side: float in [-1.0, 1.0]:
		var eye := c + Vector2(side * r * 0.17, 0.0)
		on.draw_circle(eye, r * 0.12, Color(1.0, 0.66, 0.08))
		on.draw_line(eye - Vector2(r * 0.08, 0), eye + Vector2(r * 0.08, 0), Color.BLACK, r * 0.05)
