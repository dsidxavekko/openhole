class_name TeamScore
extends HBoxContainer
## Both team totals under the match timer.

var _own: Label
var _rivals: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 8)
	_own = _side(TeamRules.OWN)
	var gap := Control.new()
	gap.custom_minimum_size.x = 14
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(gap)
	_rivals = _side(TeamRules.RIVALS)


func _side(team: int) -> Label:
	var mark := TeamMark.new(team)
	mark.custom_minimum_size = Vector2(30, 30)
	add_child(mark)
	var l := UiTheme.label("", 26, HORIZONTAL_ALIGNMENT_LEFT, 800)
	add_child(l)
	return l


func set_scores(own: int, rivals: int) -> void:
	_own.text = "%s %d" % [tr("TEAM_US"), own]
	_rivals.text = "%s %d" % [tr("TEAM_THEM"), rivals]
