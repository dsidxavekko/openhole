class_name TeamMark
extends Control
## A small flat copy of the marker under a hole: a smooth ring for the player's
## team, a spiked one for the rivals.

var team := TeamRules.OWN


func _init(p_team := TeamRules.OWN) -> void:
	team = p_team
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	draw_mark(self, size / 2.0, team)


static func draw_mark(canvas: CanvasItem, at: Vector2, p_team: int, r := 11.0) -> void:
	var color: Color = TeamRules.MARK_COLORS[p_team]
	if p_team == TeamRules.RIVALS:
		var star := PackedVector2Array()
		for i in 14:
			var a := TAU * i / 14.0 - PI / 2.0
			star.append(at + Vector2.from_angle(a) * (r * 1.35 if i % 2 == 0 else r * 0.75))
		canvas.draw_colored_polygon(star, color)
		star.append(star[0])
		canvas.draw_polyline(star, Color(0, 0, 0, 0.75), 2.0, true)
	else:
		canvas.draw_arc(at, r, 0.0, TAU, 32, Color(0, 0, 0, 0.75), 8.0, true)
		canvas.draw_arc(at, r, 0.0, TAU, 32, color, 5.0, true)
