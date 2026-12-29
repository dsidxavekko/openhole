class_name StormRules
extends RefCounted
## A rare hurricane in a match: a storm crosses the city and blows points out
## of every hole it covers. Rolled from the match seed, so a shared seed brings
## the same storm.

## Off until it looks better; `--storm` and `--storm-near` still show it.
const ENABLED := false
## Share of matches that get a storm.
const CHANCE := 0.08
## Earliest and latest start, as shares of the match length.
const START_MIN := 0.35
const START_MAX := 0.6
const DURATION := 20.0
const RADIUS := 20.0
## Share of its points a hole loses each second inside the storm.
const DRAIN_RATE := 0.035
## Matches shorter than this (seconds left) get no storm.
const MIN_TIME_LEFT := 30.0


## {hit, start, from, to}: `start` is a share of the match length, `from` and
## `to` are the storm's entry and exit points on the map, as unit coordinates.
static func roll(seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("storm:%d" % seed_value)
	var hit := rng.randf() < CHANCE
	var start := lerpf(START_MIN, START_MAX, rng.randf())
	var from := Vector2(-1.0, rng.randf_range(-0.7, 0.7))
	var to := Vector2(1.0, rng.randf_range(-0.7, 0.7))
	if rng.randf() < 0.5:
		# Sometimes the storm comes from the other side of the map.
		from = Vector2(from.y, -1.0)
		to = Vector2(to.y, 1.0)
	return {"hit": hit, "start": start, "from": from, "to": to}


## Where the storm centre is `t` seconds into its run, in unit coordinates.
static func centre_at(t: float, from: Vector2, to: Vector2) -> Vector2:
	return from.lerp(to, clampf(t / DURATION, 0.0, 1.0))


## Points a hole loses this tick. `acc` keeps the fraction between ticks so a
## small hole still loses points at 60 ticks per second. Returns
## [new_points, new_acc].
static func drain(points: int, delta: float, acc: float) -> Array:
	var total := acc + float(points) * DRAIN_RATE * delta
	var whole := mini(int(total), points)
	return [points - whole, total - float(int(total))]


## Whether a point at `at` (world units, on the ground) is inside the storm.
static func covers(centre: Vector2, at: Vector2) -> bool:
	return at.distance_to(centre) <= RADIUS
