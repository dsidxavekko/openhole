class_name Maw
extends Node3D
## Looks of the TEETH skin: two rows of teeth turning against each other and
## tongues that shoot out of the hole, grab what it is pulling in and drag it
## down. Cosmetic only: the tongues follow things that the normal rules already
## move, so the skin gives no advantage. Three draw calls, buffers made once.

const TONGUES := MawMesh.TONGUES
## Tongues in use on Low graphics; the others stay folded away.
const TONGUES_LOW := 3
const TONGUE_SHADER := preload("res://scripts/game/tongue.gdshader")
const OUTER_TEETH := 14
const INNER_TEETH := 11
## Turns of the outer row, radians per second: calm, and while eating.
const SPIN := 0.4
const SPIN_EATING := 1.5
## Seconds a tongue holds on to something that does not come closer.
const HOLD := 0.9
## Seconds between two looks around for things to grab.
const LOOK_EVERY := 0.08

enum { REST, REACH, GRIP, BACK, LICK }

var game: Game
var hole: Hole
## Off in a replay: there the tongues only lick.
var hunts := true
var _outer: MeshInstance3D
var _inner: MeshInstance3D
var _material: ShaderMaterial
var _spin := SPIN
var _look := 0.0
var _used := TONGUES
## Tongues this skin has, and how many of them stay in use on Low graphics.
var _count := TONGUES
var _count_low := TONGUES_LOW

var _state := PackedInt32Array()
var _timer := PackedFloat32Array()
var _tip := PackedVector3Array()
var _angle := PackedFloat32Array()
## Untyped on purpose: the things get freed when they are eaten.
var _prey: Array = []
## Instance id of the last thing let go, so it is not grabbed again at once.
var _dropped := PackedInt64Array()

var _base := PackedVector4Array()
var _bend := PackedVector4Array()
var _ends := PackedVector4Array()


func setup(p_game: Game, p_hole: Hole) -> void:
	game = p_game
	hole = p_hole
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_build()
	_prey.resize(_count)
	_state.resize(_count)
	_timer.resize(_count)
	_tip.resize(_count)
	_angle.resize(_count)
	_dropped.resize(_count)
	_base.resize(_count)
	_bend.resize(_count)
	_ends.resize(_count)
	_reset()


## Meshes and materials, made once.
func _build() -> void:
	var enamel := StandardMaterial3D.new()
	enamel.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	enamel.vertex_color_use_as_albedo = true
	enamel.vertex_color_is_srgb = true
	enamel.cull_mode = BaseMaterial3D.CULL_DISABLED
	_outer = _add(MawMesh.teeth(OUTER_TEETH, 1.03, 0.7, 0.02, 1.0), enamel)
	_inner = _add(MawMesh.teeth(INNER_TEETH, 0.98, 0.6, -0.32, 0.62), enamel)
	_material = ShaderMaterial.new()
	_material.shader = TONGUE_SHADER
	var tongues := _add(MawMesh.tongues(), _material)
	# The vertices are placed in the shader: never cull by the mesh bounds.
	tongues.custom_aabb = AABB(Vector3(-600, -20, -600), Vector3(1200, 80, 1200))


func _add(mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(node)
	return node


func _reset() -> void:
	for i in _count:
		_state[i] = REST
		_timer[i] = 0.4 + i * 0.5
		_prey[i] = null
		_dropped[i] = 0
		_tip[i] = Vector3.INF


func _process(delta: float) -> void:
	if not is_instance_valid(hole) or not hole.alive:
		if visible:
			visible = false
			_reset()
		return
	visible = true
	var center := hole.get_global_transform_interpolated().origin
	center.y = 0.0
	var r := lerpf(hole.last_radius, hole.radius, Engine.get_physics_interpolation_fraction())
	_used = _count_low if GameState.graphics == GraphicsQuality.Level.LOW else _count
	_look -= delta
	if _look <= 0.0:
		_look = LOOK_EVERY
		if hunts and not hole.is_shifted():
			_find_prey(center, r)
	var busy := false
	for i in _used:
		_step_tongue(i, delta, center, r)
		busy = busy or _state[i] == GRIP
	for i in range(_used, _count):
		_prey[i] = null
		_state[i] = REST
		_base[i] = Vector4.ZERO
		_bend[i] = Vector4.ZERO
		_ends[i] = Vector4.ZERO
	_material.set_shader_parameter("base", _base)
	_material.set_shader_parameter("bend", _bend)
	_material.set_shader_parameter("tip", _ends)
	_animate(delta, center, r, busy)


## What moves besides the tongues: the two rows of teeth.
func _animate(delta: float, center: Vector3, r: float, busy: bool) -> void:
	_spin = lerpf(_spin, SPIN_EATING if busy else SPIN, 1.0 - exp(-6.0 * delta))
	for row: MeshInstance3D in [_outer, _inner]:
		row.position = center
		row.scale = Vector3.ONE * r
	_outer.rotation.y = fposmod(_outer.rotation.y + _spin * delta, TAU)
	_inner.rotation.y = fposmod(_inner.rotation.y - _spin * 1.4 * delta, TAU)


## Gives every free tongue something to grab: first what is falling in, then
## what the hole is pulling closer.
func _find_prey(center: Vector3, r: float) -> void:
	var free_tongue := _free_tongue()
	if free_tongue < 0:
		return
	for e in game.falling:
		if is_instance_valid(e) and e.falling_into == hole and e.position.y > -0.2 and _grab(free_tongue, e):
			free_tongue = _free_tongue()
			if free_tongue < 0:
				return
	var reach := hole.magnet_radius()
	for bucket in game._cells_in_reach(center, r, reach):
		for e: Edible in bucket:
			if e.falling_into != null or e.freeze or not e.magnetic or not HoleRules.fits(e.fit_size, hole.radius):
				continue
			var d := Vector2(e.position.x - center.x, e.position.z - center.z).length()
			if d < minf(reach, r * 1.5 + 1.5) and _grab(free_tongue, e):
				free_tongue = _free_tongue()
				if free_tongue < 0:
					return


func _free_tongue() -> int:
	for i in _used:
		if _state[i] == REST or _state[i] == LICK:
			return i
	return -1


func _grab(i: int, e: Edible) -> bool:
	if e.get_instance_id() == _dropped[i]:
		return false
	for other in _prey:
		if is_instance_valid(other) and other == e:
			return false
	_prey[i] = e
	_state[i] = REACH
	_timer[i] = HOLD
	return true


func _step_tongue(i: int, delta: float, center: Vector3, r: float) -> void:
	var root := _root(i, center, r)
	var home := _home(i, root, center, r)
	if _tip[i] == Vector3.INF:
		_tip[i] = home
	_timer[i] -= delta
	var goal := home
	var speed := r * 9.0 + 10.0
	match _state[i]:
		REST:
			# Now and then a hungry lick over the rim.
			if _timer[i] <= 0.0 and not hole.is_shifted():
				_state[i] = LICK
				_timer[i] = 0.7
				_angle[i] = randf() * TAU
		LICK:
			var a := _angle[i] + sin(_timer[i] * 9.0) * 0.35
			goal = center + Vector3(cos(a) * r * 1.2, 0.3 + r * 0.12, sin(a) * r * 1.2)
			speed *= 0.6
			if _timer[i] <= 0.0:
				_state[i] = BACK
		REACH, GRIP:
			var e: Variant = _prey[i]
			if not is_instance_valid(e) or hole.is_shifted() or (e as Edible).is_queued_for_deletion():
				_let_go(i, 0)
			else:
				var body := e as Edible
				goal = body.get_global_transform_interpolated().origin + Vector3.UP * body.height * 0.25
				var falls := body.falling_into == hole
				if goal.y < -r - 1.0:
					_let_go(i, 0)
				elif not falls and (_timer[i] <= 0.0 or body.falling_into != null):
					_let_go(i, body.get_instance_id())
				elif _state[i] == REACH and _tip[i].distance_to(goal) < 0.3 + r * 0.1:
					_state[i] = GRIP
	if _state[i] == GRIP:
		_tip[i] = goal
	else:
		if _state[i] == BACK:
			goal = home
		# Keeps up with a moving hole, then closes in on the goal.
		_tip[i] = _tip[i].move_toward(goal, (speed + hole.speed()) * delta)
		if _state[i] == BACK and _tip[i].distance_to(home) < 0.2:
			_state[i] = REST
			_timer[i] = randf_range(0.8, 2.5)
	_shape(i, root, r)


## Where a tongue grows from, deep in the hole.
func _root(i: int, center: Vector3, r: float) -> Vector3:
	var a := TAU * i / _count
	return center + Vector3(cos(a) * r * 0.15, -r - 1.0, sin(a) * r * 0.15)


## Where an idle tongue waits.
func _home(_i: int, root: Vector3, _center: Vector3, _r: float) -> Vector3:
	return root + Vector3.UP * 0.3


## Turns the tip position into the curve the shader draws.
func _shape(i: int, root: Vector3, r: float) -> void:
	var tip := _tip[i]
	# The arc leads up through the middle and over the rim, not through it.
	# Bending inside the hole keeps a far tongue above the ground at the rim.
	var side := Vector3(tip.x - root.x, 0.0, tip.z - root.z)
	var arc := root + (side * 0.45).limit_length(r * 0.5)
	arc.y = tip.y + r * 0.9 + 0.9 if tip.y > -0.5 else lerpf(root.y, tip.y, 0.6)
	var out := clampf((tip.y - root.y) / (r + 1.0), 0.0, 1.0)
	_base[i] = Vector4(root.x, root.y, root.z, r * 0.14 + 0.05)
	_bend[i] = Vector4(arc.x, arc.y, arc.z, r * 0.12 * out)
	_ends[i] = Vector4(tip.x, tip.y, tip.z, 0.0)


func _let_go(i: int, dropped: int) -> void:
	_prey[i] = null
	_dropped[i] = dropped
	_state[i] = BACK
