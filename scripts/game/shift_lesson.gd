class_name ShiftLesson
extends RefCounted
## The Shift lesson of the first match.

const TUT_DELAY := 12.0
const TUT_SLOWMO := 0.35
const TUT_SLOWMO_TIME := 6.0
## First-match Shift lesson: 0 off, 1 waiting, 2 slow-mo waiting for the button, 3 diving, 4 done.
var stage := 0
var _time := 0.0
var target: Hole = null

var game: Game


func _init(match_game: Game) -> void:
	game = match_game


## First match only: after a while a hole bigger than the player appears close
## by and the game slows down until the player presses SHIFT, then asks them
## to dive into it.
func step(delta: float) -> void:
	_time += delta
	if stage == 1:
		if _time < TUT_DELAY or not game.player.alive or not game.player.shift_ready() \
				or Engine.time_scale != 1.0 or game.get_tree().paused:
			return
		target = _make_target()
		if target == null:
			end()
			return
		stage = 2
		game.hud.notice(tr("TUT_BIG"), 3.0)
		game.hud.show_shift_hint(tr("TUT_DIVE"))
		Engine.time_scale = TUT_SLOWMO
		# Real-time timer that stops with the pause menu: gives up if the player
		# ignores the button.
		game.get_tree().create_timer(TUT_SLOWMO_TIME, false, false, true).timeout.connect(func():
			if stage == 2:
				end())
	elif not is_instance_valid(target) or not target.alive or not game.player.alive \
			or (stage == 3 and not game.player.is_shifted()):
		end()


## Every way the lesson ends: gives back the clock and takes the hint down.
func end() -> void:
	if stage == 2:
		Engine.time_scale = 1.0
	stage = 4
	game.hud.hide_shift_hint()


## A bot made bigger than the player and parked a short way off, held still.
func _make_target() -> Hole:
	var best: Hole = null
	var best_d := INF
	for h in game.holes:
		if h != game.player and h.alive and not game.player.is_ally(h) and h.controller is BotAI:
			var d := h.position.distance_to(game.player.position)
			if d < best_d:
				best = h
				best_d = d
	if best == null:
		return null
	best.set_points(maxi(best.points, HoleRules.points_for_level(mini(game.player.level + 3, HoleRules.MAX_LEVEL))))
	best.snap_radius()
	var dir := Vector3(0, 0, -1)
	var p := game.clamp_to_play_area(game.player.position + dir * (best.radius + 9.0))
	if p.distance_to(game.player.position) < 6.0:
		p = game.clamp_to_play_area(game.player.position - dir * (best.radius + 9.0))
	best.position = p
	best.reset_physics_interpolation()
	(best.controller as BotAI).freeze(TUT_SLOWMO_TIME + HoleRules.SHIFT_COOLDOWN)
	return best
