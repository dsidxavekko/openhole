class_name PortRules
extends RefCounted
## Pure rules of the Port theme. The city layout is generated as usual, then the
## block interiors are swapped for container yards, warehouses and cranes, and
## everything east of the quay (the last north-south road) becomes water with
## moored ships. Holes move over the water like anywhere else: it is only paint
## on the one flat ground.

## GameState.MapTheme.PORT (kept as int so core stays autoload-free).
const THEME := 6

const SIZES := {
	"container": Vector3(2.3, 2.4, 4.9),
	"crane_leg": Vector3(1.0, 9.0, 3.0),
	"crane_beam": Vector3(1.4, 1.2, 11.0),
	"barrel": Vector3(0.75, 1.05, 0.75),
	"forklift": Vector3(1.4, 2.3, 2.8),
	"truck": Vector3(2.5, 3.0, 6.0),
}
## Hull variants of kind "ship" (spec key "v"), bow to +Z.
const SHIPS := {
	"tug": Vector3(3.6, 3.8, 6.4),
	"barge": Vector3(4.6, 2.4, 8.5),
	"freighter": Vector3(5.0, 4.6, 12.0),
}
const CONTAINER_COLORS := [Color("c0392b"), Color("2471a3"), Color("1e8449"), Color("d68910"),
	Color("7d3c98"), Color("aab2bd"), Color("d35400"), Color("117a65")]
## Ships lie this far from the quay wall (to their centre line).
const BERTH := 3.4
## Cars turn back into the city this far before the water.
const TURN_MARGIN := 3.6


## The quay wall: everything with a larger x is water.
static func water_x(blocks: int) -> float:
	return CityGen.map_extent(blocks) / 2.0 - CityGen.ROAD


static func half_width_x(spec: Dictionary) -> float:
	return (absf(cos(spec.r)) * spec.s.x + absf(sin(spec.r)) * spec.s.z) / 2.0


static func _in_block(p: Vector3, half: float) -> bool:
	var lx := fposmod(p.x + half - CityGen.ROAD, CityGen.PITCH)
	var lz := fposmod(p.z + half - CityGen.ROAD, CityGen.PITCH)
	var lo := CityGen.SIDEWALK
	var hi := CityGen.BLOCK - CityGen.SIDEWALK
	return lx > lo and lx < hi and lz > lo and lz < hi


## `specs` is the plain city layout for the same seed. The result has its own
## rng stream, so the city's is left untouched.
static func apply_layout(specs: Array, seed_value: int, blocks: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 0x506f7274
	var half := CityGen.map_extent(blocks) / 2.0
	var edge := water_x(blocks)
	# Port things come first: whatever of the old street clutter overlaps them
	# is dropped when the match is built.
	var out: Array = []
	_quay(out, rng, blocks, half, edge)
	for bi in blocks:
		for bj in blocks:
			var ox := -half + CityGen.ROAD + bi * CityGen.PITCH + CityGen.SIDEWALK
			var oz := -half + CityGen.ROAD + bj * CityGen.PITCH + CityGen.SIDEWALK
			var roll := rng.randf()
			if roll < 0.5:
				_yard(out, rng, ox, oz)
			elif roll < 0.8:
				_warehouses(out, rng, ox, oz)
			else:
				_gantry(out, rng, ox, oz)
	for spec in specs:
		if _in_block(spec.p, half) or spec.p.x + half_width_x(spec) > edge - 0.3:
			continue
		out.append(_dockside(spec, rng))
	return out


## Street clutter of a city turned into that of a dock.
static func _dockside(spec: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var kind: String = spec.k
	if kind == "bus":
		kind = "truck"
	elif kind in ["tree", "bush", "rock", "flower", "pot", "bike", "bench", "mailbox"]:
		kind = "barrel" if rng.randf() < 0.55 else "crate"
	elif kind == "car" and not spec.get("m", false) and rng.randf() < 0.3:
		kind = "forklift"
	else:
		return spec
	var out := spec.duplicate()
	out.k = kind
	out.s = SIZES[kind] if SIZES.has(kind) else CityGen.SIZES[kind]
	return out


static func _put(out: Array, kind: String, x: float, z: float, yaw: float, color := Color.WHITE,
		y := 0.0) -> Dictionary:
	var size: Vector3 = SIZES[kind] if SIZES.has(kind) else CityGen.SIZES[kind]
	CityGen._add(out, kind, x, z, yaw, size, color)
	out[-1].p.y = y
	return out[-1]


## Containers along X, `levels` high; each one rests on the one below.
static func _stack(out: Array, rng: RandomNumberGenerator, x: float, z: float, levels: int) -> void:
	var height: float = SIZES.container.y
	for level in levels:
		var color: Color = CONTAINER_COLORS[rng.randi() % CONTAINER_COLORS.size()]
		var spec := _put(out, "container", x, z, PI / 2.0, color, level * height)
		spec["base"] = true
		if level > 0:
			spec["on"] = [out[-2].p]


static func _levels(rng: RandomNumberGenerator) -> int:
	var roll := rng.randf()
	return 1 if roll < 0.35 else (2 if roll < 0.72 else 3)


## A few small things in a tight group: `n` across, two deep.
static func _cluster(out: Array, rng: RandomNumberGenerator, x: float, z: float, n: int) -> void:
	var kind := "barrel" if rng.randf() < 0.55 else "crate"
	for i in n:
		for j in 2:
			if rng.randf() < 0.85:
				_put(out, kind, x + i * 1.0, z + j * 1.0, 0.0)


static func _yard(out: Array, rng: RandomNumberGenerator, ox: float, oz: float) -> void:
	# Two double rows and a single one, with aisles between them.
	for z: float in [1.5, 4.2, 11.8, 19.5, 22.2]:
		for i in 4:
			if rng.randf() < 0.82:
				_stack(out, rng, ox + 2.8 + i * 6.0, oz + z, _levels(rng))
	for z: float in [7.4, 15.0]:
		for i in 3:
			if rng.randf() < 0.7:
				_cluster(out, rng, ox + 2.0 + i * 8.0, oz + z, 2)
		if rng.randf() < 0.7:
			_put(out, "forklift", ox + 7.5 + rng.randf() * 8.0, oz + z + 0.5, PI / 2.0)
	for i in 4:
		_put(out, "person", ox + rng.randf_range(1.0, 23.0), oz + rng.randf_range(8.8, 9.6),
			rng.randf() * TAU)


## Two long sheds (low breakable buildings), goods in front of them.
static func _warehouses(out: Array, rng: RandomNumberGenerator, ox: float, oz: float) -> void:
	for at: Vector2 in [Vector2(6.0, 6.0), Vector2(18.0, 18.0)]:
		var w := rng.randf_range(10.0, 11.5)
		var size := Vector3(w, rng.randf_range(7.0, 10.0), w * rng.randf_range(0.8, 1.0))
		CityGen._add(out, "building", ox + at.x, oz + at.y, 0.0, size,
			ThemePalettes.PORT.building[rng.randi() % ThemePalettes.PORT.building.size()])
	for at: Vector2 in [Vector2(18.0, 6.0), Vector2(6.0, 18.0)]:
		for i in 3:
			if rng.randf() < 0.7:
				_stack(out, rng, ox + at.x, oz + at.y - 3.2 + i * 3.0, mini(_levels(rng), 2))
		_cluster(out, rng, ox + at.x - 3.0, oz + at.y + 5.0, 4)
	_put(out, "forklift", ox + 11.5, oz + 12.0, rng.randf() * TAU)
	for i in 6:
		_put(out, "person", ox + 1.0 + i * 4.0, oz + 11.0 + rng.randf() * 2.0, rng.randf() * TAU)


## Two legs and a beam across them; the beam falls when either leg goes.
static func _crane(out: Array, leg_a: Vector2, leg_b: Vector2, beam: Vector2) -> void:
	var legs: Array = []
	for at: Vector2 in [leg_a, leg_b]:
		# Legs are wide along Z and the beam runs along X.
		var spec := _put(out, "crane_leg", at.x, at.y, 0.0, Color("e8a317"))
		spec["base"] = true
		legs.append(spec.p)
	var top := _put(out, "crane_beam", beam.x, beam.y, PI / 2.0, Color("e8a317"), SIZES.crane_leg.y)
	top["on"] = legs


static func _gantry(out: Array, rng: RandomNumberGenerator, ox: float, oz: float) -> void:
	_crane(out, Vector2(ox + 7.0, oz + 12.0), Vector2(ox + 16.6, oz + 12.0), Vector2(ox + 11.8, oz + 12.0))
	# Cargo under the beam and in rows on both sides of it.
	for z: float in [3.0, 8.0, 12.0, 16.0, 21.0]:
		for i in 2:
			if rng.randf() < 0.75:
				var x := ox + (11.8 if z == 12.0 else 5.0 + i * 13.0)
				if z != 12.0 or i == 0:
					_stack(out, rng, x, oz + z, mini(_levels(rng), 2))
	for i in 5:
		_cluster(out, rng, ox + rng.randf_range(0.5, 20.0), oz + (5.0 if i % 2 == 0 else 18.0), 2)
	_put(out, "forklift", ox + 12.0, oz + 6.0, rng.randf() * TAU)


## Quay cranes on every other block of the last column, ships all along the wall.
static func _quay(out: Array, rng: RandomNumberGenerator, blocks: int, half: float, edge: float) -> void:
	for bj in blocks:
		var z := -half + CityGen.ROAD + bj * CityGen.PITCH + CityGen.BLOCK / 2.0
		if bj % 2 == 0:
			_crane(out, Vector2(edge - 7.6, z), Vector2(edge - 1.6, z), Vector2(edge - 3.8, z))
		var names: Array = SHIPS.keys()
		var variant: String = names[rng.randi() % names.size()]
		var sz: Vector3 = SHIPS[variant]
		CityGen._add(out, "ship", edge + BERTH, z + rng.randf_range(-3.0, 3.0),
			0.0 if rng.randf() < 0.5 else PI, sz, CONTAINER_COLORS[rng.randi() % CONTAINER_COLORS.size()])
		out[-1]["v"] = variant
		# A smaller boat between the berths, in front of the cross street.
		if bj < blocks - 1 and rng.randf() < 0.6:
			CityGen._add(out, "ship", edge + BERTH, z + CityGen.PITCH / 2.0, 0.0, SHIPS.tug,
				CONTAINER_COLORS[rng.randi() % CONTAINER_COLORS.size()])
			out[-1]["v"] = "tug"
