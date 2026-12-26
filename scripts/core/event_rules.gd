class_name EventRules
extends RefCounted
## Pure rules of the mid-match surprise event: when it starts, which one it is,
## where it may happen and how it treats the holes and cars around it.

enum Kind { TRUCK, METEOR, BOSS }

## Names of the `--event=` dev flag, in Kind order.
const FLAGS := ["truck", "meteor", "boss"]
## The event starts this far into the match (share of its length).
const EARLIEST := 0.35
const LATEST := 0.55
## With the dev flag it starts after this many seconds.
const FORCED_TIME := 3.0
## Not worth starting with less time left than this.
const MIN_TIME_LEFT := 30.0

const TRUCK_POINTS := 500
const TRUCK_SPEED := 6.5
const TRUCK_TIME := 30.0

const METEOR_WARNING := 4.0
const METEOR_REACH := 18.0
const METEOR_POINTS := 350
## A hole caught by the impact is shoved at most this far and slowed down.
const METEOR_PUSH := 4.0
const METEOR_SLOW := 0.5
const METEOR_SLOW_TIME := 1.5

## Bonus for the hole that swallows the last part of the giant.
const BOSS_BONUS := 250


## Events only in matches with rivals: Solo and the Daily stay comparable.
static func allowed(classic_or_battle: bool, daily: bool, attract: bool) -> bool:
	return classic_or_battle and not daily and not attract


## Seconds into the match at which the event starts; `roll` is 0..1.
static func start_time(match_length: float, roll: float) -> float:
	return match_length * lerpf(EARLIEST, LATEST, clampf(roll, 0.0, 1.0))


static func kind_for(roll: float) -> int:
	return clampi(int(roll * FLAGS.size()), 0, FLAGS.size() - 1)


## Kind named by `--event=`, or -1.
static func kind_from_flag(value: String) -> int:
	return FLAGS.find(value.to_lower())


static func can_start(elapsed: float, start: float, time_left: float, in_lesson: bool) -> bool:
	return elapsed >= start and time_left >= MIN_TIME_LEFT and not in_lesson


## How far the meteor shoves a hole `dist` from the impact.
static func push_distance(dist: float, reach := METEOR_REACH) -> float:
	return METEOR_PUSH * clampf(1.0 - dist / reach, 0.0, 1.0)


## North-south roads an event may use, out of `lines`: never the railway
## (`closed_x`), and in the port not the last one, which is water.
static func road_columns(lines: int, closed_x: int, has_water: bool, closed_east := 0) -> Array[int]:
	var out: Array[int] = []
	for x in lines - maxi(int(has_water), closed_east):
		if x != closed_x:
			out.append(x)
	return out


## Ways out of crossing `node` for a truck that arrived heading `heading`, on a
## grid of `lines` x `lines` roads. No U-turn unless there is nothing else;
## `closed_x` is a north-south road it never drives along (the railway), and
## `has_water` takes away the last one (the port), `closed_east` as many as the
## airfield covers.
static func truck_turns(node: Vector2i, heading: Vector2i, lines: int, closed_x := -1,
		has_water := false, closed_east := 0) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var columns := lines - maxi(int(has_water), closed_east)
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n := node + d
		if d == -heading or n.x < 0 or n.y < 0 or n.x >= columns or n.y >= lines:
			continue
		if d.y != 0 and node.x == closed_x:
			continue
		out.append(d)
	if out.is_empty():
		out.append(-heading)
	return out


## Where a car may get to (along its driving direction) with an obstacle of
## half length `block_half` at `block_s`. One already level with it drives on.
static func car_limit(s: float, half_len: float, target: float, block_s: float, block_half: float) -> float:
	var line := block_s - block_half - half_len - 0.5
	if s > line + 0.6:
		return target
	return clampf(target, s, maxf(line, s))


## Point on the edge of `inner` in direction `dir` from the centre of the screen.
static func edge_point(inner: Rect2, dir: Vector2) -> Vector2:
	var tx := (inner.size.x / 2.0) / maxf(absf(dir.x), 0.001)
	var ty := (inner.size.y / 2.0) / maxf(absf(dir.y), 0.001)
	return inner.get_center() + dir * minf(tx, ty)
