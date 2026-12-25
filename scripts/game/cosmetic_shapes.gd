class_name CosmeticShapes
extends RefCounted
## Tiny unshaded meshes for the cosmetic particles: no textures, a few triangles.


static func material(billboard: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		# Without this the particles lose their scale.
		m.billboard_keep_scale = true
	return m


## Regular polygon of radius 1; `dent` < 1 pulls every other corner in (a star).
## `flat` lays it on the ground instead of facing +Z.
static func disc(corners: int, dent: float, flat := false) -> ArrayMesh:
	var v := PackedVector3Array()
	for i in corners:
		v.append(Vector3.ZERO)
		for k in [i, i + 1]:
			var r := 1.0 if k % 2 == 0 else dent
			v.append(_at(TAU * k / corners + PI / 2.0, r, flat))
	return _mesh(v)


## Circle outline with outer radius 1.
static func ring(inner: float, segments: int, flat := false) -> ArrayMesh:
	var v := PackedVector3Array()
	for i in segments:
		var a := TAU * i / segments
		var b := TAU * (i + 1) / segments
		v.append_array([_at(a, inner, flat), _at(a, 1.0, flat), _at(b, 1.0, flat),
			_at(a, inner, flat), _at(b, 1.0, flat), _at(b, inner, flat)])
	return _mesh(v)


static func _at(angle: float, r: float, flat: bool) -> Vector3:
	var p := Vector2.from_angle(angle) * r
	return Vector3(p.x, 0.0, -p.y) if flat else Vector3(p.x, p.y, 0.0)


static func _mesh(vertices: PackedVector3Array) -> ArrayMesh:
	var colors := PackedColorArray()
	colors.resize(vertices.size())
	colors.fill(Color.WHITE)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
