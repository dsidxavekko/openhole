class_name Train
extends RefCounted
## The Railway theme's train. It drives the cars itself (they are not traffic
## movers), keeps them in the game's grid while they are on the map, and tells
## cross traffic when to wait. A car is "taken" as soon as a hole starts
## swallowing it or wakes it: from then on it is an ordinary Edible.

## RETIRED: left the map without being taken, so it can run again.
enum State { DRIVING, BRAKING, STOPPED, TAKEN, RETIRED }

var game: Node
var factory: EdibleFactory
var rail_x := 0.0

var _blocks := 0
var _half := 0.0
var _cars: Array = []                 # Edible or a freed one, front first
var _state := PackedInt32Array()
var _speed := PackedFloat32Array()
var _in_grid: Array[bool] = []
var _closed: Array[bool] = []         # per cross road line
var _dir := 1.0
var _timer := TrainRules.FIRST_DELAY
var _running := false
var _horn_due := false


func setup(p_game: Node, p_factory: EdibleFactory, blocks: int) -> void:
	game = p_game
	factory = p_factory
	_blocks = blocks
	_half = CityGen.map_extent(blocks) / 2.0
	rail_x = TrainRules.rail_x(blocks)
	_closed.resize(blocks + 1)
	_closed.fill(false)
	for i in TrainRules.CARS.size():
		var e := _build(i)
		_cars.append(e)
		_state.append(State.RETIRED)
		_speed.append(0.0)
		_in_grid.append(false)
		# The first train is part of the city's value.
		game.total_points += e.points
		game.total_count += 1


static func is_car(e: Edible) -> bool:
	return e.kind == "train"


func step(delta: float) -> void:
	if _running:
		_drive(delta)
	else:
		_timer -= delta
		if _timer <= 0.0 and track_clear():
			_launch()
	_update_crossings()


## No car of an earlier train is left on the track.
func track_clear() -> bool:
	for i in _cars.size():
		if _state[i] != State.RETIRED and _on_track(i):
			return false
	return true


func _on_track(i: int) -> bool:
	if not is_instance_valid(_cars[i]):
		return false
	var p: Vector3 = _cars[i].position
	return absf(p.x - rail_x) < 4.0 and absf(p.z) < _half


func _build(i: int) -> Edible:
	var e := factory.build_train_car(TrainRules.CARS[i])
	e.visible = false
	e.position = Vector3(rail_x, e.height / 2.0, -_half - TrainRules.LEAD - 60.0)
	for other in _cars:
		if is_instance_valid(other):
			e.add_collision_exception_with(other)
	game.world.add_child(e)
	return e


func _launch() -> void:
	var offsets := TrainRules.offsets()
	var nose := -_dir * (_half + TrainRules.LEAD)
	for i in _cars.size():
		if _state[i] != State.RETIRED or not is_instance_valid(_cars[i]):
			# A replacement for an eaten car: extra food, not part of the city.
			_cars[i] = _build(i)
			_cars[i].set_meta("bonus", true)
			_in_grid[i] = false
		var e: Edible = _cars[i]
		e.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		e.moving = true
		e.move_speed = TrainRules.SPEED
		e.position = Vector3(rail_x, e.height / 2.0, nose - _dir * offsets[i])
		e.rotation = Vector3(0, 0.0 if _dir > 0.0 else PI, 0)
		e.reset_physics_interpolation()
		e.visible = true
		_state[i] = State.DRIVING
		_speed[i] = TrainRules.SPEED
	_running = true
	_horn_due = true


func _drive(delta: float) -> void:
	_check_taken()
	var moving := false
	for i in _cars.size():
		if _state[i] != State.DRIVING and _state[i] != State.BRAKING:
			continue
		var e: Edible = _cars[i]
		if _state[i] == State.BRAKING:
			_speed[i] = TrainRules.brake_speed(_speed[i], delta)
		e.move_speed = _speed[i]
		e.position.z += _dir * _speed[i] * delta
		_bin(i)
		if _state[i] == State.DRIVING and e.position.z * _dir > _half + e.extent:
			_state[i] = State.RETIRED
			e.visible = false
		elif _speed[i] <= 0.0:
			_park(i)
		else:
			moving = true
	if _horn_due and is_instance_valid(_cars[0]) and _state[0] == State.DRIVING \
			and _cars[0].position.z * _dir > -_half:
		_horn_due = false
		_horn(_cars[0].position)
	if not moving:
		_running = false
		_timer = TrainRules.PAUSE
		_dir = -_dir


func _check_taken() -> void:
	var taken := []
	var fresh := false
	for i in _cars.size():
		if _state[i] != State.TAKEN and _state[i] != State.RETIRED:
			var e = _cars[i]
			if not is_instance_valid(e) or e.falling_into != null or not e.freeze:
				_state[i] = State.TAKEN
				fresh = true
				if is_instance_valid(e):
					# Drop into the hole instead of sliding on at train speed.
					e.linear_velocity *= Vector3(0.25, 1.0, 0.25)
		taken.append(_state[i] == State.TAKEN)
	if not fresh:
		return
	var brakes := TrainRules.braking(taken)
	for i in _cars.size():
		if brakes[i] and _state[i] == State.DRIVING:
			_state[i] = State.BRAKING


## A braked car has come to rest: ordinary food from now on.
func _park(i: int) -> void:
	var e: Edible = _cars[i]
	e.moving = false
	e.move_speed = 0.0
	e.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	# Out of everyone's reach beyond the edge: it just waits for the next run.
	_state[i] = State.STOPPED if absf(e.position.z) < _half else State.RETIRED


## Only cars on the map can be found by holes and bots.
func _bin(i: int) -> void:
	var e: Edible = _cars[i]
	var inside := absf(e.position.z) < _half
	if _in_grid[i] and (not inside or game._cell_of(e.position) != e.cell):
		game._grid_remove(e)
		_in_grid[i] = false
	if inside and not _in_grid[i]:
		game._grid_add(e)
		_in_grid[i] = true


func _update_crossings() -> void:
	for j in _closed.size():
		var cross_z := -_half + CityGen.ROAD / 2.0 + j * CityGen.PITCH
		var closed := false
		for i in _cars.size():
			if _state[i] == State.RETIRED or not is_instance_valid(_cars[i]):
				continue
			var e: Edible = _cars[i]
			if absf(e.position.x - rail_x) < 4.0 \
					and TrainRules.closes(e.position.z, e.extent, _dir, e.move_speed if e.moving else 0.0,
						_state[i] != State.DRIVING, cross_z):
				closed = true
				break
		_closed[j] = closed


func _horn(at: Vector3) -> void:
	if game.attract:
		return
	var d: float = at.distance_to(game.player.position)
	Sfx.play("horn", 1.0, clampf((20.0 - d) * 0.2, -22.0, 0.0), 5000)


# --- Cross traffic -----------------------------------------------------------

## New position along the lane (in "s", see Game._traffic_step) for a car that
## wants `target`: it waits before the crossing while the train is near, or
## while there is no room to get all the way off the track. `queued` is the
## length of the lane's cars between this track and the next crossing.
func limit(lane_z: float, dsign: float, s: float, half_len: float, target: float, queued: float) -> float:
	var line := rail_x * dsign - CityGen.ROAD / 2.0 - 0.3
	if s + half_len > line + 0.05 or target + half_len <= line:
		return target
	var j := clampi(roundi((lane_z + _half - CityGen.ROAD / 2.0) / CityGen.PITCH), 0, _blocks)
	var room := CityGen.PITCH - CityGen.ROAD / 2.0 - 0.3 - TrainRules.CLEARANCE
	if _closed[j] or queued + half_len * 2.0 > room:
		return maxf(line - half_len, s)
	return target


## How much of that room a car at `s` uses up.
func queue_length(dsign: float, s: float, half_len: float) -> float:
	var past := s + half_len - (rail_x * dsign - CityGen.ROAD / 2.0 - 0.3)
	return half_len * 2.0 + 1.5 if past > 0.05 and past <= CityGen.PITCH else 0.0


## Where a bonus may float: not in the middle of the track.
func off_track(x: float) -> float:
	return rail_x + 4.0 if absf(x - rail_x) < TrainRules.CLEARANCE else x
