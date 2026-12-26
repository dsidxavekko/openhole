class_name Kraken
extends Maw
## Looks of the KRAKEN skin: eight suckered tentacles that lie over the rim with
## curled tips, wave, and wrap around what is falling in. Grabbing works like
## the Maw's tongues, which this builds on; shifted, the tentacles pull back.
## Two draw calls: the tentacles and a pair of eyes in the deep.

const ARM_SHADER := preload("res://scripts/game/kraken.gdshader")
const EYES_SHADER := preload("res://scripts/game/kraken_eyes.gdshader")
## Arms in use on Low graphics.
const ARMS_LOW := 5

var _eyes: MeshInstance3D
var _time := 0.0
## 1 with the arms out, 0 pulled into the hole.
var _out := 1.0
var _wrap := PackedFloat32Array()


func _build() -> void:
	_count = SkinMeshes.ARMS
	_count_low = ARMS_LOW
	_wrap.resize(_count)
	_material = ShaderMaterial.new()
	_material.shader = ARM_SHADER
	var arms := _add(MawMesh.tongues(_count, SkinMeshes.ARM_SEGMENTS), _material)
	# The vertices are placed in the shader: never cull by the mesh bounds.
	arms.custom_aabb = AABB(Vector3(-600, -20, -600), Vector3(1200, 80, 1200))
	var quad := PlaneMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var look := ShaderMaterial.new()
	look.shader = EYES_SHADER
	_eyes = _add(quad, look)


func _angle_of(i: int) -> float:
	return TAU * (i + 0.5) / _used


## The arm nearest to the prey takes it.
func _grab(i: int, e: Edible) -> bool:
	var to := Vector2(e.position.x - hole.position.x, e.position.z - hole.position.z).angle()
	var best := i
	for j in _used:
		if (_state[j] == REST or _state[j] == LICK) and e.get_instance_id() != _dropped[j] \
				and absf(angle_difference(_angle_of(j), to)) < absf(angle_difference(_angle_of(best), to)):
			best = j
	return super(best, e)


func _root(i: int, center: Vector3, r: float) -> Vector3:
	var a := _angle_of(i)
	return center + Vector3(cos(a) * r * 0.3, -r - 1.0, sin(a) * r * 0.3)


## Idle arms stay out over the rim, swaying.
func _home(i: int, _from: Vector3, center: Vector3, r: float) -> Vector3:
	var a := _angle_of(i) + sin(_time * 1.3 + i * 2.4) * 0.22
	var far := r * (1.18 + 0.1 * sin(_time * 1.9 + i * 1.7)) + 0.15
	var up := 0.12 + r * 0.09 * (1.0 + 0.8 * maxf(sin(_time * 1.6 + i * 2.1), 0.0))
	return center + Vector3(cos(a) * far, up, sin(a) * far)


func _shape(i: int, root: Vector3, r: float) -> void:
	var tip := _tip[i]
	var turn := 1.0 if i % 2 == 0 else -1.0
	_wrap[i] = move_toward(_wrap[i], 1.0 if _state[i] == GRIP else 0.0, get_process_delta_time() * 5.0)
	var curl := r * 0.17 + 0.14
	if _wrap[i] > 0.0 and is_instance_valid(_prey[i]):
		curl = lerpf(curl, minf((_prey[i] as Edible).extent * 0.55 + r * 0.05, r * 0.7), _wrap[i])
	var chord := Vector2(tip.x - root.x, tip.z - root.z)
	var dir := chord.normalized() if chord.length() > 0.001 else Vector2.from_angle(_angle_of(i))
	# The curl goes around the thing that is held, so the arm ends beside it.
	var wrist := tip + Vector3(dir.y, 0.0, -dir.x) * turn * curl * _wrap[i]
	var reach := Vector2(wrist.x - root.x, wrist.z - root.z)
	var mid := Vector2(root.x, root.z) + reach.limit_length(r * 0.85) * 0.7
	var high := maxf(wrist.y, 0.0) + r * 0.45 + 0.6 if wrist.y > -0.5 else lerpf(root.y, wrist.y, 0.6)
	var bend := Vector3(mid.x, high, mid.y)
	if _out < 1.0:
		var hidden := root + Vector3.UP * 0.3
		wrist = hidden.lerp(wrist, _out)
		bend = hidden.lerp(bend, _out)
		curl *= _out
	_base[i] = Vector4(root.x, root.y, root.z, (r * 0.16 + 0.08) * _out)
	_bend[i] = Vector4(bend.x, bend.y, bend.z, r * 0.07 * _out)
	_ends[i] = Vector4(wrist.x, wrist.y, wrist.z, turn * curl)


func _animate(delta: float, center: Vector3, r: float, _busy: bool) -> void:
	_time += delta
	_out = move_toward(_out, 0.0 if hole.is_shifted() else 1.0, delta * 5.0)
	var depth := HoleLook.DEPTH + r * 0.2
	_eyes.position = center + Vector3(0.0, -depth, -minf(depth / tan(deg_to_rad(MatchStage.CAM_PITCH)), r * 0.35))
	_eyes.scale = Vector3.ONE * r * 0.7
