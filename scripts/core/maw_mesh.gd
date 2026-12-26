class_name MawMesh
extends RefCounted
## Meshes of the Maw skin (see Maw): the rings of teeth and the tongues.

## Must match TONGUES in tongue.gdshader.
const TONGUES := 6
const SEGMENTS := 14
const SIDES := 8
const ENAMEL := Color(0.96, 0.94, 0.86)


## A ring of pointed teeth for a hole of radius 1: roots at `root`, points
## towards the middle at `point`.
static func teeth(count: int, root: float, point: float, y: float, light: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var half := TAU / count * 0.46
	for i in count:
		var a := TAU * i / count
		var at := func(angle: float, r: float, h: float) -> Vector3:
			return Vector3(cos(angle) * r, y + h, sin(angle) * r)
		var left: Vector3 = at.call(a - half, root, 0.0)
		var right: Vector3 = at.call(a + half, root, 0.0)
		var ridge: Vector3 = at.call(a, root, 0.12)
		var tip: Vector3 = at.call(a, point, -0.06)
		for face in [[left, ridge, tip, 1.0], [ridge, right, tip, 0.76], [left, right, ridge, 0.6]]:
			var c: Color = ENAMEL * (light * float(face[3]))
			c.a = 1.0
			for k in 3:
				verts.append(face[k])
				colors.append(c)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func tongues(count := TONGUES, segments := SEGMENTS, sides := SIDES) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var index := PackedInt32Array()
	for t in count:
		var first := verts.size()
		for s in segments + 1:
			# Rows get denser near the end, where the tip is rounded.
			var along := 1.0 - pow(1.0 - float(s) / segments, 1.6)
			for k in sides:
				verts.append(Vector3.ZERO)
				uv.append(Vector2(along, float(k) / sides))
				uv2.append(Vector2(t, 0))
				if s < segments:
					var a := first + s * sides + k
					var b := first + s * sides + (k + 1) % sides
					index.append_array([a, b, a + sides, b, b + sides, a + sides])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
