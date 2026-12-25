class_name PlayerTrail
extends Node3D
## Cosmetic trail behind the player's hole: a ribbon (Ribbon, Rainbow) or a
## small pool of particles (Sparks, Bubbles). One draw call, buffers made once.

const RIBBON_POINTS := 16
const RIBBON_SHADER := preload("res://scripts/game/ribbon_trail.gdshader")
## Seconds a ribbon sample stays visible.
const RIBBON_LIFE := 1.2
const PARTICLES := 24
## A longer step between two frames is a teleport, not movement.
const TELEPORT := 4.0

var kind := Cosmetics.Trail.NONE
var hole: Hole
var camera: Camera3D
var _time := 0.0
var _last := Vector3.INF

# Ribbon: a ring buffer of samples and the cross-sections sent to the shader.
var _material: ShaderMaterial
var _at := PackedVector2Array()
var _age := PackedFloat32Array()
var _head := 0
var _points := PackedVector4Array()

# Particles.
var _multi: MultiMesh
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _left := PackedFloat32Array()
var _next := 0
var _spawn_timer := 0.0


func setup(p_kind: int, p_hole: Hole, p_camera: Camera3D) -> void:
	kind = p_kind as Cosmetics.Trail
	hole = p_hole
	camera = p_camera
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if kind == Cosmetics.Trail.RIBBON or kind == Cosmetics.Trail.RAINBOW:
		_make_ribbon()
	else:
		_make_particles()
	_clear()


func _make_ribbon() -> void:
	_at.resize(RIBBON_POINTS)
	_age.resize(RIBBON_POINTS)
	_points.resize(RIBBON_POINTS)
	var uv := PackedVector2Array()
	var vertices := PackedVector3Array()
	var index := PackedInt32Array()
	for i in RIBBON_POINTS:
		uv.append(Vector2(i, -1))
		uv.append(Vector2(i, 1))
		vertices.append(Vector3.ZERO)
		vertices.append(Vector3.ZERO)
		if i > 0:
			var a := (i - 1) * 2
			index.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_material = ShaderMaterial.new()
	_material.shader = RIBBON_SHADER
	_material.set_shader_parameter("rainbow", 1.0 if kind == Cosmetics.Trail.RAINBOW else 0.0)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _material
	_add_drawn(node)


func _make_particles() -> void:
	_pos.resize(PARTICLES)
	_vel.resize(PARTICLES)
	_left.resize(PARTICLES)
	var mesh := CosmeticShapes.ring(0.72, 20) if kind == Cosmetics.Trail.BUBBLES else CosmeticShapes.disc(8, 0.35)
	var mat := CosmeticShapes.material(false)
	mat.render_priority = 1
	mesh.surface_set_material(0, mat)
	_multi = MultiMesh.new()
	_multi.transform_format = MultiMesh.TRANSFORM_3D
	_multi.use_colors = true
	_multi.mesh = mesh
	_multi.instance_count = PARTICLES
	var node := MultiMeshInstance3D.new()
	node.multimesh = _multi
	_add_drawn(node)


func _add_drawn(node: GeometryInstance3D) -> void:
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Vertices move in the shader or per instance: never cull by the mesh bounds.
	node.custom_aabb = AABB(Vector3(-600, -10, -600), Vector3(1200, 60, 1200))
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(node)


## Forgets everything, so death and respawn never draw a line across the map.
func _clear() -> void:
	_last = Vector3.INF
	_age.fill(RIBBON_LIFE)
	_left.fill(0.0)
	if _multi:
		for i in PARTICLES:
			_multi.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))


func _process(delta: float) -> void:
	if not is_instance_valid(hole) or not hole.alive:
		if visible:
			visible = false
			_clear()
		return
	visible = true
	_time += delta
	var center := hole.get_global_transform_interpolated().origin
	if _last != Vector3.INF and center.distance_to(_last) > TELEPORT + hole.radius:
		_clear()
	var moved := 0.0 if _last == Vector3.INF else Vector2(center.x - _last.x, center.z - _last.z).length()
	_last = center
	if _multi:
		_step_particles(delta, center, moved)
	else:
		_step_ribbon(delta, Vector2(center.x, center.z))


func _color() -> Color:
	if hole.is_shifted():
		return Powerup.COLORS[Powerup.Kind.SHIFT]
	if hole.pattern == Skins.Pattern.RAINBOW:
		return Color.from_hsv(fposmod(_time * 0.3, 1.0), 0.8, 1.0)
	return hole.color


func _step_ribbon(delta: float, center: Vector2) -> void:
	var used := GraphicsQuality.particle_count(GameState.graphics, RIBBON_POINTS)
	var radius := hole.radius
	for i in RIBBON_POINTS:
		_age[i] += delta
	# Long enough to show well past the rim, at any size.
	var spacing := (radius * 3.5 + 4.0) / (used - 1)
	var newest := _at[_head]
	if _age[_head] >= RIBBON_LIFE or newest.distance_to(center) >= spacing:
		_head = (_head + 1) % RIBBON_POINTS
		_at[_head] = center
		_age[_head] = 0.0
	var half := radius * (0.75 if kind == Cosmetics.Trail.RAINBOW else 0.55) + 0.1
	var n := 0
	var tail := center
	for k in RIBBON_POINTS:
		if n >= used:
			break
		var j := posmod(_head - k, RIBBON_POINTS)
		# Samples under the hole are skipped: the ribbon starts at the rim.
		if _age[j] >= RIBBON_LIFE or _at[j].distance_to(center) <= radius * 1.05:
			continue
		if n == 0:
			tail = center + (_at[j] - center).normalized() * radius * 0.98
			_points[0] = Vector4(tail.x, tail.y, half, 0.9)
			n = 1
		var fade := 1.0 - float(n) / (used - 1)
		tail = _at[j]
		var old := _age[j] / RIBBON_LIFE
		_points[n] = Vector4(tail.x, tail.y, half * fade, 0.95 * sqrt(maxf(fade, 0.0)) * (1.0 - old * old))
		n += 1
	for i in range(n, RIBBON_POINTS):
		_points[i] = Vector4(tail.x, tail.y, 0.0, 0.0)
	_material.set_shader_parameter("points", _points)
	_material.set_shader_parameter("tint", Color(_color(), 0.6 if hole.is_shifted() else 0.95))


func _step_particles(delta: float, center: Vector3, moved: float) -> void:
	var bubbles := kind == Cosmetics.Trail.BUBBLES
	var used := GraphicsQuality.particle_count(GameState.graphics, PARTICLES)
	var life := 1.0 if bubbles else 0.6
	var radius := hole.radius
	_spawn_timer -= delta
	# Only while moving; the interval keeps the pool from overrunning.
	if moved > delta and _spawn_timer <= 0.0:
		_spawn_timer = life / used
		var i := _next % used
		_next = i + 1
		var back := -Vector3(hole.move_dir.x, 0, hole.move_dir.y).normalized()
		var side := Vector3(-back.z, 0, back.x)
		_pos[i] = center + back * radius * 1.1 + side * randf_range(-radius, radius) * 0.9 + Vector3.UP * 0.25
		_vel[i] = Vector3(randf_range(-0.5, 0.5), 1.1 if bubbles else randf_range(1.0, 2.5), randf_range(-0.5, 0.5))
		_left[i] = life
	var facing := camera.global_basis
	var color := _color()
	var tint := color.lightened(0.6) if bubbles else color
	var base := 0.2 + radius * (0.14 if bubbles else 0.22)
	for i in PARTICLES:
		if _left[i] <= 0.0:
			continue
		_left[i] -= delta
		var k := _left[i] / life
		if not bubbles:
			_vel[i].y -= 6.0 * delta
		_pos[i] += _vel[i] * delta
		# Hidden at the end of life and while the hole is over it again.
		var under := Vector2(_pos[i].x - center.x, _pos[i].z - center.z).length() < radius
		var s := 0.0 if _left[i] <= 0.0 or under or i >= used else base * (1.5 - k * 0.7 if bubbles else 0.4 + k)
		# Every third one stands out, so the skin colour does not wash into the road.
		var c := tint if i % 3 != 0 else (Color.WHITE if bubbles else Color("ffd60a"))
		c.a = clampf(k * 1.6, 0.0, 1.0)
		_multi.set_instance_transform(i, Transform3D(facing.scaled(Vector3(s, s, s)), _pos[i]))
		_multi.set_instance_color(i, c)
