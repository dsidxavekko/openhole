class_name VortexLook
extends HoleLook
## Looks of the VORTEX skin: a glowing accretion disc around the rim and a
## spiral down into the well, turning faster while eating. One draw call.

const SHADER := preload("res://scripts/game/vortex.gdshader")
## Turns of the pattern per second: calm, and while eating.
const SPIN := 0.35
const SPIN_EATING := 1.4

var _material: ShaderMaterial
var _node: MeshInstance3D
var _speed := SPIN
var _phase := 0.0
var _glow := 1.0


func _build() -> void:
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_node = _add(SkinMeshes.vortex(), _material)


func _animate(delta: float, center: Vector3, r: float) -> void:
	var eating := _eating > 0.0
	_speed = lerpf(_speed, SPIN_EATING if eating else SPIN, 1.0 - exp(-5.0 * delta))
	# Accumulated here: TIME times a changing speed would jump.
	_phase = fposmod(_phase + _speed * delta, 1.0)
	var glow := 0.25 if hole.is_shifted() else (1.35 if eating else 1.0)
	_glow = lerpf(_glow, glow, 1.0 - exp(-6.0 * delta))
	_material.set_shader_parameter("phase", _phase)
	_material.set_shader_parameter("glow", _glow)
	_material.set_shader_parameter("drop", DEPTH / r)
	_material.set_shader_parameter("lean", _lean)
	_material.set_shader_parameter("detail", GameState.graphics != GraphicsQuality.Level.LOW)
	_node.position = center
	_node.scale = Vector3.ONE * r
