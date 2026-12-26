class_name SkinMeshes
extends RefCounted
## Meshes of the living skins (see SkinLooks), all for a hole of radius 1.

## Tentacles of the Octopus skin; must match ARMS in kraken.gdshader.
const ARMS := 8
const ARM_SEGMENTS := 22
## The accretion disc of the Black hole skin reaches this far.
const DISC_OUTER := 1.38
const AROUND := 48


## The funnel into the well and the disc over the rim in one surface.
## UV = (distance from the middle, angle 0..1), UV2.x = 1 for the disc.
static func vortex() -> ArrayMesh:
	var verts := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var index := PackedInt32Array()
	_annulus(verts, uv, uv2, index, 0.0, 1.3, 10, 0.0)
	_annulus(verts, uv, uv2, index, 0.94, DISC_OUTER, 3, 1.0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _annulus(verts: PackedVector3Array, uv: PackedVector2Array, uv2: PackedVector2Array,
		index: PackedInt32Array, inner: float, outer: float, rings: int, part: float) -> void:
	var first := verts.size()
	for ring in rings + 1:
		var d := lerpf(inner, outer, float(ring) / rings)
		# One column more than needed, so the angle does not wrap inside a face.
		for k in AROUND + 1:
			var a := TAU * k / AROUND
			verts.append(Vector3(cos(a) * d, 0.0, sin(a) * d))
			uv.append(Vector2(d, float(k) / AROUND))
			uv2.append(Vector2(part, 0.0))
			if ring < rings and k < AROUND:
				var i := first + ring * (AROUND + 1) + k
				var j := i + AROUND + 1
				index.append_array([i, i + 1, j, i + 1, j + 1, j])
