class_name MatchPerk
extends RefCounted
## The player's perk for this match (see Perks); bots never get one.

var game: Game
var id := Perks.NONE


func _init(match_game: Game) -> void:
	game = match_game


## Call once, after the holes are spawned.
func apply() -> void:
	id = GameState.active_perk()
	var p := game.player
	p.shift_bonus = Perks.shift_bonus(id)
	p.magnet_reach = Perks.magnet_reach(id)
	p.magnet_pull = Perks.magnet_pull(id)
	var level := Perks.start_level(id)
	if level > 1:
		p.set_points(HoleRules.points_for_level(level))
		p.snap_radius()


## Says which perk is on when the match starts.
func announce() -> void:
	if id != Perks.NONE:
		game.hud.notice(tr("PERK_ACTIVE") % tr(Perks.get_perk(id).name), 3.0)


## A longer Shift needs as much longer to re-shift and keep the swap chain.
func chain_window() -> float:
	return HoleRules.SHIFT_CHAIN_WINDOW + game.player.shift_bonus


func append_result(lines: Array) -> void:
	if id != Perks.NONE:
		lines.append(tr("PERK_RESULT") % tr(Perks.get_perk(id).name))
