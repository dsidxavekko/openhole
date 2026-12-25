class_name GhostReplay
extends RefCounted
## Solo and Daily: records this run and replays the best one on the same city
## beside it. The ghost is only drawn: no physics, no food, nothing sees it.

const PATH := "user://ghosts.bin"

var game: Game
var _run: GhostRun = null
var _best: GhostRun = null
var _marker: GhostMarker = null
var _elapsed := 0.0
var _placed := false
var _diff := INF


func _init(match_game: Game) -> void:
	game = match_game


func start() -> void:
	if game.mode != GameState.Mode.SOLO:
		return
	_run = GhostRun.new()
	_run.key = GhostRun.city_key(GameState.record_key(), GameState.map_seed, GameState.match_theme(),
		GameState.city_blocks(), GameState.match_time())
	# Hidden: still record, so the best run is there once it is switched on.
	if not GameState.ghost:
		return
	_best = GhostRun.find(PATH, _run.key)
	if _best != null:
		_marker = GhostMarker.new()
		game.add_child(_marker)
		_show()


func step(delta: float) -> void:
	if _run == null:
		return
	_elapsed += delta
	var p := game.player
	_run.record(_elapsed, p.position.x, p.position.z, p.radius, game._percent())
	if _best != null:
		_show()


func _show() -> void:
	# Its run is over: the disc goes, the comparison stays against the final score.
	var there := _elapsed <= _best.duration
	var state := _best.state_at(_elapsed)
	_marker.visible = there
	if there:
		var p := game.player
		var apart := Vector2(state.x - p.position.x, state.y - p.position.z).length()
		var reach := p.radius + state.z
		_marker.place(state.x, state.y, state.z, _elapsed,
			clampf(apart / reach, 0.2, 1.0), apart > reach * 0.6)
		if not _placed:
			_placed = true
			_marker.reset_physics_interpolation()
	# Tenths, as the HUD prints them, so the text is rebuilt only when it changes.
	var diff := snappedf(game._percent() - state.w, 0.1)
	if not is_equal_approx(diff, _diff):
		_diff = diff
		game.hud.set_ghost(tr("GHOST_BEHIND" if diff < -0.05 else "GHOST_AHEAD") % absf(diff), diff > -0.05)


## Adds the comparison to the results and stores the run when it is the best.
func finish(lines: Array, save: bool) -> void:
	if _run == null:
		return
	var p := game.player
	_run.finish(_elapsed, p.position.x, p.position.z, p.radius, game._percent())
	if _best != null:
		var mine := snappedf(_run.final_percent, 0.1)
		var theirs := snappedf(_best.final_percent, 0.1)
		if is_equal_approx(mine, theirs):
			lines.append(tr("GHOST_TIED") % theirs)
		else:
			lines.append(tr("GHOST_BEATEN" if mine > theirs else "GHOST_LOST") % [absf(mine - theirs), theirs])
	var saved := save and GhostRun.submit(PATH, _run)
	if GameState.autoplay:
		print("GHOST_END city=%s run=%.1f%% ghost=%s duration=%.1f samples=%d saved=%s" % [_run.key, _run.final_percent,
			"none" if _best == null else "%.1f%%" % _best.final_percent, _run.duration, _run.count(), saved])
