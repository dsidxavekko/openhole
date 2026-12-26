class_name EyeLook
extends HoleLook
## Looks of the EYE skin: a big eyeball deep in the hole. It watches the nearest
## thing it could eat, blinks, and its pupil widens while eating. Shifted, it
## closes. One draw call.

const SHADER := preload("res://scripts/game/eye.gdshader")
## Seconds between two looks around.
const LOOK_EVERY := 0.12
const BLINK := 0.22

var _material: ShaderMaterial
var _ball: MeshInstance3D
var _look := 0.0
## Untyped on purpose: the thing gets freed when it is eaten.
var _target: Variant = null
var _gaze := Vector2.ZERO
var _open := 1.0
var _pupil := 0.0
var _until_blink := 2.0
var _blinking := 0.0


func _build() -> void:
	var dome := SphereMesh.new()
	dome.radius = 1.0
	dome.height = 1.0
	dome.is_hemisphere = true
	dome.radial_segments = 32
	dome.rings = 12
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_ball = _add(dome, _material)


func _animate(delta: float, center: Vector3, r: float) -> void:
	_look -= delta
	if _look <= 0.0:
		_look = LOOK_EVERY
		_target = _find_target(center, r)
	var want := Vector2.ZERO
	if is_instance_valid(_target) and not (_target as Node).is_queued_for_deletion():
		var p: Vector3 = (_target as Edible).position
		want = (Vector2(p.x - center.x, p.z - center.z) / (r * 1.6)).limit_length(1.0)
	else:
		want = hole.move_dir * 0.6
	_gaze = _gaze.lerp(want, 1.0 - exp(-9.0 * delta))
	_pupil = lerpf(_pupil, 1.0 if _eating > 0.0 else 0.0, 1.0 - exp(-8.0 * delta))

	_until_blink -= delta
	if _until_blink <= 0.0 and _eating <= 0.0:
		_until_blink = randf_range(1.8, 4.5)
		_blinking = BLINK
	_blinking = maxf(_blinking - delta, 0.0)
	var open := 1.0 - sin(_blinking / BLINK * PI)
	if hole.is_shifted():
		open = 0.06
	_open = move_toward(_open, open, delta * 12.0)

	_material.set_shader_parameter("gaze", _gaze)
	_material.set_shader_parameter("open", _open)
	_material.set_shader_parameter("pupil", _pupil)
	_material.set_shader_parameter("detail", GameState.graphics != GraphicsQuality.Level.LOW)
	var size := r * 0.86
	var height := r * 0.34
	_ball.scale = Vector3(size, height, size)
	_ball.position = center + Vector3(0.0, -DEPTH - height,
		-minf((DEPTH + height * 0.3) * _lean, r * 0.3))


## What is falling in, or else the closest thing that would fit.
func _find_target(center: Vector3, r: float) -> Edible:
	var best: Edible = null
	var best_d := INF
	for e in game.falling:
		if is_instance_valid(e) and e.falling_into == hole:
			return e
	var reach := r * 2.0 + 8.0
	for bucket in game._cells_in_reach(center, r, reach):
		for e: Edible in bucket:
			if not HoleRules.fits(e.fit_size, hole.radius):
				continue
			var d := Vector2(e.position.x - center.x, e.position.z - center.z).length_squared()
			if d < best_d and d < reach * reach:
				best = e
				best_d = d
	return best
