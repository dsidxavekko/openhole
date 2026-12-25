class_name Perks
extends RefCounted
## Optional perk the player picks before a match (never bots). Pure data.
## A new perk is one more entry at the end of LIST plus its two strings; a new
## kind of number also needs a reader here and a hook in MatchPerk.

const NONE := "none"
## `shift_bonus`: extra seconds of Shift. `start_level`: level at the start.
## `magnet_reach` / `magnet_pull`: factors on the hole's own weak pull (the
## Magnet bonus is stronger than both and does not stack with them).
const LIST := [
	{"id": NONE, "name": "PERK_NONE", "desc": "PERK_NONE_DESC"},
	{"id": "shift", "name": "PERK_SHIFT", "desc": "PERK_SHIFT_DESC", "shift_bonus": 1.0},
	{"id": "level", "name": "PERK_LEVEL", "desc": "PERK_LEVEL_DESC", "start_level": 2},
	{"id": "magnet", "name": "PERK_MAGNET", "desc": "PERK_MAGNET_DESC", "magnet_reach": 1.6, "magnet_pull": 1.5},
]


## The entry for `id`; an unknown id (old or edited save) is no perk.
static func get_perk(id: String) -> Dictionary:
	for p: Dictionary in LIST:
		if p.id == id:
			return p
	return LIST[0]


static func valid(id: String) -> String:
	return get_perk(id).id


static func shift_bonus(id: String) -> float:
	return get_perk(id).get("shift_bonus", 0.0)


static func start_level(id: String) -> int:
	return get_perk(id).get("start_level", 1)


static func magnet_reach(id: String) -> float:
	return get_perk(id).get("magnet_reach", 1.0)


static func magnet_pull(id: String) -> float:
	return get_perk(id).get("magnet_pull", 1.0)


## Perk matches keep their own records, so the plain ones (they unlock skins
## and achievements) stay comparable.
static func record_key(base: String, id: String) -> String:
	var perk := valid(id)
	return base if perk == NONE else "%s_perk_%s" % [base, perk]


## Battle wins unlock skins and achievements: only matches without a perk count.
static func counts_for_wins(id: String) -> bool:
	return valid(id) == NONE
