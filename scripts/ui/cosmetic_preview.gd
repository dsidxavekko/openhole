class_name CosmeticPreview
extends Control
## Animated cell picture of a trail or a swallow effect for SkinsPanel.

var effect := false  # false: a trail
var index := 0
var locked := false
var _t := 0.0


func _process(delta: float) -> void:
	if locked or index == 0 and not effect:
		return
	_t += delta
	queue_redraw()


func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) * 0.36
	var rim: Color = Skins.get_skin(GameState.skin).color
	# A locked picture is a still frame.
	var t := 0.3 if locked else _t
	if effect:
		_draw_effect(c, r, rim, t)
	else:
		_draw_trail(c, r, rim, t)
	if locked:
		draw_circle(c, r * 1.2, Color(0.05, 0.05, 0.12, 0.6))
		var w := r * 0.7
		draw_arc(c + Vector2(0, -r * 0.12), w * 0.36, PI, TAU, 16, Color.WHITE, 5.0, true)
		draw_rect(Rect2(c.x - w / 2.0, c.y - r * 0.1, w, w * 0.75), Color.WHITE)


func _draw_hole(at: Vector2, radius: float, rim: Color) -> void:
	draw_circle(at, radius, rim)
	draw_circle(at, radius * 0.72, Color(0.02, 0.01, 0.05))


## A small hole in the upper right with the trail running down to the left.
func _draw_trail(c: Vector2, r: float, rim: Color, t: float) -> void:
	var head := c + Vector2(r, -r) * 0.45
	var tail := c + Vector2(-r, r) * 0.95
	var across := Vector2(1, 1).normalized()
	match index:
		Cosmetics.Trail.SPARKS, Cosmetics.Trail.BUBBLES:
			for i in 7:
				var k := fposmod(i / 7.0 + t * 0.6, 1.0)
				var at := head.lerp(tail, k) + across * sin(i * 2.4) * r * 0.4 * k
				var col := rim.lerp(Color("ffe566"), 0.45) if i % 3 != 0 else Color.WHITE
				col.a = 1.0 - k * 0.7
				if index == Cosmetics.Trail.BUBBLES:
					col = Color(rim.lightened(0.6), col.a)
					draw_arc(at, r * (0.1 + k * 0.16), 0, TAU, 16, col, 3.0, true)
				else:
					var s := r * 0.22 * (1.0 - k * 0.6)
					draw_colored_polygon(PackedVector2Array([at + Vector2(0, -s), at + Vector2(s * 0.4, 0),
						at + Vector2(0, s), at + Vector2(-s * 0.4, 0)]), col)
					draw_line(at + Vector2(-s, 0), at + Vector2(s, 0), col, 2.0, true)
		Cosmetics.Trail.RIBBON, Cosmetics.Trail.RAINBOW:
			var bands := 5 if index == Cosmetics.Trail.RAINBOW else 1
			for b in bands:
				var off := (b - (bands - 1) / 2.0) / bands
				var line := PackedVector2Array()
				for i in 12:
					var k := i / 11.0
					var wave := sin(k * 5.0 - t * 5.0) * r * 0.18 * k
					line.append(head.lerp(tail, k) + across * (wave + off * r * 0.75 * (1.0 - k * 0.7)))
				var col := Color.from_hsv(float(b) / bands, 0.8, 1.0) if bands > 1 else rim
				for i in 11:
					var k := i / 11.0
					draw_line(line[i], line[i + 1], Color(col, 1.0 - k * 0.75),
						r * (0.15 if bands > 1 else 0.55) * (1.0 - k * 0.7), true)
	if index == Cosmetics.Trail.NONE:
		_draw_hole(c, r * 0.6, rim)
	else:
		_draw_hole(head, r * 0.42, rim)


func _draw_effect(c: Vector2, r: float, rim: Color, t: float) -> void:
	var k := fposmod(t * 0.9, 1.0)
	_draw_hole(c, r * 0.35, rim)
	match index:
		Cosmetics.Swallow.BURST:
			for i in 9:
				var at := c + Vector2.from_angle(i * TAU / 9.0 + 0.3) * r * (0.35 + 0.7 * k)
				draw_rect(Rect2(at - Vector2.ONE * 4.0, Vector2.ONE * 8.0), Color(rim.lightened(0.3), 1.0 - k * k))
		Cosmetics.Swallow.CONFETTI:
			for i in 11:
				var at := c + Vector2.from_angle(i * TAU / 11.0) * r * (0.35 + 0.75 * k) + Vector2(0, r * 0.4 * k * k)
				var col := Color.from_hsv(fposmod(i * 0.23, 1.0), 0.75, 1.0, 1.0 - k * k)
				draw_set_transform(at, i * 1.7 + t * 4.0)
				draw_rect(Rect2(-6, -3, 12, 6), col)
			draw_set_transform(Vector2.ZERO)
		Cosmetics.Swallow.STARS:
			for i in 5:
				var at := c + Vector2.from_angle(i * TAU / 5.0 - 0.3) * r * (0.4 + 0.6 * k)
				var star := PackedVector2Array()
				for j in 10:
					star.append(at + Vector2.from_angle(j * TAU / 10.0 - PI / 2.0 + k)
						* r * (0.27 if j % 2 == 0 else 0.11) * (1.0 - k * 0.5))
				draw_colored_polygon(star, Color("ffe566"))
		Cosmetics.Swallow.RIPPLE:
			for i in 2:
				var q := fposmod(k + i * 0.3, 1.0)
				draw_arc(c, r * (0.4 + 0.7 * q), 0, TAU, 32, Color(rim.lightened(0.45), 1.0 - q), 4.0, true)
		Cosmetics.Swallow.VORTEX:
			for i in 12:
				var q := fposmod(k + (i % 2) * 0.12, 1.0)
				var at := c + Vector2.from_angle(i * TAU / 12.0 + q * q * 3.5) * r * (1.1 - 0.85 * q)
				draw_circle(at, 5.0 * (1.0 - q * 0.5), Color(rim.lightened(0.35), minf(q * 4.0, 1.0)))
