class_name TeamRules
extends RefCounted
## Pure rules of the Team mode. Team 0 means "no team": every hole for itself,
## so the other modes behave as before.

const NONE := 0
const OWN := 1
const RIVALS := 2
const SIZES := [2, 3]

## Hole colours per team: cool for the player's side, warm for the rivals. The
## marker under a hole also differs by shape, so hue is never the only clue.
const COLORS := {
	OWN: [Color("4cc9f0"), Color("3a86ff"), Color("06d6a0"), Color("b388eb")],
	RIVALS: [Color("ff3b30"), Color("ff8500"), Color("f72585"), Color("ffd60a"), Color("9d0208")],
}
const MARK_COLORS := {OWN: Color("4cc9f0"), RIVALS: Color("ff3b30")}

## A teammate within this range claims the food around its own goal.
const CLAIM_RANGE := 30.0
const CLAIM_RADIUS := 8.0
const CLAIMED_SCORE := 0.4


## The one rule of who is on whose side.
static func allies(a: int, b: int) -> bool:
	return a != NONE and a == b


static func clamp_size(size: int) -> int:
	return clampi(size, SIZES[0], SIZES[-1])


static func hole_count(size: int) -> int:
	return clamp_size(size) * 2


## Team of the i-th spawned hole; the player is hole 0.
static func team_of(i: int, size: int) -> int:
	return OWN if i < clamp_size(size) else RIVALS


## Colour of the i-th hole, never close to the player's skin colour `taken`.
static func color_of(i: int, size: int, taken: Color) -> Color:
	var team := team_of(i, size)
	var free := (COLORS[team] as Array).filter(func(c: Color):
		return Vector3(c.r - taken.r, c.g - taken.g, c.b - taken.b).length() > 0.25)
	# The player is the first of the own team and does not take a colour from it.
	var n := i - 1 if team == OWN else i - clamp_size(size)
	return free[posmod(n, free.size())]


## Total points of both teams as [own, rivals].
static func totals(teams: Array, points: Array) -> Array[int]:
	var out: Array[int] = [0, 0]
	for i in teams.size():
		if teams[i] != NONE:
			out[int(teams[i]) - 1] += int(points[i])
	return out


## 1 = the player's team wins, -1 = loses, 0 = draw.
static func outcome(own: int, rivals: int) -> int:
	return signi(own - rivals)


## The player's part of the team score, in whole percent.
static func share(mine: int, own: int) -> int:
	return int(round(100.0 * mine / own)) if own > 0 else 0


## Score multiplier for food at (x, z) when teammates head for `claims`.
static func claim_factor(x: float, z: float, claims: PackedVector2Array) -> float:
	for c in claims:
		if Vector2(x - c.x, z - c.y).length_squared() < CLAIM_RADIUS * CLAIM_RADIUS:
			return CLAIMED_SCORE
	return 1.0
