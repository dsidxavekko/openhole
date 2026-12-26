class_name ReplayRules
extends RefCounted
## Numbers of the best-moment replay: what is recorded and what it is worth.

## Seconds of a clip.
const WINDOW := 5.0
## The clip runs on this long after the last thing that scored.
const TAIL := 1.5
## Recorded frames per second.
const RATE := 12.0
const FRAMES := int(WINDOW * RATE) + 1
## Moving things kept per frame; what is falling in comes first.
const MAX_ACTORS := 128
## Things known at once (moving, broken apart or swallowed in the last seconds).
const MAX_TRACKS := 600
## A moment worth less than this is not worth replaying.
const MIN_SCORE := 60.0
## A later moment replaces the kept one only if it is this much better, so the
## clip is not copied again for every small gain.
const BETTER := 1.2
## Single things worth this much count twice: the big bites.
const BIG_BITE := 30
const HOLE_KILL := 250.0
const SHIFT_KILL := 250.0
const CROWN_KILL := 300.0


## Score of one thing swallowed: what it paid, more for a big bite.
static func bite(gained: int, points: int, chunk: bool) -> float:
	if gained <= 0:
		return 0.0
	return float(gained) + (float(points) if points >= BIG_BITE and not chunk else 0.0)


static func kill(victim_points: int, shifted: bool, crowned: bool) -> float:
	return HOLE_KILL + victim_points * 0.25 + (SHIFT_KILL if shifted else 0.0) \
		+ (CROWN_KILL if crowned else 0.0)
