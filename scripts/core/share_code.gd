class_name ShareCode
extends RefCounted
## A short text a player can paste to a friend. "OH2-C-123456-4159-0-1-7" means
## Classic on map seed 123456, 4159 points to beat, theme 0, difficulty 1, 7 bots.
## Solo scores are tenths of a percent of the city (652 = 65.2 %). Daily runs use
## mode D and the date as seed. A negative seed is written as "N5".
## The older "OH1-C-123456-4159" (no settings) still decodes.

const PREFIX := "OH2"
const MODES := ["C", "S", "B", "D", "T"]
## Game mode name (GameState.MODE_KEYS) per letter. A mode the game does not
## have yet is refused when the challenge starts.
const MODE_KEY_OF := {"C": "classic", "S": "solo", "B": "battle", "D": "solo", "T": "team"}
## Highest theme index a code may carry (Port); anything higher comes from a newer game.
const MAX_THEME := 6
## Themes that existed while OH1 codes were written: it fixes their Daily theme.
const OH1_THEMES := 6
const MAX_DIFFICULTY := 2
const MIN_BOTS := 3
const MAX_BOTS := 11
## Settings an OH1 code does not carry: the game's defaults.
const DEFAULT_THEME := 0
const DEFAULT_DIFFICULTY := 1
const DEFAULT_BOTS := 7
## Error keys (also i18n keys).
const ERR_INVALID := "CHALLENGE_INVALID"
const ERR_NEWER := "CHALLENGE_NEWER"
## Longest text searched for a code; anything further is ignored.
const MAX_TEXT := 1000


static func encode(mode_letter: String, map_seed: int, score: int, theme := DEFAULT_THEME,
		difficulty := DEFAULT_DIFFICULTY, bots := DEFAULT_BOTS) -> String:
	var seed_text := str(map_seed) if map_seed >= 0 else "N" + str(map_seed).substr(1)
	return "%s-%s-%s-%d-%d-%d-%d" % [PREFIX, mode_letter, seed_text, score, theme, difficulty, bots]


## {mode, seed, score, theme, difficulty, bots} from a code or a whole message
## that contains one; an empty dictionary when there is no valid code.
static func decode(text: String) -> Dictionary:
	var result := parse(text)
	return {} if result.has("error") else result


## Like decode(), but a failure is {"error": ERR_INVALID or ERR_NEWER}.
static func parse(text: String) -> Dictionary:
	var first_error := {"error": ERR_INVALID}
	var seen := false
	for code in find_codes(text):
		var result := _parse_code(code)
		if not result.has("error"):
			return result
		if not seen:
			first_error = result
			seen = true
	return first_error


## Everything in `text` that looks like a code, upper-cased, with the dashes and
## look-alike Cyrillic letters that keyboards and messengers put in fixed.
static func find_codes(text: String) -> PackedStringArray:
	var clean := text.left(MAX_TEXT).to_upper()
	for dash in ["\u2010", "\u2011", "\u2012", "\u2013", "\u2014", "\u2212"]:
		clean = clean.replace(dash, "-")
	# Cyrillic O, EN, ES, VE, TE.
	for pair in [["\u041e", "O"], ["\u041d", "H"], ["\u0421", "C"], ["\u0412", "B"], ["\u0422", "T"]]:
		clean = clean.replace(pair[0], pair[1])
	var regex := RegEx.create_from_string("(?<![A-Z0-9])OH[0-9]{1,3}-[A-Z](?:-N?[0-9]+)+(?![A-Z0-9])")
	var out := PackedStringArray()
	for found in regex.search_all(clean):
		out.append(found.get_string())
	return out


static func _parse_code(code: String) -> Dictionary:
	var invalid := {"error": ERR_INVALID}
	var parts := code.split("-")
	var version := parts[0].trim_prefix("OH").to_int()
	if version > 2:
		return {"error": ERR_NEWER}
	if version < 1 or parts[0] != "OH%d" % version or parts.size() != (4 if version == 1 else 7):
		return invalid
	var letter := parts[1]
	if not MODES.has(letter) or (version == 1 and letter == "T"):
		return invalid
	var negative := parts[2].begins_with("N")
	var map_seed := _number(parts[2].trim_prefix("N"))
	var score := _number(parts[3])
	if map_seed < 0 or score < 0 or score > 999999999:
		return invalid
	if negative:
		map_seed = -map_seed
	if (letter == "S" or letter == "D") and score > 1000:
		return invalid
	if letter == "D" and not is_date_key(map_seed):
		return invalid
	var theme := DEFAULT_THEME
	var difficulty := DEFAULT_DIFFICULTY
	var bots := DEFAULT_BOTS
	if version == 1:
		if letter == "D":
			theme = map_seed % OH1_THEMES
	else:
		theme = _number(parts[4])
		difficulty = _number(parts[5])
		bots = _number(parts[6])
		if theme < 0 or difficulty < 0 or bots < 0:
			return invalid
		if theme > MAX_THEME:
			return {"error": ERR_NEWER}
		if difficulty > MAX_DIFFICULTY or bots < MIN_BOTS or bots > MAX_BOTS:
			return invalid
	return {"mode": letter, "seed": map_seed, "score": score, "theme": theme,
		"difficulty": difficulty, "bots": bots}


## A plain non-negative integer that fits in 64 bits, or -1.
static func _number(text: String) -> int:
	if text.is_empty() or text.length() > 19:
		return -1
	for i in text.length():
		if text[i] < "0" or text[i] > "9":
			return -1
	var value := text.to_int()
	var digits := text.lstrip("0")
	return value if str(value) == ("0" if digits.is_empty() else digits) else -1


## True for a real calendar day written as YYYYMMDD.
static func is_date_key(key: int) -> bool:
	var year := key / 10000
	var month := key / 100 % 100
	var day := key % 100
	if year < 2000 or year > 9999 or month < 1 or month > 12 or day < 1:
		return false
	var leap := year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)
	var days: int = [31, 29 if leap else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1]
	return day <= days


## Letter for a game mode name (GameState.MODE_KEYS) and the Daily flag.
static func letter_for(mode_key: String, daily: bool) -> String:
	if daily:
		return "D"
	match mode_key:
		"solo":
			return "S"
		"battle":
			return "B"
		"team":
			return "T"
	return "C"


## The score a code carries: tenths of a percent in Solo, points otherwise.
static func score_of(solo: bool, percent: float, points: int) -> int:
	return int(round(snappedf(percent, 0.1) * 10.0)) if solo else points


## Human-readable score for the message that goes with the code.
static func score_text(mode_letter: String, score: int) -> String:
	if mode_letter == "S" or mode_letter == "D":
		return "%.1f%%" % (score / 10.0)
	return "%d" % score
