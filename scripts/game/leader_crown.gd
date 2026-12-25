class_name LeaderCrown
extends RefCounted
## The leader crown of Classic and Battle.

## Leader crown: on in Classic and Battle only, never Solo, Daily or attract.
var enabled := false
var leader: Hole = null
## Notices waiting for a quiet moment.
var hint := false
var _taken := false

var game: Game


func _init(match_game: Game) -> void:
	game = match_game


func step() -> void:
	if leader != null and not leader.alive:
		set_leader(null)
	if GameState.match_time() + game._time_bonus - game.time_left < HoleRules.CROWN_MIN_TIME:
		return
	var top: Hole = null
	for h in game.holes:
		if h.alive and (top == null or h.points > top.points):
			top = h
	if top != null and top != leader \
			and HoleRules.takes_crown(top.points, leader.points if leader else 0):
		set_leader(top)
	_notices()


func set_leader(h: Hole) -> void:
	if leader:
		leader.set_crown(false)
	leader = h
	_taken = h == game.player
	if h:
		h.set_crown(true)


## Never over another notice or the Shift lesson.
func _notices() -> void:
	if leader == null or not game.player.alive or game.lesson.stage == 2 or game.lesson.stage == 3 or game.hud.notice_busy():
		return
	if _taken:
		_taken = false
		game.hud.notice(tr("CROWN_YOURS"), 2.0)
	elif hint and leader != game.player:
		hint = false
		game.hud.notice(tr("CROWN_HINT"), 3.0)
		if not GameState.autoplay:
			Save.set_setting("crown_hint_seen", true)
