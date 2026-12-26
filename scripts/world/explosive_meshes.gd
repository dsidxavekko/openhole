class_name ExplosiveMeshes
extends RefCounted
## Gas cylinders, fuel barrels and the petrol station, built from primitives:
## one vertex-coloured mesh per kind, so each is one draw call.

const GROUND_LAYER := 1
const EDIBLE_LAYER := 2

const WHITE := Color("eef1f4")
const RED := Color("d62828")
const DARK := Color("2b2d33")
const YELLOW := Color("ffc300")
const GLASS := Color("8ecae6")

## What the station breaks into: name -> [size, ground place of its centre].
## The boxes must not overlap, or physics would fling them apart.
const PARTS := {
	"roof_left": [Vector3(3.9, 0.7, 2.6), Vector3(-2.0, 3.55, 0.6)],
	"roof_right": [Vector3(3.9, 0.7, 2.6), Vector3(2.0, 3.55, 0.6)],
	"pump_left": [Vector3(1.0, 2.0, 0.8), Vector3(-1.8, 1.0, 2.6)],
	"pump_right": [Vector3(1.0, 2.0, 0.8), Vector3(1.8, 1.0, 2.6)],
	"shop_left": [Vector3(2.9, 2.6, 2.0), Vector3(-1.6, 1.3, -2.1)],
	"shop_right": [Vector3(2.9, 2.6, 2.0), Vector3(1.4, 1.3, -2.1)],
	"price": [Vector3(0.9, 4.2, 0.5), Vector3(3.5, 2.1, -2.3)],
}

var _box := BoxMesh.new()
var _cyl := CylinderMesh.new()
var _sphere := SphereMesh.new()


func _init() -> void:
	_box.size = Vector3.ONE
	_cyl.top_radius = 0.5
	_cyl.bottom_radius = 0.5
	_cyl.height = 1.0
	_cyl.radial_segments = 10
	_cyl.rings = 1
	_sphere.radius = 0.5
	_sphere.height = 1.0
	_sphere.radial_segments = 10
	_sphere.rings = 5


func _body(factory: EdibleFactory, kind: String, size: Vector3) -> Edible:
	var e := Edible.new()
	e.kind = kind
	e.size = size
	e.extent = maxf(size.x, size.z)
	e.height = size.y
	e.fit_size = HoleRules.fit_size(e.extent, size.y)
	e.points = HoleRules.points_for_size(size)
	e.mass = clampf(size.x * size.y * size.z * 25.0, 1.0, 4000.0)
	e.collision_layer = EDIBLE_LAYER
	e.collision_mask = GROUND_LAYER | EDIBLE_LAYER
	e.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	e.freeze = true
	# Extras outside the city's totals: records stay comparable.
	e.set_meta("bonus", true)
	var col := CollisionShape3D.new()
	col.shape = factory._box_shape(size)
	e.add_child(col)
	return e


## One charge of ExplosiveRules.Kind, standing on the ground at `at`.
func build(factory: EdibleFactory, kind: int, at: Vector3) -> Edible:
	var size: Vector3 = ExplosiveRules.SIZES[kind]
	var e := _body(factory, ExplosiveRules.NAMES[kind], size)
	var prims: Array = []
	match kind:
		ExplosiveRules.Kind.CYLINDER:
			var blue := Color("1d70b8")
			prims = [
				[_cyl, Vector3(0.62, 0.95, 0.62), Vector3(0, -0.2, 0), blue],
				[_sphere, Vector3(0.62, 0.45, 0.62), Vector3(0, 0.28, 0), blue],
				[_cyl, Vector3(0.64, 0.18, 0.64), Vector3(0, -0.05, 0), YELLOW],
				[_cyl, Vector3(0.2, 0.2, 0.2), Vector3(0, 0.56, 0), DARK],
				[_box, Vector3(0.36, 0.1, 0.1), Vector3(0, 0.65, 0), RED]]
		ExplosiveRules.Kind.BARREL:
			prims = [
				[_cyl, Vector3(0.9, 1.22, 0.9), Vector3.ZERO, RED],
				[_cyl, Vector3(0.95, 0.09, 0.95), Vector3(0, 0.38, 0), DARK],
				[_cyl, Vector3(0.95, 0.09, 0.95), Vector3(0, -0.38, 0), DARK],
				[_cyl, Vector3(0.93, 0.28, 0.93), Vector3.ZERO, YELLOW],
				[_cyl, Vector3(0.22, 0.08, 0.22), Vector3(0.2, 0.63, 0), DARK]]
		_:
			# Forecourt slab, pillars and every part, around the body centre.
			var down := Vector3(0, -size.y / 2.0, 0)
			prims = [
				[_box, Vector3(size.x, 0.08, size.z), Vector3(0, 0.04, 0) + down, Color("8d939c")],
				[_box, Vector3(0.35, 3.2, 0.35), Vector3(-3.3, 1.6, 0.6) + down, WHITE],
				[_box, Vector3(0.35, 3.2, 0.35), Vector3(3.3, 1.6, 0.6) + down, WHITE]]
			for part: String in PARTS:
				var centre: Vector3 = PARTS[part][1]
				for p in _part_prims(part):
					var moved: Array = p.duplicate()
					moved[2] += centre + down
					prims.append(moved)
	factory._joined(e, e.kind, Color.WHITE, prims)
	e.magnetic = kind != ExplosiveRules.Kind.STATION
	e.position = at + Vector3(0, size.y / 2.0, 0)
	if kind != ExplosiveRules.Kind.STATION:
		factory._make_cheap(e)
	return e


## Primitives of a station part around its own centre.
func _part_prims(part: String) -> Array:
	match part:
		"roof_left", "roof_right":
			var side := -1.0 if part == "roof_left" else 1.0
			return [
				[_box, Vector3(3.9, 0.3, 2.6), Vector3(0, -0.2, 0), RED],
				[_box, Vector3(3.9, 0.2, 2.6), Vector3(0, 0.05, 0), WHITE],
				# Half of the yellow fuel drop painted on the roof.
				[_cyl, Vector3(1.6, 0.05, 1.6), Vector3(-side * 1.7, 0.17, 0), YELLOW],
				[_cyl, Vector3(0.7, 0.05, 0.7), Vector3(-side * 1.7, 0.2, 0), RED]]
		"pump_left", "pump_right":
			return [
				[_box, Vector3(1.0, 0.2, 0.8), Vector3(0, -0.9, 0), DARK],
				[_box, Vector3(0.75, 1.7, 0.55), Vector3(0, 0.05, 0), YELLOW],
				[_box, Vector3(0.6, 0.45, 0.6), Vector3(0, 0.45, 0), DARK],
				[_box, Vector3(0.8, 0.18, 0.6), Vector3(0, 0.9, 0), RED],
				[_cyl, Vector3(0.12, 0.9, 0.12), Vector3(0.45, -0.15, 0), DARK]]
		"shop_left", "shop_right":
			return [
				[_box, Vector3(2.9, 2.35, 2.0), Vector3(0, -0.12, 0), WHITE],
				[_box, Vector3(2.9, 0.25, 2.0), Vector3(0, 1.18, 0), RED],
				[_box, Vector3(2.2, 1.2, 0.06), Vector3(0, -0.3, 1.0), GLASS]]
		_:
			return [
				[_box, Vector3(0.2, 2.6, 0.2), Vector3(0, -0.8, 0), DARK],
				[_box, Vector3(0.9, 1.7, 0.4), Vector3(0, 1.25, 0), RED],
				[_box, Vector3(0.7, 0.3, 0.46), Vector3(0, 1.6, 0), WHITE],
				[_box, Vector3(0.7, 0.3, 0.46), Vector3(0, 1.1, 0), YELLOW],
				[_box, Vector3(0.7, 0.3, 0.46), Vector3(0, 0.6, 0), WHITE]]


## The pieces of a wrecked station, where they stood in it. Together they are
## worth what the whole station was.
func parts(factory: EdibleFactory, station: Edible) -> Array[Edible]:
	var volumes := PackedFloat64Array()
	for part: String in PARTS:
		var s: Vector3 = PARTS[part][0]
		volumes.append(s.x * s.y * s.z)
	var shares := DebrisRules.split_points(station.points, volumes)
	var ground := station.position - Vector3(0, station.height / 2.0, 0)
	var out: Array[Edible] = []
	for part: String in PARTS:
		var size: Vector3 = PARTS[part][0]
		var e := _body(factory, "station_part", size)
		e.points = maxi(1, shares[out.size()])
		factory._joined(e, "station_" + part, Color.WHITE, _part_prims(part))
		var centre: Vector3 = PARTS[part][1]
		# Roof halves drop to just above the pumps, so nothing starts high up.
		centre.y = minf(centre.y, size.y / 2.0 + 2.05) if part.begins_with("roof") else centre.y
		e.position = ground + centre
		out.append(e)
	return out
