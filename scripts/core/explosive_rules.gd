class_name ExplosiveRules
extends RefCounted
## Pure rules of the explosive props and chain explosions (see Explosions).

enum Kind { CYLINDER, BARREL, STATION }

## Edible kind of each, in enum order.
const NAMES := ["gas_cylinder", "fuel_barrel", "gas_station"]
## Collider boxes, in enum order.
const SIZES := [Vector3(0.62, 1.4, 0.62), Vector3(0.95, 1.25, 0.95), Vector3(8.0, 4.4, 6.5)]
## Seconds from being disturbed to the blast.
const FUSES := [1.0, 1.1, 1.6]
## How far each blast reaches: breaks buildings, throws things, lights others.
const REACHES := [6.0, 7.0, 15.0]
## Seconds a caught hole crawls (at EventRules.METEOR_SLOW).
const SLOW_TIMES := [0.6, 0.7, 1.5]
## Most things one blast may throw.
const MAX_WOKEN := [14, 16, 45]
## A charge lit by another blast waits this long, plus a bit per metre.
const CHAIN_DELAY := 0.22
const CHAIN_DELAY_PER_METRE := 0.02
## Two blasts are never closer in time than this: the work is spread over ticks.
const BLOW_GAP := 0.1
## Per physics tick while a blast wrecks its surroundings.
const THROWS_PER_TICK := 10
const BREAKS_PER_TICK := 1
## Explosions push softer than the Shift blast: several hit the same rubble.
const THROW_FORCE := 0.5
## Past this many live chunks a blast stops breaking more buildings.
const DEBRIS_ROOM := 150
## A station blows up under holes of this level and up: smaller ones could not
## eat what it wrecks. The same goes for a chain started by a hole: cylinders and
## barrels react to any hole, but set off a station only from this level.
const STATION_TRIGGER_LEVEL := 5
## Things this far off a road are clear of traffic and rails.
const ROAD_MARGIN := 0.2
## Stations may only take the place of buildings up to this height.
const STATION_REPLACES_HEIGHT := 16.0
## Clusters keep this far apart, so one chain stays in one neighbourhood.
const CLUSTER_GAP := 16.0


static func chain_delay(dist: float) -> float:
	return CHAIN_DELAY + maxf(dist, 0.0) * CHAIN_DELAY_PER_METRE


static func station_count(blocks: int) -> int:
	return 2 if blocks >= 6 else 1


static func cluster_count(blocks: int) -> int:
	return 9 if blocks >= 6 else 7


## Ground rectangle of a charge at (x, z). Stations are never turned: the pumps
## face the camera.
static func footprint(kind: int, x: float, z: float) -> Rect2:
	var s: Vector3 = SIZES[kind]
	return Rect2(x - s.x / 2.0, z - s.z / 2.0, s.x, s.z)


## Whether `r` leaves the blocks: off the map or onto a road. Rails replace a
## road and the Port's water starts past the last one, so both are covered.
## `east`: where the streets end (Game.port_edge); the airfield lies beyond it.
static func forbidden(r: Rect2, blocks: int, east := INF) -> bool:
	if r.end.x > east:
		return true
	var half := CityGen.map_extent(blocks) / 2.0
	return not (_in_block(r.position.x, r.end.x, half, blocks) and _in_block(r.position.y, r.end.y, half, blocks))


static func _in_block(a: float, b: float, half: float, blocks: int) -> bool:
	var i := floori((a + half - CityGen.ROAD) / CityGen.PITCH)
	if i < 0 or i >= blocks:
		return false
	var lo := -half + CityGen.ROAD + i * CityGen.PITCH
	return a >= lo + ROAD_MARGIN and b <= lo + CityGen.BLOCK - ROAD_MARGIN


## Whether a hole of `level` sets off a station, by driving under it or through
## the cylinders beside it.
static func sets_off_station(level: int) -> bool:
	return level >= STATION_TRIGGER_LEVEL
