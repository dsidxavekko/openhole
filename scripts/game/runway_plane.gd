class_name RunwayPlane
extends RefCounted
## The Airport theme's moving attraction: a plane that lands, rolls down the
## runway and takes off again, airliner and light aircraft in turn. It can be
## swallowed only while it is on the ground; from then on it is an ordinary
## Edible. Never part of the city's totals.

enum State { AWAY, FLYING, ROLLING }

const KINDS := ["jet", "prop"]

var game: Node
var factory: EdibleFactory
var runway_x := 0.0

var _half := 0.0
var _planes: Array = [null, null]   # Edible (or a freed one) per kind
var _plane: Edible = null           # the one in the air or rolling
var _state := State.AWAY
var _timer := AirportRules.FIRST_DELAY
var _turn := 0
var _dir := 1.0
var _s := 0.0


func setup(p_game: Node, p_factory: EdibleFactory, blocks: int) -> void:
	game = p_game
	factory = p_factory
	_half = CityGen.map_extent(blocks) / 2.0
	runway_x = AirportRules.runway_x(blocks)
	for i in KINDS.size():
		_planes[i] = _build(i)


static func is_plane(e: Edible) -> bool:
	return e.kind == "jet" or e.kind == "prop"


func step(delta: float) -> void:
	if _state == State.AWAY:
		_timer -= delta
		if _timer <= 0.0:
			_launch()
		return
	# Swallowed or knocked loose: physics takes over.
	if not is_instance_valid(_plane) or _plane.falling_into != null or not _plane.freeze:
		if is_instance_valid(_plane):
			_plane.moving = false
			_plane.linear_velocity *= Vector3(0.25, 1.0, 0.25)
			_planes[KINDS.find(_plane.kind)] = null
		_rest()
		return
	var speed := AirportRules.plane_speed(_s, _half)
	_s += speed * delta
	if _s > _half + AirportRules.LEAD:
		_leave_grid()
		_plane.visible = false
		_rest()
		return
	var alt := AirportRules.altitude(_s, _half)
	_plane.position = Vector3(runway_x, _plane.height / 2.0 + alt, _s * _dir)
	_plane.move_speed = speed
	_set_state(State.ROLLING if alt <= 0.0 and absf(_s) < _half else State.FLYING)
	if _state == State.ROLLING and game._cell_of(_plane.position) != _plane.cell:
		game._grid_remove(_plane)
		game._grid_add(_plane)


func _build(i: int) -> Edible:
	var color: Color = AirportRules.LIVERIES[i * 2]
	var e := factory.build({"k": KINDS[i], "p": Vector3(runway_x, 0, -_half - AirportRules.LEAD), "r": 0.0,
		"s": AirportRules.size_of(KINDS[i]), "c": color})
	e.set_meta("bonus", true)
	e.visible = false
	e.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	e.collision_layer = 0
	game.world.add_child(e)
	return e


func _launch() -> void:
	var i := _turn % KINDS.size()
	if not is_instance_valid(_planes[i]):
		_planes[i] = _build(i)
	_plane = _planes[i]
	_dir = 1.0 if _turn % 2 == 0 else -1.0
	_turn += 1
	_s = -_half - AirportRules.LEAD
	_plane.moving = true
	_plane.rotation = Vector3(0, 0.0 if _dir > 0.0 else PI, 0)
	_plane.position = Vector3(runway_x, _plane.height / 2.0 + AirportRules.APPROACH_HEIGHT, _s * _dir)
	_plane.reset_physics_interpolation()
	_plane.visible = true
	_state = State.FLYING


## Only a plane on the ground can be found by holes and bots.
func _set_state(state: State) -> void:
	if state == _state:
		return
	_state = state
	if state == State.ROLLING:
		_plane.collision_layer = EdibleFactory.EDIBLE_LAYER
		game._grid_add(_plane)
	else:
		_leave_grid()


func _leave_grid() -> void:
	_plane.collision_layer = 0
	game._grid_remove(_plane)


func _rest() -> void:
	_plane = null
	_state = State.AWAY
	_timer = AirportRules.PAUSE
