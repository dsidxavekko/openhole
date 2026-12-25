class_name ChallengeRules
extends RefCounted
## Playing a friend's code: which match settings it borrows, what it records
## and how the result compares with the goal. `data` is a ShareCode.decode().

## Settings of the player a challenge replaces for its duration.
const BORROWED := ["mode", "daily", "map_theme", "difficulty", "bot_count", "random_seed", "map_seed", "team_size"]


## True when this build has the mode and theme the code asks for.
static func supported(data: Dictionary, mode_keys: Array, theme_count: int) -> bool:
	return not data.is_empty() and mode_keys.has(ShareCode.MODE_KEY_OF[data.mode]) and data.theme < theme_count


static func is_daily(data: Dictionary) -> bool:
	return data.get("mode", "") == "D"


## A Daily code is only a practice map: it leaves the streak, the missions and
## the Daily and Solo records alone, whatever its date. Other matches count.
static func counts_for_records(data: Dictionary) -> bool:
	return not is_daily(data)


## Puts the code's settings on `target` and returns the player's own ones for
## restore(). `daily` stays off: a challenge is never the real Daily.
static func apply(target: Object, data: Dictionary, mode_keys: Array) -> Dictionary:
	var own := {}
	for key in BORROWED:
		own[key] = target.get(key)
	target.set("mode", mode_keys.find(ShareCode.MODE_KEY_OF[data.mode]))
	target.set("daily", false)
	target.set("map_theme", data.theme)
	target.set("difficulty", data.difficulty)
	if data.mode == "T":
		# A Team code carries every other hole: 3 bots = 2v2, 5 = 3v3.
		target.set("team_size", TeamRules.clamp_size((data.bots + 1) / 2))
	else:
		target.set("bot_count", data.bots)
	target.set("random_seed", false)
	target.set("map_seed", data.seed)
	return own


static func restore(target: Object, own: Dictionary) -> void:
	for key in own:
		target.set(key, own[key])


## 1 = beat the goal, 0 = equalled it, -1 = fell short.
static func outcome(score: int, goal: int) -> int:
	return signi(score - goal)
