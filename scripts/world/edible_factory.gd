class_name EdibleFactory
extends RefCounted
## Builds Edible bodies from CityGen specs. Uses Kenney models when the kind has
## one (see ModelLibrary), otherwise simple shared primitives. Collider size,
## extent and points come from the real (scaled) model size.

const GROUND_LAYER := 1
const EDIBLE_LAYER := 2
const SMALL_VIS_RANGE := 70.0

## Night theme: dark primitive materials (no shader work).
var night := false
var library := ModelLibrary.shared()
var _palette: Dictionary = ThemePalettes.for_theme(0)
var _materials := {}
var _shapes := {}
var _train_meshes := {}
var _joined_meshes := {}
var _train_mat: StandardMaterial3D
var _box := BoxMesh.new()
var _cyl := CylinderMesh.new()
var _sphere := SphereMesh.new()
var _port := PortMeshes.new()
var _airport := AirportMeshes.new()


func _init() -> void:
	_box.size = Vector3.ONE
	_cyl.top_radius = 0.5
	_cyl.bottom_radius = 0.5
	_cyl.height = 1.0
	_cyl.radial_segments = 12
	_cyl.rings = 1
	_sphere.radius = 0.5
	_sphere.height = 1.0
	_sphere.radial_segments = 12
	_sphere.rings = 6


func set_theme(value: int) -> void:
	_palette = ThemePalettes.for_theme(value)


func material(color: Color) -> StandardMaterial3D:
	var key := color.to_html(false) + ("|n" if night else "")
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.13, 0.14, 0.2).lerp(color.darkened(0.5), 0.45) if night else color
		m.roughness = 0.85
		_materials[key] = m
	return _materials[key]


func _box_shape(size: Vector3) -> BoxShape3D:
	var key := "%.2f_%.2f_%.2f" % [size.x, size.y, size.z]
	if not _shapes.has(key):
		var s := BoxShape3D.new()
		s.size = size
		_shapes[key] = s
	return _shapes[key]


func _part(body: Node3D, mesh: Mesh, scale: Vector3, offset: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.scale = scale
	mi.position = offset
	mi.material_override = material(color)
	body.add_child(mi)


func build(spec: Dictionary) -> Edible:
	var kind: String = spec.k
	if PortMeshes.KINDS.has(kind):
		return _port.build(self, spec)
	if AirportMeshes.KINDS.has(kind):
		return _airport.build(self, spec)
	var s: Vector3 = spec.s
	var e := Edible.new()
	e.kind = kind
	e.magnetic = kind != "building" and kind != "house"

	var model_kind := kind
	if kind == "building" and s.y > 26.0:
		model_kind = "skyscraper"
	var size := s
	if library.has_kind(model_kind):
		size = _add_model(e, model_kind, kind, s, spec.p, spec.c)
	else:
		_add_primitive(e, kind, s, spec.c)

	e.extent = maxf(size.x, size.z)
	e.height = size.y
	e.size = size
	e.fit_size = HoleRules.fit_size(e.extent, size.y)
	e.points = HoleRules.points_for_size(size)
	e.mass = clampf(size.x * size.y * size.z * 25.0, 1.0, 4000.0)
	e.breakable = e.model_path != "" and DebrisRules.breakable_kind(kind, size)
	e.collision_layer = EDIBLE_LAYER
	e.collision_mask = GROUND_LAYER | EDIBLE_LAYER
	e.moving = spec.get("m", false)
	e.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC if e.moving else RigidBody3D.FREEZE_MODE_STATIC
	e.freeze = true
	e.position = spec.p + Vector3(0, size.y / 2.0, 0)
	e.rotation.y = spec.r
	var col := CollisionShape3D.new()
	col.shape = _box_shape(size)
	e.add_child(col)

	if e.extent < 1.0 and size.y < 2.5:
		_make_cheap(e)
	return e


## Model tint per kind: buildings and houses carry their palette colour in the
## spec, vehicles and people get a theme wash, everything else the prop wash.
## Color.WHITE means stock materials (no duplication at all).
func _tint(kind: String, c: Color, p: Vector3) -> Color:
	match kind:
		"building", "skyscraper", "house":
			return ThemePalettes.vary(c, _palette, p) if kind == "building" else c
		"car", "bus", "truck":
			return _palette.car_tint
		"person":
			return _palette.person_tint
		_:
			return _palette.prop_tint


## Adds the model under `e`, centred on the body origin. Returns the real size.
func _add_model(e: Edible, model_kind: String, kind: String, s: Vector3, p: Vector3, c: Color) -> Vector3:
	var tint := _tint(kind, c, p)
	# Buildings: pick by height fit instead of stretching one model to any size.
	var info := library.pick_fit(model_kind, p, s, tint) if kind == "building" \
		else library.pick(model_kind, p, tint)
	var a: AABB = info.aabb
	var rot90 := false
	var sc := Vector3.ONE
	if kind in ModelLibrary.FIT_HEIGHT:
		sc = Vector3.ONE * (s.y / a.size.y)
	else:
		var fit := ModelLibrary.fit_spec(a, s)
		rot90 = fit.rot90
		var k: float = fit.k
		sc = Vector3(k, k, k)
		if kind == "building":
			# pick_fit already chose a model close to the target height; the
			# clamp only limits the remaining stretch.
			sc.y = k * clampf(fit.f, ModelLibrary.BUILDING_STRETCH.x, ModelLibrary.BUILDING_STRETCH.y)

	# One mesh centred on the body origin (see MeshFlattener).
	var holder := MeshInstance3D.new()
	e.model_paint = PaintJobs.pick(info.path, p)
	holder.mesh = library.painted_mesh(info, e.model_paint)
	holder.rotation.y = PI / 2.0 if rot90 else 0.0
	holder.scale = sc
	e.add_child(holder)
	e.model_path = info.path
	e.model_basis = holder.transform.basis
	e.model_center = a.get_center()
	e.model_tint = tint

	var size := Vector3(a.size.x * sc.x, a.size.y * sc.y, a.size.z * sc.z)
	if rot90:
		size = Vector3(size.z, size.y, size.x)
	if kind == "person":
		# The bind pose has arms out; the collider should match the idle body.
		size.x = 0.55
		size.z = 0.55
	return size


func _make_cheap(n: Node) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			c.visibility_range_end = SMALL_VIS_RANGE
		_make_cheap(c)


## One vertex-coloured mesh per kind and colour (their sizes never vary).
func _joined(e: Edible, kind: String, c: Color, parts: Array) -> void:
	var key := kind + c.to_html()
	if not _joined_meshes.has(key):
		var mesh := _merge(parts)
		mesh.surface_set_material(0, _vertex_material())
		_joined_meshes[key] = mesh
	var mi := MeshInstance3D.new()
	mi.mesh = _joined_meshes[key]
	e.add_child(mi)


func _add_primitive(e: Edible, kind: String, s: Vector3, c: Color) -> void:
	match kind:
		"mailbox":
			_joined(e, kind, c, [
				[_cyl, Vector3(0.12, s.y * 0.7, 0.12), Vector3(0, -s.y * 0.15, 0), Color("495057")],
				[_box, Vector3(s.x, s.y * 0.3, s.z), Vector3(0, s.y * 0.35, 0), c]])
		"bike":
			var wheel := Basis(Vector3.BACK, PI / 2.0)
			_joined(e, kind, c, [
				[_cyl, Vector3(s.y * 0.6, 0.06, s.y * 0.6), Vector3(0, -s.y * 0.2, s.z * 0.3), Color("222222"), wheel],
				[_cyl, Vector3(s.y * 0.6, 0.06, s.y * 0.6), Vector3(0, -s.y * 0.2, -s.z * 0.3), Color("222222"), wheel],
				[_box, Vector3(0.08, 0.08, s.z * 0.7), Vector3(0, s.y * 0.1, 0), c]])
		_:
			# hydrant, trash and anything else round.
			_part(e, _cyl, s, Vector3.ZERO, c)


## A train car: the asset kits have none, so it is built from primitives merged
## into one vertex-coloured mesh per car type (one draw call each, one shared
## material). The nose points to +Z.
func build_train_car(car: String) -> Edible:
	var size := TrainRules.size_of(car)
	var e := Edible.new()
	e.kind = "train"
	e.extent = size.z
	e.height = size.y
	e.size = size
	e.fit_size = HoleRules.fit_size(e.extent, size.y)
	e.points = TrainRules.points(size)
	e.mass = clampf(size.x * size.y * size.z * 25.0, 1.0, 4000.0)
	e.collision_layer = EDIBLE_LAYER
	e.collision_mask = GROUND_LAYER | EDIBLE_LAYER
	e.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	e.freeze = true
	var col := CollisionShape3D.new()
	col.shape = _box_shape(size)
	e.add_child(col)
	# One holder, so the car shrinks as a whole while it sinks.
	var mi := MeshInstance3D.new()
	mi.mesh = _train_mesh(car)
	e.add_child(mi)
	return e


func _vertex_material() -> StandardMaterial3D:
	if _train_mat == null:
		_train_mat = StandardMaterial3D.new()
		_train_mat.vertex_color_use_as_albedo = true
		_train_mat.vertex_color_is_srgb = true
		_train_mat.roughness = 0.7
	return _train_mat


func _train_mesh(car: String) -> ArrayMesh:
	if _train_meshes.has(car):
		return _train_meshes[car]
	var size := TrainRules.size_of(car)
	var w := size.x
	var h := size.y
	var l := size.z
	var y := -h / 2.0
	var parts: Array = []   # [mesh, scale, offset, colour, basis]
	var dark := Color("2b2d33")
	var glass := Color("bfe3f5")
	# Underframe and two bogies of wheels.
	parts.append([_box, Vector3(w * 0.9, 0.35, l), Vector3(0, y + 0.75, 0), dark])
	var axle := Basis(Vector3.BACK, PI / 2.0)
	for z in [-l / 2.0 + 0.8, -l / 2.0 + 1.9, l / 2.0 - 1.9, l / 2.0 - 0.8]:
		parts.append([_cyl, Vector3(0.9, w * 0.86, 0.9), Vector3(0, y + 0.45, z), Color("17181c"), axle])
	match car:
		"loco":
			var red := Color("c1352b")
			# Long hood in front, tall cab at the back.
			parts.append([_box, Vector3(w * 0.82, 1.7, l * 0.58), Vector3(0, y + 1.75, l * 0.19), red])
			parts.append([_box, Vector3(w, 2.6, l * 0.34), Vector3(0, y + 2.2, -l * 0.29), red])
			parts.append([_box, Vector3(w * 1.02, 0.6, l * 0.28), Vector3(0, y + 2.75, -l * 0.29), glass])
			parts.append([_box, Vector3(w * 1.04, 0.2, l * 0.37), Vector3(0, y + 3.5, -l * 0.29), dark])
			parts.append([_box, Vector3(w * 0.84, 0.25, l * 0.6), Vector3(0, y + 1.3, l * 0.19), Color("f4d35e")])
			parts.append([_cyl, Vector3(0.6, 0.9, 0.6), Vector3(0, y + 3.0, l * 0.3), dark])
			parts.append([_box, Vector3(w * 0.5, 0.3, 0.2), Vector3(0, y + 2.1, l * 0.49), Color("fff3b0")])
			parts.append([_box, Vector3(w, 0.5, 0.3), Vector3(0, y + 0.7, l / 2.0 - 0.15), Color("f4d35e")])
		"passenger":
			parts.append([_box, Vector3(w, 1.9, l), Vector3(0, y + 1.85, 0), Color("2f6690")])
			for i in 4:
				parts.append([_box, Vector3(w * 1.02, 0.65, l * 0.16), Vector3(0, y + 2.15, -l * 0.33 + i * l * 0.22), glass])
			parts.append([_box, Vector3(w * 1.01, 0.18, l * 1.0), Vector3(0, y + 1.45, 0), Color("f2e9e4")])
			parts.append([_box, Vector3(w * 0.86, 0.2, l * 0.96), Vector3(0, y + 2.9, 0), Color("c9ced6")])
		"box":
			parts.append([_box, Vector3(w, 2.0, l * 0.96), Vector3(0, y + 1.9, 0), Color("9c5b34")])
			# Sliding doors and ribs.
			parts.append([_box, Vector3(w * 1.02, 1.7, l * 0.3), Vector3(0, y + 1.8, 0), Color("7a4326")])
			for z in [-l * 0.32, l * 0.32]:
				parts.append([_box, Vector3(w * 1.03, 2.0, 0.16), Vector3(0, y + 1.9, z), Color("6b3a22")])
			parts.append([_box, Vector3(w * 0.9, 0.18, l), Vector3(0, y + 2.95, 0), Color("6c6f75")])
		"tank":
			var along := Basis(Vector3.RIGHT, PI / 2.0)
			parts.append([_cyl, Vector3(w * 0.96, l * 0.92, 2.1), Vector3(0, y + 1.95, 0), Color("d8d8d2"), along])
			for z in [-l * 0.25, l * 0.25]:
				parts.append([_cyl, Vector3(w, 0.3, 2.16), Vector3(0, y + 1.95, z), Color("3a3d44"), along])
			parts.append([_cyl, Vector3(0.9, 0.4, 0.9), Vector3(0, y + 2.95, 0), Color("e76f51")])
	var mesh := _merge(parts)
	mesh.surface_set_material(0, _vertex_material())
	_train_meshes[car] = mesh
	return mesh


## Bakes primitive parts into one surface. A part's basis turns the unit mesh
## after it has been scaled.
func _merge(parts: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for part in parts:
		var src: Array = (part[0] as PrimitiveMesh).get_mesh_arrays()
		var turn: Basis = part[4] if part.size() > 4 else Basis.IDENTITY
		var shape: Basis = turn * Basis.from_scale(part[1])
		var normal_basis := shape.inverse().transposed()
		var first := verts.size()
		for v: Vector3 in src[Mesh.ARRAY_VERTEX]:
			verts.append(shape * v + part[2])
			colors.append(part[3])
		for n: Vector3 in src[Mesh.ARRAY_NORMAL]:
			normals.append((normal_basis * n).normalized())
		for i: int in src[Mesh.ARRAY_INDEX]:
			indices.append(first + i)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
