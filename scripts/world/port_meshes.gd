class_name PortMeshes
extends RefCounted
## Edibles of the Port theme that the asset kits have no model for: containers,
## crane parts, barrels, forklifts and ships. Each is one vertex-coloured mesh
## (one draw call), cached per shape and colour, sharing one material.

const KINDS := ["container", "crane_leg", "crane_beam", "barrel", "forklift", "ship"]
const DARK := Color("2b2d33")
const GLASS := Color("bfe3f5")

var _meshes := {}
var _mat: StandardMaterial3D
var _box := BoxMesh.new()
var _cyl := CylinderMesh.new()
var _prism := PrismMesh.new()


func _init() -> void:
	_box.size = Vector3.ONE
	_cyl.top_radius = 0.5
	_cyl.bottom_radius = 0.5
	_cyl.height = 1.0
	_cyl.radial_segments = 10
	_cyl.rings = 1
	_prism.size = Vector3.ONE


func build(factory: EdibleFactory, spec: Dictionary) -> Edible:
	var size: Vector3 = spec.s
	var e := Edible.new()
	e.kind = spec.k
	e.extent = maxf(size.x, size.z)
	e.height = size.y
	e.size = size
	e.fit_size = HoleRules.fit_size(e.extent, size.y)
	e.points = HoleRules.points_for_size(size)
	e.mass = clampf(size.x * size.y * size.z * 25.0, 1.0, 4000.0)
	e.collision_layer = EdibleFactory.EDIBLE_LAYER
	e.collision_mask = EdibleFactory.GROUND_LAYER | EdibleFactory.EDIBLE_LAYER
	e.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	e.freeze = true
	e.position = spec.p + Vector3(0, size.y / 2.0, 0)
	e.rotation.y = spec.r
	var col := CollisionShape3D.new()
	col.shape = factory._box_shape(size)
	e.add_child(col)
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(factory, spec)
	e.add_child(mi)
	if e.extent < 1.0:
		factory._make_cheap(e)
	return e


func _mesh(factory: EdibleFactory, spec: Dictionary) -> ArrayMesh:
	var key := "%s|%s|%s" % [spec.k, spec.get("v", ""), (spec.c as Color).to_html(false)]
	if _meshes.has(key):
		return _meshes[key]
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.85
	var parts: Array = []   # [mesh, scale, offset, colour, basis]
	var size: Vector3 = spec.s
	match spec.k:
		"container": _container(parts, size, spec.c)
		"crane_leg": _crane_leg(parts, size, spec.c)
		"crane_beam": _crane_beam(parts, size, spec.c)
		"barrel": _barrel(parts, size)
		"forklift": _forklift(parts, size)
		"ship": _ship(parts, size, spec.v, spec.c)
	var mesh := factory._merge(parts)
	mesh.surface_set_material(0, _mat)
	_meshes[key] = mesh
	return mesh


func _add(parts: Array, scale: Vector3, offset: Vector3, color: Color) -> void:
	parts.append([_box, scale, offset, color])


func _container(parts: Array, s: Vector3, c: Color) -> void:
	_add(parts, s * Vector3(0.96, 0.96, 0.99), Vector3.ZERO, c)
	# Corrugation ribs, corner posts and the two door leaves.
	for i in 5:
		_add(parts, Vector3(s.x, s.y * 0.82, 0.22), Vector3(0, 0, -s.z * 0.34 + i * s.z * 0.17), c.darkened(0.18))
	for z: float in [-s.z / 2.0 + 0.08, s.z / 2.0 - 0.08]:
		_add(parts, Vector3(s.x, s.y, 0.16), Vector3(0, 0, z), c.darkened(0.35))
	for x: float in [-s.x * 0.22, s.x * 0.22]:
		_add(parts, Vector3(0.07, s.y * 0.86, 0.06), Vector3(x, 0, s.z / 2.0), Color("d9d9d9"))


func _crane_leg(parts: Array, s: Vector3, c: Color) -> void:
	for z: float in [-s.z / 2.0 + 0.25, s.z / 2.0 - 0.25]:
		_add(parts, Vector3(0.5, s.y, 0.45), Vector3(0, 0, z), c)
	for y: float in [-s.y * 0.2, s.y * 0.22, s.y / 2.0 - 0.2]:
		_add(parts, Vector3(0.35, 0.3, s.z), Vector3(0, y, 0), c.darkened(0.25))
	_add(parts, Vector3(s.x, 0.5, s.z), Vector3(0, -s.y / 2.0 + 0.25, 0), DARK)


func _crane_beam(parts: Array, s: Vector3, c: Color) -> void:
	# A solid box girder with warning bands, so it never reads as road paint.
	_add(parts, Vector3(s.x * 0.8, s.y * 0.7, s.z), Vector3.ZERO, c)
	for i in 6:
		_add(parts, Vector3(s.x * 0.84, s.y * 0.74, 0.45), Vector3(0, 0, -s.z / 2.0 + 0.9 + i * (s.z - 1.8) / 5.0), DARK)
	# Trolley with its hoist and the operator's cab.
	_add(parts, Vector3(s.x * 1.05, 0.55, 1.3), Vector3(0, s.y * 0.2, s.z * 0.2), DARK)
	_add(parts, Vector3(0.9, 0.7, 0.9), Vector3(0, -s.y * 0.25, s.z * 0.2), GLASS)
	_add(parts, Vector3(0.5, 0.35, 0.5), Vector3(0, s.y * 0.4, -s.z / 2.0 + 0.3), Color("c0392b"))


func _barrel(parts: Array, s: Vector3) -> void:
	parts.append([_cyl, s, Vector3.ZERO, Color("2e5f9e")])
	for y: float in [-s.y * 0.22, s.y * 0.22]:
		parts.append([_cyl, Vector3(s.x * 1.07, 0.08, s.z * 1.07), Vector3(0, y, 0), DARK])
	parts.append([_cyl, Vector3(s.x * 0.8, 0.06, s.z * 0.8), Vector3(0, s.y / 2.0, 0), Color("8a9199")])


func _forklift(parts: Array, s: Vector3) -> void:
	var y := -s.y / 2.0
	var yellow := Color("f2b705")
	var axle := Basis(Vector3.BACK, PI / 2.0)
	for x: float in [-s.x / 2.0 + 0.15, s.x / 2.0 - 0.15]:
		for z: float in [-s.z * 0.34, s.z * 0.12]:
			parts.append([_cyl, Vector3(0.6, 0.3, 0.6), Vector3(x, y + 0.3, z), Color("17181c"), axle])
	_add(parts, Vector3(s.x * 0.9, 0.7, s.z * 0.6), Vector3(0, y + 0.75, -s.z * 0.15), yellow)
	_add(parts, Vector3(s.x * 0.9, 0.45, 0.5), Vector3(0, y + 1.25, -s.z * 0.38), yellow.darkened(0.2))
	for x: float in [-s.x * 0.36, s.x * 0.36]:
		_add(parts, Vector3(0.09, 1.0, 0.09), Vector3(x, y + 1.6, -s.z * 0.28), DARK)
		_add(parts, Vector3(0.09, 1.0, 0.09), Vector3(x, y + 1.6, s.z * 0.08), DARK)
		_add(parts, Vector3(0.14, s.y, 0.16), Vector3(x, 0, s.z * 0.19), DARK)
		_add(parts, Vector3(0.18, 0.1, s.z * 0.3), Vector3(x * 0.8, y + 0.2, s.z * 0.35), Color("9aa0a6"))
	_add(parts, Vector3(s.x * 0.82, 0.1, s.z * 0.45), Vector3(0, y + 2.1, -s.z * 0.1), DARK)


## Hull with a pointed bow; `s` is the whole ship including what stands on deck.
func _ship(parts: Array, s: Vector3, variant: String, c: Color) -> void:
	var y := -s.y / 2.0
	var w := s.x
	var l := s.z
	var deck := 1.5 if variant != "barge" else 1.2
	var bow := l * (0.22 if variant != "barge" else 0.1)
	var body := l - bow
	var hull := Color("34495e") if variant != "tug" else c
	var tip := Basis(Vector3.RIGHT, PI / 2.0)
	for layer in [[0.25, 0.5, Color("8e2f25")], [(deck + 0.5) / 2.0, deck - 0.5, hull],
			[deck + 0.08, 0.16, Color("cfd4da")]]:
		_add(parts, Vector3(w, layer[1], body), Vector3(0, y + layer[0], -bow / 2.0), layer[2])
		parts.append([_prism, Vector3(w, bow, layer[1]), Vector3(0, y + layer[0], body / 2.0), layer[2], tip])
	var top := y + deck + 0.16
	var white := Color("eef1f4")
	match variant:
		"tug":
			_add(parts, Vector3(w * 0.66, 1.2, l * 0.34), Vector3(0, top + 0.6, l * 0.02), white)
			_add(parts, Vector3(w * 0.68, 0.45, l * 0.2), Vector3(0, top + 1.45, l * 0.07), GLASS)
			_add(parts, Vector3(w * 0.7, 0.14, l * 0.24), Vector3(0, top + 1.75, l * 0.07), DARK)
			parts.append([_cyl, Vector3(0.8, 1.9, 0.8), Vector3(0, top + 0.95, -l * 0.24), Color("c0392b")])
			parts.append([_cyl, Vector3(0.86, 0.3, 0.86), Vector3(0, top + 1.9, -l * 0.24), DARK])
		"barge":
			var colors := PortRules.CONTAINER_COLORS
			for i in 3:
				for x: float in [-w * 0.23, w * 0.23]:
					_add(parts, Vector3(w * 0.4, 0.95, l * 0.2), Vector3(x, top + 0.47, -l * 0.3 + i * l * 0.25),
						colors[(i * 2 + (1 if x > 0.0 else 0)) % colors.size()])
		"freighter":
			# Bridge at the stern, containers along the deck.
			_add(parts, Vector3(w * 0.86, 2.0, l * 0.14), Vector3(0, top + 1.0, -l * 0.38), white)
			_add(parts, Vector3(w, 0.5, l * 0.1), Vector3(0, top + 2.2, -l * 0.38), GLASS)
			_add(parts, Vector3(w * 0.9, 0.16, l * 0.13), Vector3(0, top + 2.52, -l * 0.38), white)
			parts.append([_cyl, Vector3(0.7, 1.2, 0.7), Vector3(0, top + 2.9, -l * 0.43), c])
			var colors := PortRules.CONTAINER_COLORS
			for i in 3:
				for j in 2:
					var x := -w * 0.22 + j * w * 0.44
					var h := 1.6 if (i + j) % 3 == 0 else 0.85
					_add(parts, Vector3(w * 0.4, h, l * 0.15), Vector3(x, top + h / 2.0, -l * 0.19 + i * l * 0.165),
						colors[(i * 3 + j * 5 + 1) % colors.size()])
