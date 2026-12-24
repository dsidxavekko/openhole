class_name HoleRules
extends RefCounted
## Pure game rules: levels, radius, what fits, who eats whom.

const BASE_RADIUS := 0.8
const GROWTH := 1.28
const MAX_LEVEL := 16
const FIT_FACTOR := 0.92
const EAT_HOLE_RATIO := 1.2
## Tall things count as wider: a skyscraper needs a big hole, not just its base.
const HEIGHT_WEIGHT := 0.3
## Movement speed: grows with the rim, but only up to a point. Without the cap
## the biggest hole is also the fastest one and nobody can catch it.
const SPEED_BASE := 7.0
const SPEED_PER_RADIUS := 0.45
const SPEED_CAP_RADIUS := 8.0


static func radius_for_level(level: int) -> float:
	return BASE_RADIUS * pow(GROWTH, clampi(level, 1, MAX_LEVEL) - 1)


## Total points needed to reach `level`.
static func points_for_level(level: int) -> int:
	if level <= 1:
		return 0
	var k := radius_for_level(level) / BASE_RADIUS
	return int(round(3.0 * (k * k * k - 1.0)))


static func level_for_points(points: int) -> int:
	var lvl := 1
	while lvl < MAX_LEVEL and points >= points_for_level(lvl + 1):
		lvl += 1
	return lvl


## 0..1 progress towards the next level.
static func level_progress(points: int) -> float:
	var lvl := level_for_points(points)
	if lvl >= MAX_LEVEL:
		return 1.0
	var a := points_for_level(lvl)
	var b := points_for_level(lvl + 1)
	return clampf(float(points - a) / float(b - a), 0.0, 1.0)


## Ground speed for a hole of `radius`. Flat after SPEED_CAP_RADIUS so growth
## does not turn into a runaway speed advantage.
static func speed_for_radius(radius: float) -> float:
	return SPEED_BASE + minf(maxf(radius, 0.0), SPEED_CAP_RADIUS) * SPEED_PER_RADIUS


## Effective size used for "does it fit": base width or a share of the height.
static func fit_size(extent: float, height: float) -> float:
	return maxf(extent, height * HEIGHT_WEIGHT)


## `size` is the effective size from fit_size().
static func fits(size: float, radius: float) -> bool:
	return size < radius * 2.0 * FIT_FACTOR


static func can_eat_hole(big_r: float, small_r: float, dist: float) -> bool:
	return big_r > small_r * EAT_HOLE_RATIO and dist < big_r - small_r * 0.3


## Sub-linear in volume: small things matter, skyscrapers do not dominate.
static func points_for_size(size: Vector3) -> int:
	return maxi(1, int(ceil(2.0 * pow(size.x * size.y * size.z, 0.7))))


## Eating streak bonus: +2.5 % per item in the streak, up to +50 %.
static func combo_multiplier(combo: int) -> float:
	return 1.0 + clampi(combo - 1, 0, 20) * 0.025


# --- Shift: the player's role swap ------------------------------------------
# While shifted the hole is small and fast, cannot be eaten, eats no city,
# and swallows any hole it dives into, however big.

const SHIFT_RADIUS_FACTOR := 0.45
const SHIFT_SPEED_FACTOR := 1.25
## The player is never slower than this while shifted. The fastest hole does 10.6,
## so a small player can still run down a giant that flees.
const SHIFT_PLAYER_MIN_SPEED := 12.0
## Seconds after a shift ends before the next one is ready.
const SHIFT_COOLDOWN := 8.0
## Seconds after a shift kill the next one still counts as a swap chain:
## long enough to re-shift (cooldown + duration) and kill again.
const SHIFT_CHAIN_WINDOW := 13.0


## Bonus for the Nth kill of a swap chain: half the base points per kill
## before it (chain 2 = +50 %, chain 3 = +100 %).
static func chain_bonus(base_points: int, chain: int) -> int:
	return int(round(base_points * 0.5 * maxi(chain - 1, 0)))


static func shifted_radius(radius: float) -> float:
	return maxf(radius * SHIFT_RADIUS_FACTOR, BASE_RADIUS * 0.75)


static func shifted_speed(speed: float, is_player := false) -> float:
	var s := speed * SHIFT_SPEED_FACTOR
	return maxf(s, SHIFT_PLAYER_MIN_SPEED) if is_player else s


## How deep a shifted hole must dive into another one, as a share of its radius.
const SHIFT_EAT_DEPTH := 0.5


## A shifted hole eats another one when it reaches the inner half of it.
## There is no size limit: the small one swallows the big one, but it has to
## dive in deep within its short Shift, which takes aim on a big target.
static func can_shift_eat(shifted_r: float, target_r: float, dist: float) -> bool:
	return dist < maxf(target_r * SHIFT_EAT_DEPTH, shifted_r)


## Room for future limits (e.g. a minimum level); every level can shift for now.
static func can_be_shifted(_level: int) -> bool:
	return true


# --- Shift blast -------------------------------------------------------------

## A hole swallowed on Shift implodes: the shockwave cracks buildings around
## the spot and throws loose things outwards.
const BLAST_BASE := 6.0
const BLAST_PER_RADIUS := 1.1
## Most things one blast may wake up (keeps the physics cheap).
const BLAST_MAX_WOKEN := 60


## How far the shockwave reaches, from the radius of the swallowed hole.
static func blast_reach(victim_r: float) -> float:
	return BLAST_BASE + victim_r * BLAST_PER_RADIUS


## Strength 0..1 at `dist` from the centre; 1 in the middle, 0 at the reach.
static func blast_power(dist: float, reach: float) -> float:
	return clampf(1.0 - dist / maxf(reach, 0.01), 0.0, 1.0)


# --- Bot Shift (hard bots only) ----------------------------------------------

## How close a hole that could eat us must be before a bot shifts to escape.
static func shift_escape_reach(radius: float) -> float:
	return 2.0 + radius * 1.5


## Whether a bot should spend its Shift diving into a bigger hole: the victim
## must be too big to eat the usual way and reachable during the short Shift.
static func can_shift_dive(me_r: float, target_r: float, dist: float) -> bool:
	return target_r > me_r * EAT_HOLE_RATIO and dist < 9.0 + target_r * 1.5


# --- Leader crown ------------------------------------------------------------

## Match seconds before the first crown appears.
const CROWN_MIN_TIME := 20.0
## A hole needs at least this many points to be called the leader.
const CROWN_MIN_POINTS := 300
## How far ahead a challenger must be to take the crown, so it does not flicker.
const CROWN_MARGIN := 0.05
## Share of the point gap paid for eating the leader. Must stay below 1, so the
## bounty alone never lifts the player above the leader's points.
const BOUNTY_SHARE := 0.3


## Whether a hole with `challenger` points takes the crown from a holder with
## `holder` points (0 when nobody wears it).
static func takes_crown(challenger: int, holder: int) -> bool:
	return challenger >= CROWN_MIN_POINTS and challenger > holder * (1.0 + CROWN_MARGIN)


## Extra points for eating the leader, from the points both had before the bite.
static func bounty(eater_points: int, leader_points: int) -> int:
	return int(maxi(leader_points - eater_points, 0) * BOUNTY_SHARE)


# --- Battle zone -------------------------------------------------------------

## Margin kept inside the zone edge for bot targets and bonuses.
const ZONE_MARGIN := 6.0
const ZONE_MIN_LIMIT := 4.0


## Farthest distance from the centre a bot should aim at while the zone is `zone_radius`.
static func zone_limit(zone_radius: float) -> float:
	return maxf(zone_radius - ZONE_MARGIN, ZONE_MIN_LIMIT)


## Whether the ground point (x, z) is safely inside the zone.
static func in_zone_limit(x: float, z: float, zone_radius: float) -> bool:
	return Vector2(x, z).length() <= zone_limit(zone_radius)
