class_name TeamPlay
extends RefCounted
## The Team mode inside a match: sides, team totals, bot cooperation and the
## team part of the results.

var game: Game
## Reused by claims_for.
var _claims := PackedVector2Array()


func _init(match_game: Game) -> void:
	game = match_game


func hole_count() -> int:
	return TeamRules.hole_count(GameState.team_size)


## Puts a new hole on its side; call before it enters the tree.
func assign(h: Hole, i: int, player_color: Color) -> void:
	h.team = TeamRules.team_of(i, GameState.team_size)
	if i > 0:
		h.color = TeamRules.color_of(i, GameState.team_size, player_color)


## Total points as [own, rivals].
func totals() -> Array[int]:
	var teams := []
	var points := []
	for h in game.holes:
		teams.append(h.team)
		points.append(h.points)
	return TeamRules.totals(teams, points)


## Where the nearby teammates of `me` are heading: their food, or the player.
func claims_for(me: Hole) -> PackedVector2Array:
	_claims.clear()
	for o in game.holes:
		if o == me or not o.alive or not me.is_ally(o) \
				or o.position.distance_to(me.position) > TeamRules.CLAIM_RANGE:
			continue
		var at := o.position
		var bot := o.controller as BotAI
		if bot != null and bot.state == BotAI.State.FOOD:
			at = bot.target
		_claims.append(Vector2(at.x, at.z))
	return _claims


## Appends the team lines, saves the win and returns the results title.
func finish(lines: Array, save: bool) -> String:
	var sum := totals()
	var outcome := TeamRules.outcome(sum[0], sum[1])
	lines.append(tr("TEAM_SCORE") % [sum[0], sum[1]])
	lines.append(tr("TEAM_PART") % [game.player.points, TeamRules.share(game.player.points, sum[0])])
	if save and outcome > 0:
		Save.add_counter("team_wins")
	print("TEAM_END size=%d own=%d rivals=%d outcome=%d" % [GameState.team_size, sum[0], sum[1], outcome])
	return tr(["TEAM_LOSS", "TEAM_DRAW", "TEAM_WIN"][outcome + 1])
