class_name MatchEvents
extends RefCounted
## One surprise in the middle of a match with rivals: a golden truck, a
## meteor or a fallen giant robot. All of it is extra food: it never counts
## towards the city. Rules are in EventRules, bodies in EventProps.

const COLORS := [Color("ffd60a"), Color("ff8a2a"), Color("9fd8ff")]

var game: Game
## Seed of the event's own rng (derived from the map seed, never the city's rng).
var seed_value := 0
## Frozen things on a road that cars stop before.
var blockers: Array[Edible] = []

var _rng := RandomNumberGenerator.new()
var _props: EventProps
var _enabled := false
## Dev flag `--event-near`: bring the player to it and leave it standing there,
## for screenshots.
var _near := false
var _kind := 0
var _start := 0.0
var _elapsed := 0.0
var _started := false
var _retry := 0.0
var _truck: Edible = null
var _truck_node := Vector2i.ZERO
var _truck_dir := Vector2i(1, 0)
var _truck_left := 0.0
var _truck_time := 0.0
var _impact := Vector3.ZERO
var _warning := 0.0
var _ring: MeshInstance3D = null
var _meteor: MeshInstance3D = null
var _rock: Edible = null
var _parts: Array[Edible] = []
var _parts_left := 0
## Holes being shoved by the impact: [hole, velocity, seconds left].
var _shoves: Array = []


func _init(match_game: Game) -> void:
	game = match_game


## Called once the match is set up.
func setup() -> void:
	_enabled = EventRules.allowed(game.mode != GameState.Mode.SOLO,
		GameState.daily, game.attract)
	if not _enabled:
		return
	_props = EventProps.new()
	_rng.seed = hash("events:%d" % seed_value)
	_start = EventRules.start_time(GameState.match_time(), _rng.randf())
	_kind = EventRules.kind_for(_rng.randf())
	_near = "--event-near" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--event="):
			var forced := EventRules.kind_from_flag(arg.trim_prefix("--event="))
			if forced >= 0:
				_kind = forced
				_start = EventRules.FORCED_TIME


## One body of every kind, for WarmUp; none in modes without events.
func samples() -> Array[Edible]:
	var out: Array[Edible] = []
	if _enabled:
		out = [_props.truck(), _props.meteorite(), _props.robot_part(0)]
	return out


func step(delta: float) -> void:
	if not _enabled:
		return
	_elapsed += delta
	if not _started:
		_retry -= delta
		var in_lesson := game.lesson.stage > 0 and game.lesson.stage < 4
		if _retry <= 0.0 and EventRules.can_start(_elapsed, _start, game.time_left, in_lesson):
			_retry = 0.5
			_started = _begin()
		return
	if _truck != null:
		_drive(delta)
	if _warning > 0.0:
		_warn(delta)
	for i in range(_shoves.size() - 1, -1, -1):
		var s: Array = _shoves[i]
		var h: Hole = s[0]
		h.position.x = clampf(h.position.x + s[1].x * delta, -game.bound, game.bound)
		h.position.z = clampf(h.position.z + s[1].z * delta, -game.bound, game.bound)
		s[2] -= delta
		if s[2] <= 0.0:
			_shoves.remove_at(i)


## False when there is no free spot right now: it is tried again shortly.
func _begin() -> bool:
	match _kind:
		EventRules.Kind.TRUCK:
			_spawn_truck()
		EventRules.Kind.METEOR:
			_start_meteor()
		EventRules.Kind.BOSS:
			if not _spawn_boss():
				return false
	if _near:
		game.player.position = (_focus() as Vector3) + Vector3(-5.0, 0, 8.0)
		game.player.reset_physics_interpolation()
		game._player_bot = null
	_announce(["EVENT_TRUCK", "EVENT_METEOR", "EVENT_BOSS"][_kind])
	print("EVENT %s at %.1f s" % [EventRules.FLAGS[_kind], _elapsed])
	return true


func _announce(key: String) -> void:
	var text := tr(key)
	game.hud.notice(text, 3.0)
	Sfx.play("event")


# --- Places ------------------------------------------------------------------

func _lines() -> int:
	return game._blocks() + 1


func _line(i: int) -> float:
	return -game.half_extent + CityGen.ROAD / 2.0 + i * CityGen.PITCH


## The north-south road that became the railway, or -1.
func _rail_line() -> int:
	return TrainRules.line_index(game._blocks()) if game.train != null else -1


func _has_water() -> bool:
	return game.port_edge < INF


## North-south roads at the east end that are not streets (the Airport).
func _closed_east() -> int:
	return AirportRules.columns(game._blocks()) if game._theme() == GameState.MapTheme.AIRPORT else 0


## In Battle only places inside the zone, with room to spare.
func _in_play(p: Vector3, margin: float) -> bool:
	if game.mode != GameState.Mode.BATTLE:
		return true
	return Vector2(p.x, p.z).length() <= maxf(HoleRules.zone_limit(game.zone_radius) - margin, 24.0)


## A random point in the middle of a road segment, `near`..`far` from the player.
## In Battle, or when nothing fits, the closest candidate inside the zone wins.
func _road_spot(near: float, far: float, margin: float) -> Vector3:
	var columns := EventRules.road_columns(_lines(), _rail_line(), _has_water(), _closed_east())
	var best := Vector3(_line(columns[columns.size() / 2]), 0, _line(_lines() / 2) - CityGen.PITCH / 2.0)
	var best_off := INF
	for i in 40:
		var x := columns[_rng.randi() % columns.size()]
		var z := _rng.randi() % (_lines() - 1)
		var p := Vector3(_line(x), 0, _line(z) + CityGen.PITCH / 2.0)
		if not _in_play(p, margin):
			continue
		var d := Vector2(p.x - game.player.position.x, p.z - game.player.position.z).length()
		var off := maxf(near - d, 0.0) + maxf(d - far, 0.0)
		if off < best_off:
			best_off = off
			best = p
		if off == 0.0:
			break
	return best


## True when something that stays put is where `e` would go. Cars drive on.
func _blocked(e: Edible) -> bool:
	var r := game._footprint(e).grow(-0.05)
	for bucket in game._cells_around(e.position, e.extent * 0.5 + 10.0):
		for o: Edible in bucket:
			if not o.moving and r.intersects(game._footprint(o)):
				return true
	return false


# --- Gold truck --------------------------------------------------------------

func _spawn_truck() -> void:
	var spot := _road_spot(18.0, 40.0, 8.0)
	_truck_node = Vector2i(roundi((spot.x - _line(0)) / CityGen.PITCH), floori((spot.z - _line(0)) / CityGen.PITCH))
	_truck_dir = Vector2i(0, 1)
	var e := _props.truck()
	e.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	e.moving = true
	e.move_speed = EventRules.TRUCK_SPEED
	e.position = spot + Vector3(0, e.height / 2.0, 0)
	game.world.add_child(e)
	game._grid_add(e)
	_truck = e
	_truck_left = CityGen.PITCH - (spot.z - _line(_truck_node.y))
	_truck_time = EventRules.TRUCK_TIME


func _drive(delta: float) -> void:
	# A hole took it (or it is gone): from now on it is ordinary food.
	if not is_instance_valid(_truck) or _truck.is_queued_for_deletion():
		_truck = null
		return
	if _truck.falling_into != null or not _truck.freeze:
		_truck.linear_velocity *= Vector3(0.25, 1.0, 0.25)
		_truck = null
		return
	_truck_time -= delta
	if _truck_time <= 0.0:
		_leave()
		return
	var step := EventRules.TRUCK_SPEED * delta
	if game.train != null and _truck_dir.x != 0:
		# Waits for the train like any car.
		var s := _truck.position.x * _truck_dir.x
		step = game.train.limit(_truck.position.z, _truck_dir.x, s, _truck.extent * 0.5, s + step, 0.0) - s
	_truck_left -= step
	if _truck_left <= 0.0:
		_truck_node += _truck_dir
		_truck_left += CityGen.PITCH
		_truck_dir = _next_turn()
	var from := Vector3(_line(_truck_node.x), _truck.height / 2.0, _line(_truck_node.y))
	var done := CityGen.PITCH - _truck_left
	_truck.position = from + Vector3(_truck_dir.x, 0, _truck_dir.y) * done
	_truck.rotation.y = atan2(_truck_dir.x, _truck_dir.y)
	if game._cell_of(_truck.position) != _truck.cell:
		game._grid_remove(_truck)
		game._grid_add(_truck)


## A random turn, preferring those that keep it inside the Battle zone.
func _next_turn() -> Vector2i:
	var turns := EventRules.truck_turns(_truck_node, _truck_dir, _lines(), _rail_line(), _has_water(),
		_closed_east())
	var inside := turns.filter(func(d: Vector2i) -> bool:
		var n := _truck_node + d
		return _in_play(Vector3(_line(n.x), 0, _line(n.y)), 4.0))
	if not inside.is_empty():
		return inside[_rng.randi() % inside.size()]
	# Outside the zone: head back towards the middle.
	var best: Vector2i = turns[0]
	for d in turns:
		if Vector2(_line(_truck_node.x + d.x), _line(_truck_node.y + d.y)).length() \
				< Vector2(_line(_truck_node.x + best.x), _line(_truck_node.y + best.y)).length():
			best = d
	return best


## Time is up: the truck shrinks away, out of everyone's reach at once.
func _leave() -> void:
	var e := _truck
	_truck = null
	game._grid_remove(e)
	var tw := e.create_tween()
	tw.tween_property(e.get_child(e.get_child_count() - 1), "scale", Vector3.ONE * 0.01, 0.6)
	tw.tween_callback(e.queue_free)
	game.hud.feed(tr("EVENT_TRUCK_GONE"), COLORS[EventRules.Kind.TRUCK])


# --- Meteor ------------------------------------------------------------------

func _start_meteor() -> void:
	_impact = _road_spot(14.0, 30.0, 12.0)
	_impact.z += _rng.randf_range(-9.0, 9.0)
	_warning = EventRules.METEOR_WARNING
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.albedo_color = Color(1.0, 0.3, 0.15, 0.85)
	torus.material = mat
	_ring = _effect(torus, _impact + Vector3(0, 0.2, 0))
	var ball := SphereMesh.new()
	ball.radius = 1.8
	ball.height = 3.6
	ball.radial_segments = 8
	ball.rings = 4
	ball.material = _props.material(Color("ff8a2a"), 2.0)
	_meteor = _effect(ball, _impact + Vector3(0, 200, 0))
	_meteor.visible = false


func _effect(mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.position = at
	game.add_child(mi)
	return mi


func _warn(delta: float) -> void:
	_warning -= delta
	var pulse := 0.82 + 0.18 * absf(sin(_warning * 6.0))
	var r := EventRules.METEOR_REACH * 0.55 * pulse
	_ring.scale = Vector3(r, 0.3, r)
	# The rock itself shows up for the last second and a bit.
	if _warning < 1.2:
		var k := maxf(_warning, 0.0) / 1.2
		_meteor.visible = true
		_meteor.position = _impact + Vector3(18.0, 45.0, -10.0) * k
	if _warning <= 0.0:
		_hit()


func _hit() -> void:
	_ring.queue_free()
	_meteor.queue_free()
	game.demolition.blast(_impact, EventRules.METEOR_REACH)
	game.fx.ring(_impact, 2.0, EventRules.METEOR_REACH, COLORS[EventRules.Kind.METEOR])
	Sfx.play("boom", 0.75)
	if _impact.distance_to(game.player.position) < 45.0 + game.player.radius * 4.0:
		game.fx.add_shake(0.8)
		GameState.vibrate(80)
	for h in game.holes:
		_shove(h)
	_rock = _props.meteorite()
	_rock.position = _impact + Vector3(0, _rock.height / 2.0, 0)
	# Not on top of a car or a chunk: slide along the road until there is room.
	for offset: float in [0.0, 4.0, -4.0, 8.0, -8.0]:
		_rock.position.z = _impact.z + offset
		if not _blocked(_rock):
			break
	game.world.add_child(_rock)
	game._grid_add(_rock)
	blockers.append(_rock)


## The impact never kills: a slow-down and a short push outwards, but not into
## a hole that would swallow the pushed one.
func _shove(h: Hole) -> void:
	if not h.alive or h.is_shifted():
		return
	var out := Vector3(h.position.x - _impact.x, 0, h.position.z - _impact.z)
	var dist := out.length()
	if dist >= EventRules.METEOR_REACH:
		return
	h.slow_timer = EventRules.METEOR_SLOW_TIME
	var push := (out / dist if dist > 0.1 else Vector3.RIGHT) * EventRules.push_distance(dist)
	# Only the map edge stops it: the zone limit would pull in a hole outside it.
	var to := h.position + push
	to.x = clampf(to.x, -game.bound, game.bound)
	to.z = clampf(to.z, -game.bound, game.bound)
	for o in game.holes:
		if o != h and o.alive and not h.is_ally(o) \
				and (o.is_shifted() or o.radius > h.radius * HoleRules.EAT_HOLE_RATIO) \
				and Vector2(o.position.x - to.x, o.position.z - to.z).length() < o.radius + 1.0:
			return
	_shoves.append([h, (to - h.position) / 0.3, 0.3])


# --- Giant robot -------------------------------------------------------------

## The robot lies along a road: of a few free places the one with the fewest cars
## under it.
func _spawn_boss() -> bool:
	var parts: Array[Edible] = []
	for i in EventProps.ROBOT.size():
		parts.append(_props.robot_part(i))
	var spot := Vector3.ZERO
	var best_cars := 999
	for attempt in 12:
		var p := _road_spot(16.0, 40.0, 16.0)
		var cars := 0
		for i in parts.size():
			var e := parts[i]
			e.position = p + (EventProps.ROBOT[i][2] as Vector3) + Vector3(0, e.height / 2.0, 0)
			if _blocked(e):
				cars = 999
				break
			if game._overlaps_existing(e):
				cars += 1
		if cars < best_cars:
			best_cars = cars
			spot = p
	if best_cars == 999:
		for e in parts:
			e.free()
		return false
	for i in parts.size():
		var e := parts[i]
		e.position = spot + (EventProps.ROBOT[i][2] as Vector3) + Vector3(0, e.height / 2.0, 0)
		game.world.add_child(e)
		game._grid_add(e)
		e.reset_physics_interpolation()
	_parts = parts
	_parts_left = parts.size()
	blockers = parts.duplicate()
	game.fx.ring(spot, 2.0, 14.0, COLORS[EventRules.Kind.BOSS])
	return true


# --- Eating, traffic, pointer ------------------------------------------------

## Any event object swallowed by `h` (which may be null or dead).
func on_eaten(e: Edible, h: Hole) -> void:
	blockers.erase(e)
	_parts.erase(e)
	if e.kind == "robot":
		_parts_left -= 1
	if h == null or not h.alive or h.is_shifted():
		return
	match e.kind:
		"goldtruck":
			game.hud.feed(tr("EVENT_TRUCK_EATEN") % h.hole_name, h.color)
		"meteorite":
			game.hud.feed(tr("EVENT_ROCK_EATEN") % h.hole_name, h.color)
		"robot":
			if _parts_left > 0:
				return
			var bonus := EventRules.BOSS_BONUS
			if h.controller is BotAI:
				bonus = (h.controller as BotAI).scale_gain(bonus)
			h.add_points(bonus)
			game.hud.feed(tr("EVENT_BOSS_DONE") % h.hole_name, h.color)
			if h == game.player:
				game.hud.notice(tr("EVENT_BOSS_BONUS") % bonus, 2.0)
				game.fx.popup(h, "+%d" % bonus, COLORS[EventRules.Kind.BOSS])
				Sfx.play("bounty")


## Where a car at `s` may drive to: it stops before anything of an event that
## stands in its lane.
func limit(e: Edible, fwd: Vector3, s: float, target: float) -> float:
	var along_x := absf(fwd.x) > 0.5
	for b in blockers:
		if not is_instance_valid(b) or b.falling_into != null or not b.freeze:
			continue
		var side := absf(b.position.z - e.position.z) if along_x else absf(b.position.x - e.position.x)
		if side > (b.size.z if along_x else b.size.x) * 0.5 + 1.0:
			continue
		target = EventRules.car_limit(s, e.extent * 0.5, target, b.position.dot(fwd),
			(b.size.x if along_x else b.size.z) * 0.5)
	return target


## What the pointer leads to, or null.
func _focus() -> Variant:
	if _warning > 0.0:
		return _impact
	if _truck != null and is_instance_valid(_truck):
		return _truck.position
	if _rock != null and is_instance_valid(_rock):
		return _rock.position
	for p in _parts:
		if is_instance_valid(p) and p.falling_into == null:
			return p.position
	return null


## Adds the edge-of-screen arrow of the event to the HUD's list.
func add_pointer(list: Array) -> Array:
	var focus: Variant = _focus()
	if focus == null:
		return list
	var rect := game.get_viewport().get_visible_rect()
	var dir: Vector2
	if game.camera.is_position_behind(focus):
		# The camera never turns: world x/z map straight to screen right/down.
		dir = Vector2(focus.x - game.player.position.x, focus.z - game.player.position.z).normalized()
	else:
		var sp := game.camera.unproject_position(focus)
		if rect.has_point(sp):
			return list
		dir = (sp - rect.get_center()).normalized()
	list.append({"p": EventRules.edge_point(rect.grow(-48.0), dir), "a": dir.angle(), "c": COLORS[_kind],
		"event": true})
	return list
