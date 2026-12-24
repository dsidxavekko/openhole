class_name DailyDate
extends RefCounted
## Date keys such as 20261127 and the Daily streak arithmetic.


## Day key of a {year, month, day} dictionary.
static func key(date: Dictionary) -> int:
	return date.year * 10000 + date.month * 100 + date.day


## Day key `days` before `day_key` (1 = the day before). Noon avoids DST edges.
static func days_before(day_key: int, days: int) -> int:
	var noon := {"year": day_key / 10000, "month": day_key / 100 % 100, "day": day_key % 100, "hour": 12}
	return key(Time.get_date_dict_from_unix_time(Time.get_unix_time_from_datetime_dict(noon) - days * 86400))


## Weekday of a day key: 0 = Monday .. 6 = Sunday.
static func weekday(day_key: int) -> int:
	# The engine counts from Sunday = 0.
	return (Time.get_date_dict_from_unix_time(_noon_unix(day_key)).weekday + 6) % 7


## Day key of the Monday that starts the week of `day_key`.
static func monday_of(day_key: int) -> int:
	return days_before(day_key, weekday(day_key))


## Whole days from 1970-01-01 to `day_key`.
static func day_number(day_key: int) -> int:
	return _noon_unix(day_key) / 86400


static func _noon_unix(day_key: int) -> int:
	return Time.get_unix_time_from_datetime_dict(
		{"year": day_key / 10000, "month": day_key / 100 % 100, "day": day_key % 100, "hour": 12})


## True when the data stored for `stored` is newer than a result of `day`, so a
## match that finished late must leave it alone. A stored day after `today`
## means the clock was set back since: it does not count.
static func is_superseded(stored: int, day: int, today: int) -> bool:
	return stored > day and stored <= today


## Streak after a finished Daily of `day`, as {"last", "streak"}; empty when
## the stored values must stay as they are.
static func streak_after(last: int, streak: int, day: int, today: int) -> Dictionary:
	if last == day or is_superseded(last, day, today):
		return {}
	return {"last": day, "streak": streak + 1 if last == days_before(day, 1) else 1}
