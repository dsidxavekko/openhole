class_name MomentFinder
extends RefCounted
## Picks the best moment of a match from a stream of scored events. Events are
## summed in short time buckets (fixed memory); a moment is the sum over the part
## of a clip before its tail. When one beats the best so far, `due()` turns true
## TAIL seconds after its last event: that is when to copy the recording.

const BUCKET := 0.25
## Buckets that make one moment.
const SPAN := int((ReplayRules.WINDOW - ReplayRules.TAIL) / BUCKET)

## Score of the moment copied last (0 = none yet).
var best := 0.0
var _pending := 0.0
var _capture_at := -1.0
var _stamp := PackedInt32Array()
var _sum := PackedFloat32Array()


func _init() -> void:
	_stamp.resize(SPAN)
	_sum.resize(SPAN)
	_stamp.fill(-1)


## Points scored in the last moment ending at `t`.
func recent(t: float) -> float:
	var now := int(t / BUCKET)
	var total := 0.0
	for i in SPAN:
		if _stamp[i] > now - SPAN and _stamp[i] <= now:
			total += _sum[i]
	return total


func add(t: float, weight: float) -> void:
	if weight <= 0.0:
		return
	var bucket := int(t / BUCKET)
	var i := bucket % SPAN
	if _stamp[i] != bucket:
		_stamp[i] = bucket
		_sum[i] = 0.0
	_sum[i] += weight
	var score := recent(t)
	if score >= ReplayRules.MIN_SCORE and score > _pending and score >= best * ReplayRules.BETTER:
		_pending = score
		_capture_at = t + ReplayRules.TAIL


## A better moment waits to be copied (at the end of the match: right away).
func pending() -> bool:
	return _capture_at >= 0.0


func due(t: float) -> bool:
	return pending() and t >= _capture_at


## The waiting moment has been copied.
func take() -> void:
	best = _pending
	_pending = 0.0
	_capture_at = -1.0
