class_name ChallengeGoal
extends RefCounted
## The goal of a friend's code during a match: HUD line, the notice when it is
## beaten and the verdict on the results screen. Idle outside a challenge.

var game: Game
var beaten := false


func _init(match_game: Game) -> void:
	game = match_game


func _score() -> int:
	return ShareCode.score_of(game.mode == GameState.Mode.SOLO, game._percent(), game.player.points)


func _text(score: int) -> String:
	return ShareCode.score_text(GameState.challenge.mode, score)


func step() -> void:
	if not GameState.challenge_active() or game.hud == null:
		return
	var goal: int = GameState.challenge.score
	if not beaten and game.running and ChallengeRules.outcome(_score(), goal) > 0:
		beaten = true
		game.hud.notice(tr("CHALLENGE_BEATEN"), 3.0)
		Sfx.play("level")
	game.hud.set_goal(tr("CHALLENGE_GOAL") % _text(goal), beaten)


## Puts the verdict in front of `lines` and returns the results title.
func finish(title: String, lines: Array) -> String:
	if not GameState.challenge_active():
		return title
	var goal: int = GameState.challenge.score
	var score := _score()
	var verdict := ChallengeRules.outcome(score, goal)
	lines.push_front(tr("CHALLENGE_COMPARE") % [_text(score), _text(goal)])
	# "Place 3" or "You win!" still matters in a match with rivals.
	if title != tr("TIME_UP"):
		lines.push_front(title)
	return tr("CHALLENGE_WON" if verdict > 0 else "CHALLENGE_TIED" if verdict == 0 else "CHALLENGE_LOST")

