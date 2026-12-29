class_name Traffic
extends RefCounted
## Cars: lanes, traffic lights and wrapping around the map edge.

## Traffic light cycle: horizontal green, all red, vertical green, all red.
const LIGHT_CYCLE := 16.0
var movers := {}          # Edible -> true (driving cars)
var lanes := {}           # lane key -> Array[Edible], leader first
var _traffic_time := 0.0
## Lanes nobody can see move in bigger steps, a few of them each tick.
const FAR_EVERY := 4
const FAR_MARGIN := 18.0
var _tick := 0
## Ticks in which every lane gets its upkeep() once, a lane or two at a time.
const UPKEEP_TICKS := 24
var _keys: Array = []
var _next_key := 0

var game: Game


func _init(match_game: Game) -> void:
	game = match_game


func _lane_key(e: Edible) -> String:
	var fwd := e.transform.basis.z
	if absf(fwd.x) > 0.5:
		return "h%d:%d" % [roundi(e.position.z * 10.0), signi(roundi(fwd.x))]
	return "v%d:%d" % [roundi(e.position.x * 10.0), signi(roundi(fwd.z))]


func add_mover(e: Edible) -> void:
	var key := _lane_key(e)
	if not lanes.has(key):
		lanes[key] = []
		# One speed per lane, so cars never catch up with each other.
		lanes[key].append(randf_range(5.0, 8.0))
	e.move_speed = lanes[key][0]
	lanes[key].append(e)
	movers[e] = true


## Leader first (largest coordinate along the driving direction); slot 0 is the speed.
func sort_lanes() -> void:
	for key in lanes.keys():
		_sort_lane(key)


func _sort_lane(key: String) -> void:
	var list: Array = lanes[key]
	var speed: float = list[0]
	var cars: Array = []
	for i in range(1, list.size()):
		var e = list[i]
		if is_instance_valid(e) and e.moving:
			cars.append(e)
	cars.sort_custom(func(a: Edible, b: Edible):
		return a.position.dot(a.transform.basis.z) > b.position.dot(b.transform.basis.z))
	lanes[key] = [speed] + cars


func _green(horizontal: bool) -> bool:
	var t := fmod(_traffic_time, LIGHT_CYCLE)
	return t < 5.0 if horizontal else (t >= 8.0 and t < 13.0)


## Stop position (car front, along the driving direction) before the next crossing, or INF.
func _stop_line(front: float, dsign: float) -> float:
	# Crossing centres in world coords are -half + ROAD/2 + j * PITCH; in "s" they are mirrored by dsign.
	var best := INF
	var blocks := game._blocks()
	for j in blocks + 1:
		var c := (-game.half_extent + CityGen.ROAD / 2.0 + j * CityGen.PITCH) * dsign
		var line := c - CityGen.ROAD / 2.0 - 0.3
		if line >= front - 0.05 and line < best:
			best = line
	return best


func step(delta: float) -> void:
	_traffic_time += delta
	# Driving range along X: the Port theme cuts the roads short at the quay.
	var west := 2.0 - game.half_extent
	var east := minf(game.half_extent - 2.0, game.port_edge - PortRules.TURN_MARGIN)
	if game.train != null:
		game.train.step(delta)
	if game.runway != null:
		game.runway.step(delta)
	# A car that wrapped around is now the last one in its lane: re-sort right away,
	# otherwise it keeps the leader slot and drives through the car in front of it.
	var wrapped_lanes: Array[String] = []
	_tick += 1
	var near := game.view_reach() + Vector2(FAR_MARGIN, FAR_MARGIN)
	var focus := game.player.position
	var turn := 0
	var tick_delta := delta
	for key in lanes:
		var list: Array = lanes[key]
		if list.size() < 2:
			continue
		var horizontal: bool = (key as String).begins_with("h")
		delta = tick_delta
		turn += 1
		var first = list[1]
		if is_instance_valid(first):
			var at: Vector3 = first.position
			if absf(at.z - focus.z) > near.y if horizontal else absf(at.x - focus.x) > near.x:
				if (_tick + turn) % FAR_EVERY != 0:
					continue
				delta = tick_delta * FAR_EVERY
		var green := _green(horizontal)
		var leader_back := INF
		# Cars between the railway and the next crossing (see Train.limit).
		var queued := 0.0
		for i in range(1, list.size()):
			var e = list[i]
			if not is_instance_valid(e) or not e.moving:
				continue
			var fwd: Vector3 = e.transform.basis.z
			var dsign := signf(fwd.x if horizontal else fwd.z)
			var half_len: float = e.extent * 0.5
			var s: float = e.position.dot(fwd)
			var pace: float = e.move_speed * delta * game.weather.traffic_scale()
			var target: float = s + pace
			if not green:
				var line := _stop_line(s + half_len, dsign)
				if line < INF and s + half_len + pace > line:
					target = minf(target, line - half_len)
			if leader_back < INF:
				target = minf(target, leader_back - half_len - 1.5)
			target = maxf(target, s)
			if game.train != null and horizontal:
				target = game.train.limit(e.position.z, dsign, s, half_len, target, queued)
				queued += game.train.queue_length(dsign, target, half_len)
			if not game.events.blockers.is_empty():
				target = game.events.limit(e, fwd, s, target)
			leader_back = target - half_len
			# Waiting cars (most of them at a red light) cost nothing more.
			if target == s:
				continue
			var p: Vector3 = e.position + fwd * (target - s)
			var wrapped := false
			if horizontal and (p.x > east if dsign > 0.0 else p.x < west):
				p.x -= dsign * (east - west)
				wrapped = true
			elif not horizontal and absf(p.z) > game.half_extent - 2.0 and signf(p.z) == dsign:
				p.z -= dsign * (game.half_extent * 2.0 - 4.0)
				wrapped = true
			# A queue at a closed crossing or behind an event can reach the map edge: wait there
			# instead of reappearing inside it.
			if wrapped and (game.train != null or game.port_edge < INF or not game.events.blockers.is_empty()) and _lane_tail(list) < p.dot(fwd) + half_len + 1.5:
				p = e.position
				wrapped = false
			e.position = p
			if wrapped:
				e.reset_physics_interpolation()
				leader_back = INF
				if not wrapped_lanes.has(key):
					wrapped_lanes.append(key)
	for key in wrapped_lanes:
		_sort_lane(key)
	_upkeep()


## Order and grid cells of a few lanes. All of them at once, twice a second, was
## a small but regular hitch.
func _upkeep() -> void:
	if _keys.size() != lanes.size():
		_keys = lanes.keys()
	for i in ceili(_keys.size() / float(UPKEEP_TICKS)):
		_next_key = (_next_key + 1) % _keys.size()
		var key: String = _keys[_next_key]
		_sort_lane(key)
		var list: Array = lanes[key]
		for j in range(1, list.size()):
			var e: Edible = list[j]
			if game._cell_of(e.position) != e.cell:
				game._grid_remove(e)
				game._grid_add(e)


## Rear end of the last car of a lane, along its driving direction.
func _lane_tail(list: Array) -> float:
	var tail := INF
	for i in range(1, list.size()):
		var e = list[i]
		if is_instance_valid(e) and e.moving:
			tail = minf(tail, e.position.dot(e.transform.basis.z) - e.extent * 0.5)
	return tail
