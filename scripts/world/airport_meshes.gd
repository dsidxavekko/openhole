class_name AirportMeshes
extends RefCounted
## Edibles of the Airport theme, built from code: aircraft, ground equipment and
## the parts of the terminal, tower and hangars. Each is one vertex-coloured
## mesh (one draw call), cached per kind and colour, sharing one material.

const KINDS := ["jet", "prop", "fuel_truck", "tractor", "cart", "stairs", "uld", "suitcase",
	"runway_light", "windsock", "airsign", "fuel_tank", "terminal", "terminal_roof",
	"tower_shaft", "tower_cab", "hangar_wall", "hangar_roof"]
const DARK := Color("2b2d33")
const TYRE := Color("17181c")
const GLASS := Color("5f9fc4")
const METAL := Color("9aa3ad")
const WHITE := Color("e9edf2")
const YELLOW := Color("f2b705")
const CONCRETE := Color("c9c6bd")

var _meshes := {}
var _mat: StandardMaterial3D
var _box := BoxMesh.new()
var _cyl := CylinderMesh.new()
var _cone := CylinderMesh.new()
var _ball := SphereMesh.new()
var _prism := PrismMesh.new()
var _parts: Array = []   # [mesh, scale, offset, colour, basis] of the mesh being built


func _init() -> void:
	_box.size = Vector3.ONE
	for c: CylinderMesh in [_cyl, _cone]:
		c.top_radius = 0.5
		c.bottom_radius = 0.5
		c.height = 1.0
		c.radial_segments = 10
		c.rings = 1
	_cone.top_radius = 0.12
	_ball.radius = 0.5
	_ball.height = 1.0
	_ball.radial_segments = 10
	_ball.rings = 5
	_prism.size = Vector3.ONE


func build(factory: EdibleFactory, spec: Dictionary) -> Edible:
	var size: Vector3 = spec.s
	var e := Edible.new()
	e.kind = spec.k
	e.extent = maxf(size.x, size.z)
	e.height = size.y
	e.size = size
	e.fit_size = HoleRules.fit_size(e.extent, size.y)
	e.points = AirportRules.points(spec.k, size)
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
	mi.mesh = mesh_of(factory, spec.k, size, spec.c)
	e.add_child(mi)
	if e.extent < 1.0:
		factory._make_cheap(e)
	return e


func mesh_of(factory: EdibleFactory, kind: String, size: Vector3, color: Color) -> ArrayMesh:
	var key := kind + color.to_html(false)
	if _meshes.has(key):
		return _meshes[key]
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.8
	_parts = []
	match kind:
		"jet": _jet(size, color)
		"prop": _plane(size, color)
		"fuel_truck": _fuel_truck(size, color)
		"tractor": _tractor(size)
		"cart": _cart(size, color)
		"stairs": _stairs(size)
		"uld": _uld(size, color)
		"suitcase": _suitcase(size, color)
		"runway_light": _runway_light(size)
		"windsock": _windsock(size, color)
		"airsign": _airsign(size)
		"fuel_tank": _fuel_tank(size)
		"terminal": _terminal(size)
		"terminal_roof": _terminal_roof(size)
		"tower_shaft": _tower_shaft(size)
		"tower_cab": _tower_cab(size)
		"hangar_wall": _hangar_wall(size, color)
		"hangar_roof": _hangar_roof(size, color)
	var mesh := factory._merge(_parts)
	mesh.surface_set_material(0, _mat)
	_meshes[key] = mesh
	return mesh


func _add(scale: Vector3, offset: Vector3, color: Color, turn := Basis.IDENTITY,
		shape: PrimitiveMesh = null) -> void:
	_parts.append([shape if shape != null else _box, scale, offset, color, turn])


## A round bar along Z, `d` wide and `l` long.
func _tube(d: float, l: float, offset: Vector3, color: Color, shape: PrimitiveMesh = null) -> void:
	_add(Vector3(d, l, d), offset, color, Basis(Vector3.RIGHT, PI / 2.0),
		shape if shape != null else _cyl)


func _wheel(d: float, w: float, offset: Vector3) -> void:
	_add(Vector3(d, w, d), offset, TYRE, Basis(Vector3.BACK, PI / 2.0), _cyl)


func _axles(s: Vector3, d: float, at: Array) -> void:
	for x: float in [-s.x / 2.0 + 0.14, s.x / 2.0 - 0.14]:
		for z: float in at:
			_wheel(d, 0.28, Vector3(x, -s.y / 2.0 + d / 2.0, z))


# --- Aircraft ----------------------------------------------------------------

func _jet(s: Vector3, c: Color) -> void:
	var y := -s.y / 2.0
	var axis := y + 2.05
	var d := 2.3
	_tube(d, 12.6, Vector3(0, axis, 0.1), WHITE)
	# Nose and the tapering tail cone.
	_add(Vector3(d, d, 4.4), Vector3(0, axis, 6.3), WHITE, Basis.IDENTITY, _ball)
	_add(Vector3(d, 3.2, d), Vector3(0, axis + 0.15, -7.0), WHITE, Basis(Vector3.RIGHT, -PI / 2.0), _cone)
	# Cockpit glass, window rows and the airline stripe.
	_add(Vector3(1.5, 0.45, 0.8), Vector3(0, axis + 0.62, 7.25), DARK, Basis(Vector3.RIGHT, 0.45))
	_add(Vector3(d + 0.04, 0.22, 11.6), Vector3(0, axis + 0.28, 0.2), DARK)
	_add(Vector3(d + 0.06, 0.34, 12.4), Vector3(0, axis - 0.2, 0.1), c)
	# Swept wings with coloured tips, engines under them.
	for side: float in [-1.0, 1.0]:
		var sweep := Basis(Vector3.UP, side * 0.36)
		_add(Vector3(7.6, 0.24, 2.4), Vector3(side * 4.0, axis - 0.55, -0.4), METAL.lightened(0.35), sweep)
		_add(Vector3(0.16, 1.0, 1.0), Vector3(side * 7.75, axis - 0.1, -1.85), c)
		_tube(1.25, 2.4, Vector3(side * 3.6, axis - 1.25, 0.9), c)
		_tube(0.95, 0.12, Vector3(side * 3.6, axis - 1.25, 2.14), DARK)
		_add(Vector3(3.6, 0.16, 1.3), Vector3(side * 2.0, axis + 0.35, -7.4), METAL.lightened(0.35), sweep)
	# Fin, leaning back.
	_add(Vector3(0.26, 3.2, 2.0), Vector3(0, axis + 1.9, -7.2), c, Basis(Vector3.RIGHT, -0.5))
	_add(Vector3(0.3, 0.5, 1.5), Vector3(0, axis + 2.4, -7.7), WHITE, Basis(Vector3.RIGHT, -0.5))
	# Undercarriage.
	for at: Vector3 in [Vector3(0, 0, 5.6), Vector3(-1.5, 0, -0.8), Vector3(1.5, 0, -0.8)]:
		_add(Vector3(0.18, 1.0, 0.18), Vector3(at.x, y + 0.75, at.z), METAL)
		_wheel(0.7, 0.45, Vector3(at.x, y + 0.35, at.z))


## A high-wing light aircraft with a propeller.
func _plane(s: Vector3, c: Color) -> void:
	var y := -s.y / 2.0
	var axis := y + 1.05
	_tube(1.1, 3.2, Vector3(0, axis, 0.6), WHITE)
	_add(Vector3(1.1, 2.6, 1.1), Vector3(0, axis + 0.05, -2.0), WHITE, Basis(Vector3.RIGHT, -PI / 2.0), _cone)
	_tube(1.14, 0.7, Vector3(0, axis, 2.4), c)
	_add(Vector3(1.0, 0.55, 1.2), Vector3(0, axis + 0.45, 0.9), GLASS)
	_add(Vector3(s.x, 0.16, 1.4), Vector3(0, axis + 0.82, 0.6), c)
	_add(Vector3(s.x * 0.72, 0.17, 1.42), Vector3(0, axis + 0.821, 0.6), WHITE)
	for x: float in [-1.6, 1.6]:
		_add(Vector3(0.08, 1.25, 0.12), Vector3(x * 0.72, axis + 0.25, 0.6), METAL, Basis(Vector3.BACK, -x * 0.5))
	_add(Vector3(3.0, 0.12, 0.8), Vector3(0, axis + 0.15, -2.8), c)
	_add(Vector3(0.14, 1.3, 0.85), Vector3(0, axis + 0.7, -2.75), c, Basis(Vector3.RIGHT, -0.4))
	_add(Vector3(0.18, 1.7, 0.08), Vector3(0, axis, 2.88), DARK, Basis(Vector3.BACK, 0.6))
	_add(Vector3(0.3, 0.3, 0.3), Vector3(0, axis, 2.9), METAL)
	for at: Vector3 in [Vector3(0, 0, 2.0), Vector3(-0.9, 0, 0.3), Vector3(0.9, 0, 0.3)]:
		_add(Vector3(0.1, 0.6, 0.1), Vector3(at.x * 0.8, y + 0.5, at.z), METAL)
		_wheel(0.45, 0.25, Vector3(at.x, y + 0.23, at.z))


# --- Ground equipment --------------------------------------------------------

func _fuel_truck(s: Vector3, c: Color) -> void:
	var y := -s.y / 2.0
	_axles(s, 0.8, [-2.2, -1.1, 2.1])
	_add(Vector3(s.x * 0.8, 0.3, s.z * 0.96), Vector3(0, y + 0.75, 0), DARK)
	_add(Vector3(s.x, 1.4, 1.5), Vector3(0, y + 1.6, s.z / 2.0 - 0.78), WHITE)
	_add(Vector3(s.x * 1.01, 0.5, 0.8), Vector3(0, y + 1.95, s.z / 2.0 - 0.4), GLASS)
	_tube(1.85, 4.0, Vector3(0, y + 1.65, -0.9), METAL.lightened(0.45))
	for z: float in [-2.2, -0.9, 0.4]:
		_tube(1.92, 0.3, Vector3(0, y + 1.65, z), c)


func _tractor(s: Vector3) -> void:
	var y := -s.y / 2.0
	_axles(s, 0.55, [-0.75, 0.75])
	_add(Vector3(s.x * 0.8, 0.5, s.z), Vector3(0, y + 0.55, 0), YELLOW)
	_add(Vector3(s.x * 0.8, 0.45, 0.8), Vector3(0, y + 1.0, 0.7), YELLOW.darkened(0.15))
	_add(Vector3(0.6, 0.45, 0.35), Vector3(0, y + 1.0, -0.6), DARK)
	for x: float in [-0.5, 0.5]:
		_add(Vector3(0.08, 0.75, 0.08), Vector3(x, y + 1.1, -0.2), DARK)
	_add(Vector3(1.15, 0.1, 0.8), Vector3(0, y + 1.45, -0.2), DARK)


func _cart(s: Vector3, c: Color) -> void:
	var y := -s.y / 2.0
	_axles(s, 0.4, [-0.75, 0.75])
	_add(Vector3(s.x * 0.85, 0.14, s.z * 0.95), Vector3(0, y + 0.47, 0), METAL)
	for z: float in [-s.z * 0.45, s.z * 0.45]:
		_add(Vector3(s.x * 0.85, 0.6, 0.08), Vector3(0, y + 0.84, z), METAL.darkened(0.25))
	# Heaped suitcases.
	_add(Vector3(0.9, 0.45, 0.75), Vector3(-0.1, y + 0.78, -0.45), c)
	_add(Vector3(0.85, 0.35, 0.7), Vector3(0.1, y + 0.73, 0.4), DARK.lightened(0.15))
	_add(Vector3(0.7, 0.3, 0.6), Vector3(0.05, y + 1.14, -0.35), YELLOW, Basis(Vector3.UP, 0.4))
	_add(Vector3(0.55, 0.32, 0.5), Vector3(-0.15, y + 1.06, 0.35), c.lightened(0.35), Basis(Vector3.UP, -0.3))


## Passenger stairs on wheels, climbing towards +Z.
func _stairs(s: Vector3) -> void:
	var y := -s.y / 2.0
	_axles(s, 0.55, [-1.2, 1.1])
	_add(Vector3(s.x * 0.85, 0.35, s.z), Vector3(0, y + 0.55, 0), WHITE)
	for i in 6:
		_add(Vector3(1.1, 0.14, 0.52), Vector3(0, y + 0.85 + i * 0.36, -1.45 + i * 0.5),
			METAL if i % 2 == 0 else METAL.darkened(0.2))
	for x: float in [-0.62, 0.62]:
		_add(Vector3(0.1, 0.45, 3.5), Vector3(x, y + 2.35, -0.2), Color("1d5fbf"), Basis(Vector3.RIGHT, -0.62))
	_add(Vector3(1.3, 0.14, 0.8), Vector3(0, y + 2.85, 1.45), METAL)
	_add(Vector3(0.2, 2.1, 0.2), Vector3(0, y + 1.75, 1.3), DARK)


func _uld(s: Vector3, c: Color) -> void:
	var y := -s.y / 2.0
	_add(Vector3(s.x, 0.12, s.z), Vector3(0, y + 0.06, 0), DARK)
	_add(Vector3(s.x * 0.94, s.y - 0.2, s.z * 0.94), Vector3(0, 0.02, 0), METAL.lightened(0.4))
	_add(Vector3(s.x * 0.7, s.y * 0.62, 0.05), Vector3(0, -0.05, s.z * 0.475), c)
	_add(Vector3(s.x * 0.96, 0.14, s.z * 0.96), Vector3(0, s.y / 2.0 - 0.07, 0), c.darkened(0.15))


func _suitcase(s: Vector3, c: Color) -> void:
	var y := -s.y / 2.0
	_add(Vector3(s.x, s.y * 0.75, s.z), Vector3(0, y + s.y * 0.375, 0), c)
	_add(Vector3(s.x * 1.02, 0.07, s.z * 1.04), Vector3(0, y + s.y * 0.4, 0), DARK)
	for x: float in [-0.1, 0.1]:
		_add(Vector3(0.04, s.y * 0.25, 0.05), Vector3(x, y + s.y * 0.87, 0), DARK)
	_add(Vector3(0.24, 0.05, 0.07), Vector3(0, s.y / 2.0 - 0.025, 0), DARK)


func _runway_light(s: Vector3) -> void:
	var y := -s.y / 2.0
	_add(Vector3(s.x, 0.08, s.z), Vector3(0, y + 0.04, 0), DARK, Basis.IDENTITY, _cyl)
	_add(Vector3(0.1, s.y * 0.55, 0.1), Vector3(0, y + s.y * 0.35, 0), YELLOW, Basis.IDENTITY, _cyl)
	_add(Vector3(0.24, 0.22, 0.24), Vector3(0, s.y / 2.0 - 0.11, 0), Color("ffe9a0"), Basis.IDENTITY, _ball)


func _windsock(s: Vector3, c: Color) -> void:
	var y := -s.y / 2.0
	var mouth := -s.z / 2.0 + 0.1
	_add(Vector3(0.14, s.y - 0.1, 0.14), Vector3(0, -0.05, mouth), METAL, Basis.IDENTITY, _cyl)
	# Four bands narrowing downwind.
	for i in 4:
		var d := 0.5 - i * 0.085
		_tube(d, 0.4, Vector3(0, y + s.y - 0.28 - i * 0.07, mouth + 0.25 + i * 0.38),
			c if i % 2 == 0 else WHITE)


func _airsign(s: Vector3) -> void:
	var y := -s.y / 2.0
	for z: float in [-s.z * 0.35, s.z * 0.35]:
		_add(Vector3(0.1, 0.5, 0.1), Vector3(0, y + 0.25, z), DARK)
	_add(Vector3(s.x * 0.7, 0.75, s.z), Vector3(0, y + 0.82, 0), YELLOW)
	for i in 3:
		_add(Vector3(s.x * 0.74, 0.45, 0.22), Vector3(0, y + 0.82, -0.5 + i * 0.5), DARK)


func _fuel_tank(s: Vector3) -> void:
	var y := -s.y / 2.0
	_add(Vector3(s.x, s.y - 0.6, s.z), Vector3(0, y + (s.y - 0.6) / 2.0, 0), WHITE, Basis.IDENTITY, _cyl)
	_add(Vector3(s.x * 1.02, 0.35, s.z * 1.02), Vector3(0, y + s.y * 0.35, 0), Color("d62828"), Basis.IDENTITY, _cyl)
	_add(Vector3(s.x * 0.9, 0.9, s.z * 0.9), Vector3(0, y + s.y - 0.65, 0), METAL, Basis.IDENTITY, _ball)
	_add(Vector3(0.5, 0.3, 0.5), Vector3(0, s.y / 2.0 - 0.15, 0), DARK)


# --- Buildings ---------------------------------------------------------------

## A hall with a glass front facing the apron (+X) and doors to the street.
func _terminal(s: Vector3) -> void:
	var y := -s.y / 2.0
	_add(Vector3(s.x - 0.3, s.y, s.z), Vector3.ZERO, CONCRETE.lightened(0.25))
	_add(Vector3(s.x, 0.5, s.z), Vector3(0, y + 0.25, 0), CONCRETE.darkened(0.3))
	for side: float in [-1.0, 1.0]:
		_add(Vector3(0.1, s.y * 0.55, s.z - 0.6), Vector3(side * (s.x / 2.0 - 0.1), 0.25, 0), GLASS)
		for i in 4:
			_add(Vector3(0.14, s.y * 0.6, 0.18), Vector3(side * (s.x / 2.0 - 0.1), 0.25, -s.z / 2.0 + 0.4 + i * (s.z - 0.8) / 3.0), WHITE)
		_add(Vector3(0.16, 1.4, 1.6), Vector3(side * (s.x / 2.0 - 0.09), y + 1.2, 0), DARK)


## Roof slab with a shallow vault and skylights.
func _terminal_roof(s: Vector3) -> void:
	var y := -s.y / 2.0
	_add(Vector3(s.x, 0.45, s.z), Vector3(0, y + 0.23, 0), WHITE)
	_add(Vector3(s.x * 0.86, s.y - 0.45, s.z), Vector3(0, y + 0.45 + (s.y - 0.45) / 2.0, 0),
		Color("7f9bb8"), Basis.IDENTITY, _prism)
	for z: float in [-s.z / 2.0 + 0.15, s.z / 2.0 - 0.15]:
		_add(Vector3(s.x * 0.9, 0.35, 0.3), Vector3(0, y + 0.6, z), WHITE)
	_add(Vector3(1.6, 0.35, 3.6), Vector3(0, s.y / 2.0 - 0.45, 0), GLASS)


func _tower_shaft(s: Vector3) -> void:
	var y := -s.y / 2.0
	_add(Vector3(s.x * 0.86, s.y, s.z * 0.86), Vector3.ZERO, CONCRETE, Basis.IDENTITY, _cyl)
	_add(Vector3(s.x, 0.4, s.z), Vector3(0, y + s.y - 0.2, 0), WHITE, Basis.IDENTITY, _cyl)
	for side: float in [-1.0, 1.0]:
		_add(Vector3(0.12, s.y * 0.45, 0.55), Vector3(side * s.x * 0.42, 0, 0), GLASS)
		_add(Vector3(0.55, s.y * 0.45, 0.12), Vector3(0, 0, side * s.z * 0.42), GLASS)


func _tower_cab(s: Vector3) -> void:
	var y := -s.y / 2.0
	_add(Vector3(s.x * 0.75, 0.6, s.z * 0.75), Vector3(0, y + 0.3, 0), WHITE, Basis.IDENTITY, _cyl)
	_add(Vector3(s.x * 0.96, 0.35, s.z * 0.96), Vector3(0, y + 0.75, 0), DARK, Basis.IDENTITY, _cyl)
	_add(Vector3(s.x * 0.88, 1.6, s.z * 0.88), Vector3(0, y + 1.7, 0), GLASS, Basis.IDENTITY, _cyl)
	_add(Vector3(s.x, 0.4, s.z), Vector3(0, y + 2.7, 0), WHITE, Basis.IDENTITY, _cyl)
	_add(Vector3(s.x * 0.45, 0.35, s.z * 0.45), Vector3(0, y + 3.05, 0), Color("d62828"), Basis.IDENTITY, _cyl)
	_add(Vector3(0.14, 1.0, 0.14), Vector3(0, y + 3.7, 0), METAL)
	_add(Vector3(1.5, 0.3, 0.35), Vector3(0, y + 3.55, 0), WHITE)


func _hangar_wall(s: Vector3, c: Color) -> void:
	var y := -s.y / 2.0
	_add(Vector3(s.x, s.y, s.z * 0.7), Vector3.ZERO, c)
	for i in 6:
		_add(Vector3(0.35, s.y, s.z), Vector3(-s.x / 2.0 + 0.2 + i * (s.x - 0.4) / 5.0, 0, 0), c.darkened(0.2))
	_add(Vector3(s.x, 0.4, s.z * 0.9), Vector3(0, y + 0.2, 0), DARK)


## A vault built of flat strips, along X.
func _hangar_roof(s: Vector3, c: Color) -> void:
	var y := -s.y / 2.0
	var steps := 7
	var half := s.z / 2.0
	var prev := Vector2(-half, y + 0.2)
	for i in range(1, steps + 1):
		var a := PI - PI * i / steps
		var next := Vector2(cos(a) * (half - 0.1), y + 0.2 + sin(a) * (s.y - 0.4))
		var mid := (prev + next) / 2.0
		var along := next - prev
		_add(Vector3(s.x, 0.22, along.length() + 0.12), Vector3(0, mid.y, mid.x),
			c.lightened(0.18) if i % 2 == 0 else c.lightened(0.05), Basis(Vector3.RIGHT, -atan2(along.y, along.x)))
		prev = next
	# Closed back gable and the sign band over the doors.
	for i in 4:
		var w := s.z * cos(asin(i / 4.4)) * 0.96
		_add(Vector3(0.3, (s.y - 0.4) / 4.4, w), Vector3(-s.x / 2.0 + 0.2, y + 0.2 + (i + 0.5) * (s.y - 0.4) / 4.4, 0), c.darkened(0.1))
	_add(Vector3(0.4, 0.7, s.z * 0.96), Vector3(s.x / 2.0 - 0.2, y + 0.45, 0), DARK)
	_add(Vector3(0.45, 0.35, s.z * 0.5), Vector3(s.x / 2.0 - 0.2, y + 0.45, 0), YELLOW)
