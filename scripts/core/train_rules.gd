class_name TrainRules
extends RefCounted
## Pure rules of the Railway theme: where the track and the station are, what
## the train is made of, how it brakes and when a level crossing is closed.
## The track runs along the Z axis in place of the road line in the middle.

## GameState.MapTheme.RAILWAY (kept as int so core stays autoload-free).
const THEME := 5
## Locomotive first. A wagon fits a level 7 hole, the locomotive needs level 8.
const CARS := ["loco", "passenger", "box", "tank", "passenger", "box"]
const LOCO_SIZE := Vector3(2.7, 3.6, 8.0)
const WAGON_SIZE := Vector3(2.5, 3.0, 6.4)
const COUPLING := 0.7
## Train cars are worth this many times an ordinary thing of their size.
const VALUE := 3
const SPEED := 8.0
const BRAKE := 6.0
## How far beyond the map edge the front starts.
const LEAD := 30.0
const FIRST_DELAY := 3.0
const PAUSE := 6.0
## Seconds before arrival at which a crossing closes: enough for the slowest
## bus to drive off it.
const WARN_TIME := 3.5
## Nothing spawned stands closer to the middle of the track than this.
const CLEARANCE := 2.5
## Half width of the strip of ground a closed crossing covers along the track.
const CROSSING_HALF := 5.0


static func size_of(car: String) -> Vector3:
	return LOCO_SIZE if car == "loco" else WAGON_SIZE


static func points(size: Vector3) -> int:
	return HoleRules.points_for_size(size) * VALUE


## Index of the road line that became the railway.
static func line_index(blocks: int) -> int:
	return int(blocks / 2.0)


static func rail_x(blocks: int) -> float:
	return -CityGen.map_extent(blocks) / 2.0 + CityGen.ROAD / 2.0 + line_index(blocks) * CityGen.PITCH


## Platform rectangle (x0, z0, x1, z1) east of the track, between two crossings.
static func platform(blocks: int) -> Vector4:
	var x := rail_x(blocks)
	var z := -CityGen.map_extent(blocks) / 2.0 + CityGen.ROAD + line_index(blocks) * CityGen.PITCH
	return Vector4(x + 2.6, z + 2.0, x + 5.9, z + CityGen.BLOCK - 2.0)


## Distance of each car's centre behind the nose of the train.
static func offsets() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var at := 0.0
	for car in CARS:
		var length := size_of(car).z
		out.append(at + length / 2.0)
		at += length + COUPLING
	return out


static func brake_speed(speed: float, delta: float) -> float:
	return maxf(speed - BRAKE * delta, 0.0)


static func stop_distance(speed: float) -> float:
	return speed * speed / (2.0 * BRAKE)


## For cars listed front to back: everything behind a taken car has to brake.
static func braking(taken: Array) -> Array:
	var out := []
	var gap := false
	for t in taken:
		out.append(gap and not t)
		gap = gap or t
	return out


## Whether a hole of `radius` at (dx, dz) from a moving car's centre has got
## under it. Brushing past the side does not pull a wagon off the rails.
static func under_car(dx: float, dz: float, radius: float, length: float) -> bool:
	return Vector2(dx, maxf(absf(dz) - length * 0.3, 0.0)).length() < radius


## Whether a car at `z`, moving along `dir` at `speed`, closes the crossing at
## `cross_z`: it stands on it, or will reach it soon.
static func closes(z: float, length: float, dir: float, speed: float, braking_now: bool, cross_z: float) -> bool:
	var ahead := (cross_z - z) * dir
	var reach := stop_distance(speed) if braking_now else speed * WARN_TIME
	var half := length / 2.0 + CROSSING_HALF
	return ahead > -half and ahead < half + reach


## Turns a city layout into the railway one: clears the whole road strip and
## puts a small station beside the track. Has its own rng, so the city draws
## are untouched.
static func apply_layout(specs: Array, seed_value: int, blocks: int) -> Array:
	var x := rail_x(blocks)
	var out: Array = []
	for spec in specs:
		var half_x: float = (absf(cos(spec.r)) * spec.s.x + absf(sin(spec.r)) * spec.s.z) / 2.0
		if absf(spec.p.x - x) - half_x >= CityGen.ROAD / 2.0:
			out.append(spec)
	_station(out, seed_value, blocks)
	return out


static func _station(out: Array, seed_value: int, blocks: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 0x5261696c
	var x := rail_x(blocks)
	var rect := platform(blocks)
	var z0 := rect.y
	for i in 4:
		CityGen._add(out, "lamp", x + 5.5, z0 + 1.0 + i * 8.0, 0.0, CityGen.SIZES.lamp, Color.WHITE)
	for i in 3:
		CityGen._add(out, "bench", x + 5.0, z0 + 5.0 + i * 8.0, -PI / 2.0, CityGen.SIZES.bench, Color.WHITE)
	for i in 4:
		CityGen._add(out, "crate", x + 3.9 + (i % 2) * 1.1, rect.w - 1.0 - int(i / 2.0) * 1.1, 0.0,
			CityGen.SIZES.crate, Color.WHITE)
	# People wait along the edge, one to a stretch so nobody overlaps.
	for i in 10:
		CityGen._add(out, "person", x + rng.randf_range(3.3, 3.9), z0 + 1.0 + i * 2.2 + rng.randf_range(0.0, 0.8),
			rng.randf_range(0.0, TAU), CityGen.SIZES.person, Color.WHITE)
