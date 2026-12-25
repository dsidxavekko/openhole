class_name PowerupField
extends RefCounted
## Bonuses lying in the city: spawning, pickup and respawn.

const POWERUP_COUNT := 6
const POWERUP_RESPAWN := 18.0
var powerups: Array[Powerup] = []
var _powerup_timers: Array[float] = []

var game: Game


func _init(match_game: Game) -> void:
	game = match_game


func spawn() -> void:
	var p := Powerup.new()
	p.kind = Powerup.random_kind(game.mode != GameState.Mode.SOLO, game.mode != GameState.Mode.BATTLE and not game.attract)
	game.world.add_child(p)
	if game.mode == GameState.Mode.BATTLE:
		# The zone gets tiny: spawn inside it, or nobody can ever reach it.
		var reach := minf(maxf(game.zone_radius - 10.0, 6.0), game.bound * 0.85)
		var a := randf() * TAU
		var v := Vector2(cos(a), sin(a)) * (randf() * reach)
		# Prefer a road line, so it is not buried inside a building.
		var snapped := Vector2(game._road_line(v.x), game._road_line(v.y))
		var point := snapped if snapped.length() < game.zone_radius - 6.0 else v
		p.position = Vector3(point.x, 1.6, point.y)
	else:
		var blocks := game._blocks()
		var road := -game.half_extent + CityGen.ROAD / 2.0 + randi_range(0, blocks) * CityGen.PITCH
		var along := randf_range(-game.bound, game.bound) * 0.9
		p.position = Vector3(along, 1.6, road) if randf() < 0.5 else Vector3(road, 1.6, along)
	if game.train != null:
		p.position.x = game.train.off_track(p.position.x)
	# Keep bonuses on dry land (Port).
	p.position.x = minf(p.position.x, game.port_edge - 2.0)
	powerups.append(p)


func step(delta: float) -> void:
	if game.mode == GameState.Mode.BATTLE:
		# The zone shrinks: a bonus left outside it can never be picked up, so
		# take it back and let it respawn inside.
		for i in range(powerups.size() - 1, -1, -1):
			var q := powerups[i]
			if Vector2(q.position.x, q.position.z).length() > game.zone_radius - 2.0:
				q.queue_free()
				powerups.remove_at(i)
				_powerup_timers.append(POWERUP_RESPAWN * 0.5)
	for i in range(_powerup_timers.size() - 1, -1, -1):
		_powerup_timers[i] -= delta
		if _powerup_timers[i] <= 0.0:
			_powerup_timers.remove_at(i)
			spawn()
	for i in range(powerups.size() - 1, -1, -1):
		var p := powerups[i]
		for h in game.holes:
			if not h.alive or h.is_shifted():
				continue
			# Time and Freeze are the player's: bots leave them lying there.
			if Powerup.is_instant(p.kind) and not game._me(h):
				continue
			if Vector2(h.position.x - p.position.x, h.position.z - p.position.z).length() < h.radius + 1.0:
				if Powerup.is_instant(p.kind):
					h.powerups_taken += 1
					_apply_instant(p.kind)
				else:
					h.give_effect(p.kind, Powerup.DURATIONS[p.kind])
				if game._me(h):
					game.hud.notice(tr("PU_TIME_GAIN") % int(Powerup.TIME_BONUS) if p.kind == Powerup.Kind.TIME \
						else tr(Powerup.NAMES[p.kind]) + "!", 1.5)
					GameState.vibrate(40)
					Sfx.play("powerup")
				p.queue_free()
				powerups.remove_at(i)
				_powerup_timers.append(DailyMods.powerup_respawn(POWERUP_RESPAWN, GameState.daily_mod()))
				break


## Time adds seconds to the clock; Freeze stops every bot for a moment.
func _apply_instant(kind: int) -> void:
	if kind == Powerup.Kind.TIME:
		game.time_left += Powerup.TIME_BONUS
		game._time_bonus += Powerup.TIME_BONUS
		return
	for o in game.holes:
		if o != game.player and o.alive and not game.player.is_ally(o) and o.controller is BotAI:
			(o.controller as BotAI).freeze(Powerup.FREEZE_SECONDS)
