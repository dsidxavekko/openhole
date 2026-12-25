class_name GhostMarker
extends Node3D
## How the ghost looks: a pale dashed ring over a faint disc with its name, so it
## never reads as a rival hole (those are dark pits with a solid coloured rim).

const TINT := Color(0.56, 0.68, 1.0)
const RING_ALPHA := 0.9
const DISC_ALPHA := 0.24
const DASHES := 14
## Seconds per turn of the dashed ring.
const SPIN := 6.0

var _ring_mat: StandardMaterial3D
var _disc_mat: StandardMaterial3D
var _ring: MeshInstance3D
var _shape: Node3D
var _label: Label3D


func _ready() -> void:
	_shape = Node3D.new()
	_shape.position.y = 0.3
	add_child(_shape)
	_disc_mat = _material(-2)
	_ring_mat = _material(-1)
	_shape.add_child(_instance(_annulus(0.0, 0.82, 1, 1.0, 40), _disc_mat))
	_ring = _instance(_annulus(0.82, 1.08, DASHES, 0.62, 4), _ring_mat)
	_shape.add_child(_ring)
	_label = Label3D.new()
	_label.text = tr("GHOST_LABEL")
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 52
	_label.outline_size = 10
	add_child(_label)


## Moves the ghost. `alpha` fades it where it would cover the player.
func place(x: float, z: float, radius: float, elapsed: float, alpha: float, named: bool) -> void:
	position = Vector3(x, 0, z)
	_shape.scale = Vector3(radius, 1.0, radius)
	_ring.rotation.y = elapsed * TAU / SPIN
	_ring_mat.albedo_color = Color(TINT, RING_ALPHA * alpha)
	_disc_mat.albedo_color = Color(TINT, DISC_ALPHA * alpha)
	_label.visible = named
	_label.position = Vector3(0, 1.0 + radius * 0.3, 0)
	_label.pixel_size = 0.006 * (1.0 + radius * 0.35)
	_label.modulate = Color(TINT.lightened(0.4), 0.85)
	_label.outline_modulate = Color(0.1, 0.2, 0.35, 0.6)


static func _material(priority: int) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Findable behind buildings, but under the player's own ring.
	mat.no_depth_test = true
	mat.render_priority = priority
	return mat


static func _instance(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


## Flat ring of `dashes` arcs, each filling `fill` of its share of the circle.
static func _annulus(inner: float, outer: float, dashes: int, fill: float, steps: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	for d in dashes:
		for s in steps:
			var a := TAU * (d + fill * s / steps) / dashes
			var b := TAU * (d + fill * (s + 1) / steps) / dashes
			var da := Vector3(cos(a), 0, sin(a))
			var db := Vector3(cos(b), 0, sin(b))
			verts.append_array([da * inner, da * outer, db * outer])
			if inner > 0.0:
				verts.append_array([da * inner, db * outer, db * inner])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
