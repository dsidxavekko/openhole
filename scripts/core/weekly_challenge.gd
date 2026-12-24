class_name WeeklyChallenge
extends RefCounted
## One goal per week, the same for everyone, summed over all the matches of the
## week. A week is identified by the day key of its Monday.
## Pure rules: Game feeds in the match stats, Save keeps the progress.

## Set once Game puts "leaders" (crowned leaders eaten) into the match stats.
const LEADERS_ENABLED := false

## stat: key in the match-stats dictionary; text: i18n key (with one %d);
## targets: one of them is picked by the week. About 8-15 casual matches each.
const KINDS := [
	{"stat": "eaten", "text": "WEEKLY_EATEN", "targets": [5000, 6000, 8000]},
	{"stat": "shift_kills", "text": "WEEKLY_SHIFT_KILLS", "targets": [6, 8, 10]},
	{"stat": "powerups", "text": "WEEKLY_POWERUPS", "targets": [30, 40, 50]},
	{"stat": "points", "text": "WEEKLY_POINTS", "targets": [100000, 120000, 150000]},
	{"stat": "shifts", "text": "WEEKLY_SHIFTS", "targets": [20, 25, 30]},
	{"stat": "leaders", "text": "WEEKLY_LEADERS", "targets": [6, 8, 10]},
]


## The goal of the week that starts on `week`: {stat, text, need}.
## The kinds take turns, so two weeks in a row never share one.
static func for_week(week: int, leaders := LEADERS_ENABLED) -> Dictionary:
	var pool := KINDS.filter(func(k): return leaders or k.stat != "leaders")
	# Day 4 (1970-01-05) was a Monday.
	var index := (DailyDate.day_number(week) - 4) / 7
	var k: Dictionary = pool[posmod(index, pool.size())]
	var targets: Array = k.targets
	return {"stat": k.stat, "text": k.text, "need": int(targets[posmod(hash(week * 31 + 7), targets.size())])}


## Days of the week left, today included (7 on Monday, 1 on Sunday).
static func days_left(today: int) -> int:
	return 7 - DailyDate.weekday(today)


## Stored progress as seen from `week`: another week's progress does not count.
static func progress_in(stored_week: int, progress: int, week: int) -> int:
	return progress if stored_week == week else 0


## What to store after a match started on `day`: {week, progress, paid,
## completed}, where `completed` is true for the one match that reaches the
## goal. Empty when the stored values must stay as they are.
static func after_match(stored_week: int, progress: int, paid: bool, day: int, today: int,
		stats: Dictionary, leaders := LEADERS_ENABLED) -> Dictionary:
	var week := DailyDate.monday_of(day)
	# A newer week is already stored: this late result leaves it alone.
	if DailyDate.is_superseded(stored_week, week, DailyDate.monday_of(today)):
		return {}
	var goal := for_week(week, leaders)
	var gain := int(stats.get(goal.stat, 0))
	if gain <= 0 or (stored_week == week and paid):
		return {}
	var total := mini(progress_in(stored_week, progress, week) + gain, goal.need)
	var done: bool = total >= goal.need
	return {"week": week, "progress": total, "paid": done, "completed": done}
