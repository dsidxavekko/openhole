class_name Cosmetics
extends RefCounted
## Cosmetic rewards besides skins: the trail behind the player's hole and the
## swallow effect. Saved by index, so new entries go at the end of a list only.

enum Trail { NONE, SPARKS, RIBBON, BUBBLES, RAINBOW }
enum Swallow { BURST, CONFETTI, STARS, RIPPLE, VORTEX }

## need: [record key, value]; an empty key means unlocked from the start.
const TRAILS := [
	{"name": "TRAIL_NONE", "need": ["", 0]},
	{"name": "TRAIL_SPARKS", "need": ["total_eaten", 250]},
	{"name": "TRAIL_RIBBON", "need": ["classic", 2000]},
	{"name": "TRAIL_BUBBLES", "need": ["solo", 10]},
	{"name": "TRAIL_RAINBOW", "need": ["matches", 25]},
]

const EFFECTS := [
	{"name": "FX_BURST", "need": ["", 0]},
	{"name": "FX_CONFETTI", "need": ["total_eaten", 1500]},
	{"name": "FX_STARS", "need": ["matches", 10]},
	{"name": "FX_RIPPLE", "need": ["battle_wins", 3]},
	{"name": "FX_VORTEX", "need": ["leaders_eaten", 3]},
]

const NEED_TEXT := {
	"classic": "NEED_CLASSIC",
	"solo": "NEED_SOLO",
	"battle_wins": "NEED_BATTLE_WINS",
	"total_eaten": "NEED_EATEN",
	"matches": "NEED_MATCHES",
	"leaders_eaten": "NEED_LEADERS",
}


## The entry at `i` of TRAILS or EFFECTS; an index out of range is clamped.
static func item(list: Array, i: int) -> Dictionary:
	return list[clampi(i, 0, list.size() - 1)]


## Pure check against a {record key: value} dictionary (testable without Save).
static func unlocked_with(list: Array, stats: Dictionary, i: int) -> bool:
	var need: Array = item(list, i).need
	return need[0] == "" or float(stats.get(need[0], 0)) >= float(need[1])


static func is_unlocked(list: Array, i: int) -> bool:
	return unlocked_with(list, current_stats(), i)


## Records from the Save autoload (looked up at runtime, like Skins).
static func current_stats() -> Dictionary:
	var out := {}
	var tree := Engine.get_main_loop() as SceneTree
	var save: Node = tree.root.get_node_or_null("Save") if tree else null
	for k in NEED_TEXT:
		out[k] = save.get_record(k) if save else 0.0
	return out


## Result lines ("New trail: ...") for everything `after` unlocks over `before`.
static func new_lines(before: Dictionary, after: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for group in [[TRAILS, "NEW_TRAIL"], [EFFECTS, "NEW_EFFECT"]]:
		var list: Array = group[0]
		for i in list.size():
			if unlocked_with(list, after, i) and not unlocked_with(list, before, i):
				out.append(TranslationServer.translate(group[1]) % TranslationServer.translate(list[i].name))
	return out


## Localised unlock condition with progress, e.g. "Solo: 10% of the city (4/10)".
static func need_text(list: Array, i: int, stats: Dictionary) -> String:
	var need: Array = item(list, i).need
	if need[0] == "":
		return ""
	var have := mini(floori(float(stats.get(need[0], 0))), need[1])
	return "%s (%d/%d)" % [TranslationServer.translate(NEED_TEXT[need[0]]) % need[1], have, need[1]]
