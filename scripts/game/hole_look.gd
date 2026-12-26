class_name HoleLook
extends Node3D
## Base of the looks that sit inside the hole: follows the drawn position and
## size of the hole and hides with it.

## The surface of what lives in the well stays this deep. Things count as eaten
## once their top is 0.5 under the ground, so everything still there stays
## in front and readable.
const DEPTH := 0.55
## Seconds a hole still counts as eating after the last thing went down.
const EATING_HOLDS := 0.35

var game: Game
var hole: Hole
## Depth times this is how far a point deep in the well has to move away from
## the camera to show in the middle of the hole.
var _lean := 1.0 / tan(deg_to_rad(MatchStage.CAM_PITCH))
var _eating := 0.0


func setup(p_game: Game, p_hole: Hole) -> void:
	game = p_game
	hole = p_hole
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_build()


func _build() -> void:
	pass


func _add(mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(node)
	return node


func _process(delta: float) -> void:
	if not is_instance_valid(hole) or not hole.alive:
		visible = false
		return
	visible = true
	var center := hole.get_global_transform_interpolated().origin
	center.y = 0.0
	var r := lerpf(hole.last_radius, hole.radius, Engine.get_physics_interpolation_fraction())
	_eating = maxf(_eating - delta, 0.0)
	for e in game.falling:
		if is_instance_valid(e) and e.falling_into == hole:
			_eating = EATING_HOLDS
			break
	_animate(delta, center, r)


func _animate(_delta: float, _center: Vector3, _r: float) -> void:
	pass
