class_name SeeThrough
extends RefCounted
## Turns tall things that hide the player see-through.

## See-through things in front of the camera: Edible -> [[mesh, its override], ...].
var _ghosts := {}
var _ghost_timer := 0.0
var _ghost_mat: StandardMaterial3D

var game: Game


func _init(match_game: Game) -> void:
	game = match_game


## Ten times a second: tall things that hide the player's hole, or that the
## camera is inside of, turn see-through until they are out of the way.
func step(delta: float, focus: Vector3) -> void:
	_ghost_timer -= delta
	if _ghost_timer > 0.0:
		return
	_ghost_timer = 0.1
	var eye := game.camera.position
	var hiding := {}
	var reach := Vector2(eye.x - focus.x, eye.z - focus.z).length() * 0.5 + 12.0
	for bucket in game._cells_around((eye + focus) * 0.5, reach):
		for e: Edible in bucket:
			if e.falling_into == null and ViewRules.hides(game._footprint(e),
					e.position.y + e.height * 0.5, eye, focus, _ghosts.has(e)):
				hiding[e] = true
	for item in _ghosts.keys():
		if not is_instance_valid(item):
			_ghosts.erase(item)
		elif not hiding.has(item):
			for pair in _ghosts[item]:
				if is_instance_valid(pair[0]):
					(pair[0] as GeometryInstance3D).material_override = pair[1]
			_ghosts.erase(item)
	for e: Edible in hiding:
		if _ghosts.has(e):
			continue
		var meshes := []
		for m: GeometryInstance3D in e.find_children("*", "GeometryInstance3D", true, false):
			meshes.append([m, m.material_override])
			m.material_override = _ghost_material()
		_ghosts[e] = meshes


## One shared material, so ghosts cost no extra textures or shaders per model.
func _ghost_material() -> StandardMaterial3D:
	if _ghost_mat == null:
		_ghost_mat = StandardMaterial3D.new()
		_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		# Unshaded: sunlit walls would add up to a white glare.
		_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ghost_mat.albedo_color = Color(0.5, 0.58, 0.7, 0.16)
	return _ghost_mat
