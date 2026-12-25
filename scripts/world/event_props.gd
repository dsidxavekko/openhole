class_name EventProps
extends RefCounted
## Bodies of the event objects, built from simple meshes. Materials sit on the
## meshes (not material_override), which the see-through ghosting resets.

const GROUND_LAYER := 1
const EDIBLE_LAYER := 2

const GOLD := Color("ffc933")
const STEEL := Color("8d9bab")
const DARK := Color("33363d")
const RED := Color("ff4d4d")

## Robot lying on a road along Z: [name, size, offset from its middle, points].
const ROBOT := [
	["head", Vector3(3.0, 2.4, 3.0), Vector3(0.0, 0.0, -5.3), 90],
	["torso", Vector3(4.4, 2.2, 5.0), Vector3(0.0, 0.0, -1.0), 160],
	["arm", Vector3(1.4, 1.4, 4.6), Vector3(-3.1, 0.0, -1.2), 70],
	["arm", Vector3(1.4, 1.4, 4.6), Vector3(3.1, 0.0, -1.2), 70],
	["leg", Vector3(1.8, 1.6, 5.0), Vector3(-1.1, 0.0, 4.3), 90],
	["leg", Vector3(1.8, 1.6, 5.0), Vector3(1.1, 0.0, 4.3), 90],
]

var _materials := {}


func material(color: Color, glow := 0.0, metal := 0.0) -> StandardMaterial3D:
	var key := "%s|%.1f|%.1f" % [color.to_html(), glow, metal]
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.45
		m.metallic = metal
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = color
			m.emission_energy_multiplier = glow
		_materials[key] = m
	return _materials[key]


func _box(holder: Node3D, size: Vector3, at: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	_add(holder, mesh, at)


func _add(holder: Node3D, mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	holder.add_child(mi)
	return mi


## An Edible with a box collider and one holder for its meshes (so it shrinks as
## a whole while it sinks). "bonus" keeps it out of the city totals.
func _body(kind: String, size: Vector3, points: int) -> Edible:
	var e := Edible.new()
	e.kind = kind
	e.size = size
	e.extent = maxf(size.x, size.z)
	e.height = size.y
	e.fit_size = HoleRules.fit_size(e.extent, size.y)
	e.points = points
	e.mass = clampf(size.x * size.y * size.z * 25.0, 1.0, 4000.0)
	e.collision_layer = EDIBLE_LAYER
	e.collision_mask = GROUND_LAYER | EDIBLE_LAYER
	e.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	e.freeze = true
	e.set_meta("bonus", true)
	e.set_meta("event", true)
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	e.add_child(col)
	e.add_child(Node3D.new())
	return e


func _holder(e: Edible) -> Node3D:
	return e.get_child(e.get_child_count() - 1)


## Nose points to +Z.
func truck() -> Edible:
	var e := _body("goldtruck", Vector3(2.3, 2.6, 5.0), EventRules.TRUCK_POINTS)
	var h := _holder(e)
	var gold := material(GOLD, 0.2, 0.3)
	var deep := material(Color("e08a00"), 0.2, 0.3)
	var dark := material(DARK)
	_box(h, Vector3(2.3, 1.9, 3.3), Vector3(0, 0.35, -0.85), gold)
	_box(h, Vector3(2.2, 1.5, 1.4), Vector3(0, 0.0, 1.7), deep)
	# Stripes of bullion on the trailer roof: readable from the camera above.
	for z: float in [-1.9, -0.85, 0.2]:
		_box(h, Vector3(1.7, 0.16, 0.6), Vector3(0, 1.36, z), deep)
	_box(h, Vector3(2.24, 0.55, 0.8), Vector3(0, 0.35, 2.02), material(Color("bfe3f5"), 0.2))
	_box(h, Vector3(2.0, 0.35, 5.0), Vector3(0, -0.75, 0), dark)
	for z: float in [-1.7, -0.4, 1.6]:
		_box(h, Vector3(2.34, 0.8, 0.8), Vector3(0, -0.9, z), dark)
	return e


func meteorite() -> Edible:
	var e := _body("meteorite", Vector3(3.2, 2.4, 3.2), EventRules.METEOR_POINTS)
	var h := _holder(e)
	var rock := SphereMesh.new()
	rock.radius = 1.6
	rock.height = 2.4
	rock.radial_segments = 7
	rock.rings = 4
	rock.material = material(Color("5b3a4a"))
	_add(h, rock, Vector3.ZERO)
	var hot := material(Color("ff8a2a"), 2.0)
	for p: Vector3 in [Vector3(0.9, 0.5, 0.7), Vector3(-1.0, 0.2, 0.5), Vector3(0.1, 0.9, -0.6), Vector3(0.6, -0.1, -1.2)]:
		_box(h, Vector3(0.6, 0.45, 0.6), p, hot)
	return e


## One part of the giant robot, `i` indexes ROBOT.
func robot_part(i: int) -> Edible:
	var spec: Array = ROBOT[i]
	var size: Vector3 = spec[1]
	var e := _body("robot", size, spec[3])
	var h := _holder(e)
	var steel := material(STEEL, 0.0, 0.5)
	var dark := material(DARK)
	var red := material(RED, 1.6)
	match spec[0]:
		"head":
			_box(h, size * Vector3(0.9, 0.9, 0.9), Vector3.ZERO, steel)
			for x: float in [-0.65, 0.65]:
				_box(h, Vector3(0.7, 0.2, 0.55), Vector3(x, size.y * 0.47, 0.2), red)
			_box(h, Vector3(1.6, 0.16, 0.35), Vector3(0, size.y * 0.47, -0.7), dark)
		"torso":
			_box(h, size * Vector3(1.0, 0.9, 1.0), Vector3.ZERO, steel)
			_box(h, Vector3(2.4, 0.3, 2.2), Vector3(0, size.y * 0.47, -0.6), dark)
			_box(h, Vector3(1.0, 0.3, 1.0), Vector3(0, size.y * 0.55, -0.6), material(Color("4cc9f0"), 1.6))
		_:
			_box(h, size * Vector3(0.75, 0.8, 0.9), Vector3.ZERO, steel)
			# Joint in the middle, fist or foot at the far end.
			_box(h, Vector3(size.x, size.y * 0.95, 0.8), Vector3.ZERO, dark)
			_box(h, Vector3(size.x, size.y, 1.2), Vector3(0, 0, size.z * 0.5 - 0.6), red if spec[0] == "leg" else dark)
	return e
