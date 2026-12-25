class_name BotAI
extends RefCounted
## Simple state machine: flee bigger holes, sometimes chase smaller ones,
## otherwise go for the most valuable food (or a magnet) nearby, otherwise wander.

enum State { WANDER, FOOD, CHASE, FLEE }
## Rival personality: how eagerly a bot chases, how far it flees, how much it
## values food and how often it spends Shift.
enum Style { BALANCED, HUNTER, COLLECTOR, CAUTIOUS }
const PROFILES := {
	Style.BALANCED: {"chase": 1.0, "flee": 1.0, "food": 1.0, "shift": 1.0},
	Style.HUNTER: {"chase": 1.35, "flee": 0.85, "food": 0.85, "shift": 1.0},
	Style.COLLECTOR: {"chase": 0.55, "flee": 1.0, "food": 1.35, "shift": 0.8},
	Style.CAUTIOUS: {"chase": 0.8, "flee": 1.4, "food": 1.0, "shift": 1.3},
}

const GAIN_RAMP := 75.0
const CHASE_LIMIT := 3.0
const CHASE_COOLDOWN := 5.0
## Seconds a shift-eaten bot hunts the player back after it returns.
const REVENGE_TIME := 20.0

var hole: Hole
var game: Node
var state: int = State.WANDER
var target := Vector3.ZERO
var skill := 0.7
var _timer := 0.0
var _age := 0.0
var _chase_time := 0.0
var _chase_cooldown := 0.0
## Seconds into the match before this bot starts hunting other holes.
var _no_chase_start := 15.0
## Seconds left standing still in surprise (the player just shifted nearby).
var _frozen := 0.0
## Hole this bot is diving into while shifted (hard bots only).
var _shift_target: Hole = null
## Hole this bot hunts for revenge (the player shift-ate it).
var _avenger: Hole = null
## Seconds left of the revenge hunt.
var _revenge_time := 0.0
## Hard bots may spend their Shift.
var allow_shift := false
## Minimum seconds between Shift uses (Normal bots shift rarely; 0 = no limit).
var _shift_gap := 0.0
var _shift_wait := 0.0
## Hole instance id -> seconds before Shift may be rolled for it again. Escape
## and dive are separate, so a failed dive roll never blocks an escape.
var _escape_rolls := {}
var _dive_rolls := {}
## Share of the city points this bot keeps at the start; rises to all of them
## over GAIN_RAMP seconds, so new players are not outgrown at once.
var start_gain := 1.0
var _gain_carry := 0.0
var style := Style.BALANCED
var _profile := PROFILES[Style.BALANCED]


static func profile(p_style: int) -> Dictionary:
	return PROFILES.get(p_style, PROFILES[Style.BALANCED])


## True when a Shift roll is due for this hole: at once for a new one, then once
## per `interval` while it stays. Rolling every tick would make the odds moot.
static func shift_roll_due(waits: Dictionary, id: int, interval: float) -> bool:
	if waits.has(id):
		return false
	waits[id] = interval
	return true


static func tick_shift_rolls(waits: Dictionary, delta: float) -> void:
	for id: int in waits.keys():
		waits[id] -= delta
		if waits[id] <= 0.0:
			waits.erase(id)


func _init(p_hole: Hole, p_game: Node, p_skill: float, p_chase_start := 15.0,
		p_allow_shift := false, p_shift_gap := 0.0, p_style := Style.BALANCED) -> void:
	hole = p_hole
	game = p_game
	skill = p_skill
	_no_chase_start = p_chase_start
	allow_shift = p_allow_shift
	_shift_gap = p_shift_gap
	style = p_style
	_profile = profile(p_style)
	target = hole.position


## Share of the points a bot keeps `age` seconds into the match.
static func gain_at(age: float, p_start: float) -> float:
	return lerpf(p_start, 1.0, clampf(age / GAIN_RAMP, 0.0, 1.0))


## Points this bot really gets for something worth `p`; fractions carry over, so
## one-point things count too.
func scale_gain(p: int) -> int:
	if start_gain >= 1.0:
		return p
	_gain_carry += p * gain_at(_age, start_gain)
	var whole := int(_gain_carry)
	_gain_carry -= whole
	return whole


## Stand still for `seconds`, then decide again right away (usually: flee).
func freeze(seconds: float) -> void:
	_frozen = maxf(_frozen, seconds)
	_timer = 0.0


## The player shift-ate this bot: when it comes back, it hunts them for a while.
func mark_revenge(target: Hole) -> void:
	_avenger = target
	_revenge_time = REVENGE_TIME


func is_frozen() -> bool:
	return _frozen > 0.0


func update(delta: float) -> void:
	if _frozen > 0.0:
		_frozen -= delta
		hole.move_dir = hole.move_dir.lerp(Vector2.ZERO, clampf(delta * 12.0, 0.0, 1.0))
		return
	_age += delta
	_chase_cooldown -= delta
	if _revenge_time > 0.0:
		_revenge_time -= delta
	if _shift_wait > 0.0:
		_shift_wait -= delta
	if allow_shift:
		tick_shift_rolls(_escape_rolls, delta)
		tick_shift_rolls(_dive_rolls, delta)
		_maybe_shift()
	if state == State.CHASE:
		_chase_time += delta
		if _chase_time > CHASE_LIMIT:
			# Give up for a while.
			_chase_cooldown = CHASE_COOLDOWN
			_chase_time = 0.0
			_timer = 0.0
	else:
		_chase_time = 0.0
	_timer -= delta
	if _timer <= 0.0:
		_timer = _decision_interval()
		_decide()
	var to := target - hole.position
	var desired := Vector2(to.x, to.z)
	if desired.length() < 0.4:
		desired = Vector2.ZERO
		_timer = minf(_timer, 0.05)
	else:
		desired = desired.normalized()
	hole.move_dir = hole.move_dir.lerp(desired, clampf(delta * 4.0, 0.0, 1.0))


func _decision_interval() -> float:
	return randf_range(0.32, 0.6) / maxf(skill, 0.3)


func _decide() -> void:
	var r := hole.radius
	if hole.is_shifted() and is_instance_valid(_shift_target) and _shift_target.alive \
			and _shift_target.can_be_eaten():
		# Committed to the dive: run at the victim while the shift lasts.
		state = State.CHASE
		target = _shift_target.position
		return
	_shift_target = null
	var threat: Hole = game.find_threat(hole, (5.0 + r * 3.0 * skill) * float(_profile["flee"]))
	if threat:
		state = State.FLEE
		var away := hole.position - threat.position
		away.y = 0.0
		if away.length() < 0.01:
			var a := randf() * TAU
			away = Vector3(cos(a), 0, sin(a))
		away = away.normalized() * (12.0 + r * 2.0)
		var want := hole.position + away
		var target_pos: Vector3 = game.clamp_to_play_area(want)
		# Pinned against the edge of the map or of the zone: clamping dropped the
		# target right under the bot, so it would just stand there and be eaten.
		# Slide along the boundary instead, picking the side that leads further
		# away from the threat.
		if Vector2(target_pos.x - hole.position.x, target_pos.z - hole.position.z).length() < 2.0:
			var flat := Vector2(away.x, away.z).normalized()
			var best_pos := target_pos
			var best_d := -INF
			var sides := [1.0, -1.0]
			for s: float in sides:
				var tangent := Vector2(flat.y, -flat.x) * s
				var opt: Vector3 = game.clamp_to_play_area(hole.position + Vector3(tangent.x, 0, tangent.y) * (12.0 + r * 2.0))
				var d := Vector2(opt.x - threat.position.x, opt.z - threat.position.z).length()
				if d > best_d:
					best_d = d
					best_pos = opt
			target_pos = best_pos
		target = target_pos
		return
	# Revenge: the player shift-ate us and is edible the usual way — hunt them,
	# ignoring the chase cooldown, until the grudge fades.
	if _revenge_time > 0.0 and is_instance_valid(_avenger) and _avenger.alive \
			and hole.radius > _avenger.radius * HoleRules.EAT_HOLE_RATIO:
		state = State.CHASE
		target = _avenger.position
		return
	if _age > _no_chase_start and _chase_cooldown <= 0.0 and randf() < skill * float(_profile["chase"]):
		var prey: Hole = game.find_prey(hole, 4.0 + r * 2.0)
		if prey:
			state = State.CHASE
			target = prey.position
			return
	var food: Variant = game.find_food(hole, (10.0 + r * 2.5) * float(_profile["food"]), _age > 20.0 and randf() < skill)
	if food != null:
		state = State.FOOD
		target = food
		return
	if state != State.WANDER or hole.position.distance_to(target) < 2.0:
		state = State.WANDER
		var a := randf() * TAU
		target = game.clamp_to_play_area(hole.position + Vector3(cos(a), 0, sin(a)) * 20.0)


## Normal and hard bots shift too: slip away from a bigger hole, or dive into
## one head-first. Normal bots do it sparingly (_shift_gap between uses).
func _maybe_shift() -> void:
	if not hole.shift_ready() or _shift_wait > 0.0:
		return
	# Escape: something that could eat us is right here.
	var threat: Hole = game.find_threat(hole, HoleRules.shift_escape_reach(hole.radius))
	if threat and shift_roll_due(_escape_rolls, threat.get_instance_id(), _decision_interval()) \
			and randf() < skill * float(_profile["shift"]):
		_shift_wait = _shift_gap
		hole.start_shift()
		game.bot_shifted(hole)
		return
	if _age <= _no_chase_start or _chase_cooldown > 0.0:
		return
	# Assassinate: the closest hole that is too big to eat the usual way.
	var victim: Hole = null
	var best_d := INF
	for o in game.holes:
		if o == hole or not o.alive or hole.is_ally(o):
			continue
		var d: float = o.position.distance_to(hole.position)
		if o.can_be_eaten() and HoleRules.can_shift_dive(hole.radius, o.radius, d) and d < best_d:
			best_d = d
			victim = o
	if victim and shift_roll_due(_dive_rolls, victim.get_instance_id(), _decision_interval()) \
			and randf() < skill * 0.7 * float(_profile["shift"]):
		_shift_target = victim
		_shift_wait = _shift_gap
		hole.start_shift()
		game.bot_shifted(hole)
