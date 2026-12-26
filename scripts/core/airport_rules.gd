class_name AirportRules
extends RefCounted
## Pure rules of the Airport theme. The city layout is generated as usual, then
## everything east of a perimeter road becomes an airfield: terminal, tower and
## hangars, an apron with parked aircraft, a taxiway and a runway along Z.

## GameState.MapTheme.AIRPORT (kept as int so core stays autoload-free).
const THEME := 7

const SIZES := {
	# Aircraft: span, height, length; nose to +Z.
	"jet": Vector3(16.0, 5.2, 17.2),
	"prop": Vector3(7.6, 2.5, 6.2),
	"fuel_truck": Vector3(2.4, 2.6, 6.2),
	"tractor": Vector3(1.5, 1.5, 2.3),
	"cart": Vector3(1.4, 1.5, 2.2),
	"stairs": Vector3(1.6, 3.2, 3.6),
	"uld": Vector3(1.8, 1.7, 1.8),
	"suitcase": Vector3(0.5, 0.75, 0.32),
	"runway_light": Vector3(0.34, 0.45, 0.34),
	"windsock": Vector3(0.5, 3.6, 1.7),
	"airsign": Vector3(0.3, 1.2, 2.2),
	"fuel_tank": Vector3(3.6, 3.8, 3.6),
	"terminal": Vector3(10.0, 4.0, 8.0),
	"terminal_roof": Vector3(10.6, 2.2, 8.0),
	"tower_shaft": Vector3(3.6, 4.6, 3.6),
	"tower_cab": Vector3(6.6, 4.2, 6.6),
	"hangar_wall": Vector3(14.0, 5.0, 1.2),
	"hangar_roof": Vector3(14.4, 3.4, 16.2),
}
## Share of the bounding box that is worth points: aircraft and hangars are
## mostly air.
const SOLIDITY := {"jet": 0.45, "prop": 0.5, "hangar_roof": 0.5}
## Accent colours of the airlines (tail, stripe, engines).
const LIVERIES := [Color("1d5fbf"), Color("d62828"), Color("2a9d5c"), Color("f28c28"),
	Color("6a3fb5"), Color("0f8b8d")]
const SHELL := Color("e9edf2")
const HANGAR := Color("8fa6bd")

## The airfield is this many city pitches wide (one on the tiny menu map).
const COLUMNS := 2
## Offsets from the airfield's west edge (full-size airfield).
const TERMINAL_X := 10.0
const APRON_END := 47.0
const TAXI_X := 53.0
const RUNWAY_BACK := 15.0   # runway centre line, measured from the east edge
const RUNWAY_HALF := 9.0
## Airliner stands along the terminal.
const GATES := 5
const GATE_STEP := 24.0
const GATE_X := 31.0

## The moving plane, seconds and metres along the runway.
const FIRST_DELAY := 9.0
const PAUSE := 11.0
## How far beyond the map edge it appears and vanishes.
const LEAD := 26.0
const APPROACH_SPEED := 17.0
const ROLL_SPEED := 9.0
const APPROACH_HEIGHT := 13.0
const CLIMB := 0.3


static func columns(blocks: int) -> int:
	return COLUMNS if blocks > 2 else 1


## West edge of the airfield (the east kerb of the perimeter road).
static func field_x(blocks: int) -> float:
	return CityGen.map_extent(blocks) / 2.0 - columns(blocks) * CityGen.PITCH


static func width(blocks: int) -> float:
	return columns(blocks) * CityGen.PITCH


static func runway_x(blocks: int) -> float:
	return field_x(blocks) + width(blocks) - (RUNWAY_BACK if blocks > 2 else 11.0)


## Taxiway centre line; the menu map has none (it lies off the field).
static func taxi_x(blocks: int) -> float:
	return field_x(blocks) + TAXI_X


## Cross streets end where the perimeter road begins (Traffic keeps cars
## PortRules.TURN_MARGIN short of this value).
static func road_edge(blocks: int) -> float:
	return field_x(blocks) - CityGen.ROAD + PortRules.TURN_MARGIN


static func gate_z(i: int) -> float:
	return (i - (GATES - 1) * 0.5) * GATE_STEP


static func size_of(kind: String) -> Vector3:
	return SIZES[kind] if SIZES.has(kind) else CityGen.SIZES[kind]


static func points(kind: String, size: Vector3) -> int:
	return HoleRules.points_for_size(size * pow(SOLIDITY.get(kind, 1.0), 1.0 / 3.0))


## Height of the moving plane at `s` metres along its direction of travel
## (0 = middle of the map). It lands, rolls and takes off again.
static func altitude(s: float, half: float) -> float:
	var touch := -half * 0.55
	var lift := half * 0.4
	if s < touch:
		var t := clampf((touch - s) / (touch + half + LEAD), 0.0, 1.0)
		return APPROACH_HEIGHT * t
	if s > lift:
		return (s - lift) * CLIMB
	return 0.0


static func plane_speed(s: float, half: float) -> float:
	var touch := -half * 0.55
	if s < touch:
		return APPROACH_SPEED
	var lift := half * 0.4
	if s < lift:
		return move_toward(APPROACH_SPEED, ROLL_SPEED, (s - touch) * 0.35)
	return move_toward(ROLL_SPEED, APPROACH_SPEED, (s - lift) * 0.3)


## `specs` is the plain city layout for the same seed. The result has its own
## rng stream, so the city's is left untouched.
static func apply_layout(specs: Array, seed_value: int, blocks: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 0x416972
	var half := CityGen.map_extent(blocks) / 2.0
	var x0 := field_x(blocks)
	var out: Array = []
	if blocks > 2:
		_terminal(out, rng, x0)
		_tower(out, x0 + TERMINAL_X, gate_z(GATES - 1) + 18.0)
		_north(out, rng, x0, half)
		_south(out, rng, x0, half)
		_gates(out, rng, x0)
		_taxiway(out, rng, blocks, half)
	else:
		_apron_small(out, rng, x0, half)
	_runway_side(out, rng, blocks, half)
	for spec in specs:
		if spec.p.x + PortRules.half_width_x(spec) > x0 - 0.3:
			continue
		# A car of a cross street must not start past where the street ends.
		if spec.get("m", false) and absf(sin(spec.r)) > 0.5 and spec.p.x > x0 - CityGen.ROAD:
			continue
		out.append(spec)
	return out


static func _put(out: Array, kind: String, x: float, z: float, yaw := 0.0, color := Color.WHITE,
		y := 0.0) -> Dictionary:
	CityGen._add(out, kind, x, z, yaw, size_of(kind), color)
	out[-1].p.y = y
	return out[-1]


static func _livery(rng: RandomNumberGenerator) -> Color:
	return LIVERIES[rng.randi() % LIVERIES.size()]


static func _prop(out: Array, rng: RandomNumberGenerator, x: float, z: float) -> void:
	_put(out, "prop", x, z, -PI / 2.0, _livery(rng))


## Modules in a row, each a hall with its roof resting on it.
static func _terminal(out: Array, rng: RandomNumberGenerator, x0: float) -> void:
	var x := x0 + TERMINAL_X
	for i in 13:
		var z := (i - 6) * SIZES.terminal.z
		var base := _put(out, "terminal", x, z)
		base["base"] = true
		var roof := _put(out, "terminal_roof", x, z, 0.0, Color.WHITE, SIZES.terminal.y)
		roof["on"] = [base.p]
		# Travellers and their luggage on the pavement in front.
		for n in 3:
			var pz := z - 2.6 + n * 2.6
			if rng.randf() < 0.75:
				_put(out, "person", x + 6.3 + rng.randf() * 0.8, pz, rng.randf() * TAU)
			if rng.randf() < 0.6:
				_put(out, "suitcase", x + 8.0 + rng.randf() * 0.6, pz + 0.5, rng.randf() * TAU,
					_livery(rng))
		# The queue for the flights, with its luggage.
		for n in 5:
			var pz := z - 3.2 + n * 1.6
			_put(out, "suitcase" if n % 2 == 0 else "person", x + 9.6 + rng.randf() * 0.3, pz,
				rng.randf() * TAU, _livery(rng))
			if rng.randf() < 0.7:
				_put(out, "person" if n % 2 == 0 else "suitcase", x + 10.8 + rng.randf() * 0.3, pz,
					rng.randf() * TAU, _livery(rng))


static func _tower(out: Array, x: float, z: float) -> void:
	var y := 0.0
	var under := {}
	for kind: String in ["tower_shaft", "tower_shaft", "tower_shaft", "tower_cab"]:
		var spec := _put(out, kind, x, z, 0.0, Color.WHITE, y)
		spec["base"] = true
		if not under.is_empty():
			spec["on"] = [under.p]
		under = spec
		y += SIZES[kind].y


## Two walls and the roof across them, open towards the apron, a plane inside.
static func _hangar(out: Array, rng: RandomNumberGenerator, x: float, z: float) -> void:
	var walls: Array = []
	var half_span: float = (SIZES.hangar_roof.z - SIZES.hangar_wall.z) / 2.0
	for dz: float in [-half_span, half_span]:
		var wall := _put(out, "hangar_wall", x, z + dz, 0.0, HANGAR)
		wall["base"] = true
		walls.append(wall.p)
	_prop(out, rng, x + 1.0, z)
	var roof := _put(out, "hangar_roof", x, z, 0.0, HANGAR, SIZES.hangar_wall.y)
	roof["on"] = walls


## Parked airliners, with the ground crew working in the gaps between them.
static func _gates(out: Array, rng: RandomNumberGenerator, x0: float) -> void:
	for i in GATES:
		if rng.randf() < 0.9:
			_put(out, "jet", x0 + GATE_X, gate_z(i), -PI / 2.0, _livery(rng))
	for i in GATES + 1:
		var z := gate_z(i) - GATE_STEP / 2.0
		_put(out, "stairs", x0 + 24.0, z - 2.0, -PI / 2.0)
		_baggage(out, rng, x0 + 29.0, z + 1.6)
		if rng.randf() < 0.75:
			_put(out, "fuel_truck", x0 + 40.5, z - 1.6, PI / 2.0, _livery(rng))
		for n in 3:
			_put(out, "person", x0 + 28.0 + n * 4.5 + rng.randf(), z - 0.5 + rng.randf() * 0.6,
				rng.randf() * TAU)
		for n in 3:
			_put(out, "cone", x0 + 20.5 + n * 1.3, z + 0.3)
	# Luggage dumps along both sides of every gap.
	for i in GATES + 1:
		var z := gate_z(i) - GATE_STEP / 2.0
		for n in 12:
			for dz: float in [-3.4, 3.3]:
				if rng.randf() < 0.75:
					_put(out, "suitcase" if rng.randf() < 0.7 else "crate", x0 + 26.0 + n * 1.3, z + dz,
						rng.randf() * TAU, _livery(rng))
	# Service cars, freight and crew waiting behind the tails.
	var z := gate_z(0) - GATE_STEP / 2.0
	var row := 0
	while z < gate_z(GATES - 1) + GATE_STEP / 2.0:
		if row % 2 == 0:
			for n in 2:
				_put(out, "uld", x0 + 45.3, z + 0.4 + n * 2.4, 0.0, _livery(rng))
		else:
			for n in 3:
				var kind: String = ["suitcase", "cone", "crate", "person", "bin"][rng.randi() % 5]
				_put(out, kind, x0 + 45.3 + rng.randf_range(-0.4, 0.4), z + n * 1.9, rng.randf() * TAU,
					_livery(rng))
		z += 6.0
		row += 1


## The little airfield of the menu map: light aircraft and what surrounds them.
static func _apron_small(out: Array, rng: RandomNumberGenerator, x0: float, half: float) -> void:
	var z := -half + 9.0
	while z < half - 6.0:
		_prop(out, rng, x0 + 8.0, z)
		_put(out, "tractor", x0 + 14.0, z + 1.0, -PI / 2.0)
		for n in 2:
			_put(out, "cart", x0 + 16.6 + n * 2.5, z + 1.0, -PI / 2.0, _livery(rng))
		for i in 24:
			var kind: String = ["cone", "person", "suitcase"][i % 3]
			_put(out, kind, x0 + 3.0 + (i % 12) * 1.45, z + 5.0 + (i / 12) * 1.4, rng.randf() * TAU,
				_livery(rng))
		z += 11.0


## Light aircraft queueing for take-off, with service vehicles between them.
static func _taxiway(out: Array, rng: RandomNumberGenerator, blocks: int, half: float) -> void:
	var x := taxi_x(blocks)
	var z := -half + 16.0
	var i := 0
	while z < half - 14.0:
		if i % 3 == 0:
			_put(out, "prop", x, z, 0.0, _livery(rng))
		elif i % 3 == 1:
			_put(out, "tractor", x, z - 2.6)
			for n in 2:
				_put(out, "cart", x, z - 0.1 + n * 2.5, 0.0, _livery(rng))
		else:
			for n in 5:
				_put(out, "cone" if n % 2 == 0 else "person", x + rng.randf_range(-1.5, 1.5),
					z - 3.0 + n * 1.5, rng.randf() * TAU)
		z += 10.0
		i += 1


## A tractor with its carts, running along X.
static func _baggage(out: Array, rng: RandomNumberGenerator, x: float, z: float) -> void:
	_put(out, "tractor", x, z, -PI / 2.0)
	for n in rng.randi_range(2, 4):
		_put(out, "cart", x + 2.6 + n * 2.5, z, -PI / 2.0, _livery(rng))


## Hangars and the light-aircraft ramp.
static func _north(out: Array, rng: RandomNumberGenerator, x0: float, half: float) -> void:
	var end := gate_z(0) - GATE_STEP / 2.0 - 5.0
	var z := -half + 12.0
	while z + 8.0 < end:
		_hangar(out, rng, x0 + TERMINAL_X, z)
		z += 19.0
	z = -half + 8.0
	while z < end:
		for x: float in [24.0, 34.0, 44.0]:
			if rng.randf() < 0.75:
				_prop(out, rng, x0 + x, z)
		# Small things in the lane between two rows.
		for i in 6:
			var kind: String = ["cone", "person", "suitcase", "runway_light"][rng.randi() % 4]
			_put(out, kind, x0 + 20.0 + i * 5.0, z + 5.0, rng.randf() * TAU, _livery(rng))
		z += 10.5


## Cargo ramp, fuel depot and one more hangar.
static func _south(out: Array, rng: RandomNumberGenerator, x0: float, half: float) -> void:
	var start := gate_z(GATES - 1) + 24.0
	_hangar(out, rng, x0 + TERMINAL_X, half - 12.0)
	var z := start
	while z < half - 24.0:
		for x: float in [6.0, 11.0]:
			_put(out, "fuel_tank", x0 + x, z, 0.0, SHELL)
		z += 5.0
	z = start
	var row := 0
	while z < half - 6.0:
		match row % 3:
			0:
				for i in 6:
					if rng.randf() < 0.8:
						_put(out, "uld", x0 + 23.0 + i * 3.0, z, 0.0, _livery(rng))
			1:
				_baggage(out, rng, x0 + 23.0, z)
				_put(out, "fuel_truck", x0 + 41.0, z, PI / 2.0, _livery(rng))
			2:
				for i in 9:
					var kind := "person" if i % 3 == 0 else "suitcase"
					_put(out, kind, x0 + 22.0 + i * 2.6, z + rng.randf(), rng.randf() * TAU,
						_livery(rng))
		z += 4.0
		row += 1


## Lights and signs beside the runway, windsocks, the planted far verge.
static func _runway_side(out: Array, rng: RandomNumberGenerator, blocks: int, half: float) -> void:
	var rx := runway_x(blocks)
	var side := RUNWAY_HALF + 1.0 if blocks > 2 else 8.0
	var z := -half + 3.0
	while z < half - 2.0:
		for x: float in [rx - side, rx + side]:
			_put(out, "runway_light", x, z)
		z += 7.0
	z = -half + 20.0
	while z < half - 10.0:
		_put(out, "airsign", rx - side - 1.4, z)
		z += 34.0
	# The far verge: bushes and rocks grow where nothing drives.
	if blocks > 2:
		z = -half + 4.0
		while z < half - 3.0:
			_put(out, "bush" if rng.randf() < 0.7 else "rock", rx + side + 3.6 + rng.randf() * 0.4, z,
				rng.randf() * TAU)
			z += 4.0 + rng.randf()
	for at: float in [-0.7, 0.05, 0.75]:
		_put(out, "windsock", rx + side + 2.0, half * at, 0.0, Color("ff7a1a"))
