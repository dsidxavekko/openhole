class_name WeatherRules
extends RefCounted
## One weather per match. It is rolled from the match seed, so the same seed
## (and a shared challenge code) always brings the same weather.

enum Kind { CLEAR, FOG, RAIN, WIND }

## i18n keys for the notice shown at the start of a non-clear match.
const NAMES := ["", "WEATHER_FOG", "WEATHER_RAIN", "WEATHER_WIND"]

## Upper bounds of the roll for CLEAR, FOG, RAIN and WIND: clear is common,
## every other weather shows up in about one match in ten.
const ROLL_EDGES := [0.7, 0.8, 0.9, 1.0]

## Rain is off until it looks better: its rolls give clear weather, so the other
## seeds keep theirs. `--weather=rain` still shows it.
const RAIN_ENABLED := false

const FOG_DENSITY := 0.004
const RAIN_FOG_DENSITY := 0.0015
const WIND_TRAFFIC := 1.35
const RAIN_SUN := 0.6
const FOG_SUN := 0.75
const RAIN_AMOUNT := 260


static func seed_roll(seed_value: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("weather:%d" % seed_value)
	return rng.randf()


## Dev flag `--weather=fog|rain|wind`: the kind for a screenshot, else clear.
static func forced(name: String) -> int:
	var names := ["clear", "fog", "rain", "wind"]
	return names.find(name) if names.has(name) else Kind.CLEAR


static func kind_for(roll: float) -> int:
	for i in ROLL_EDGES.size():
		if roll < ROLL_EDGES[i]:
			return Kind.CLEAR if i == Kind.RAIN and not RAIN_ENABLED else i
	return Kind.WIND


## Multiplier for car speed: the wind carries the traffic along.
static func traffic_scale(kind: int) -> float:
	return WIND_TRAFFIC if kind == Kind.WIND else 1.0


## Multiplier for the sun's energy under a cloudy sky.
static func sun_scale(kind: int) -> float:
	match kind:
		Kind.RAIN:
			return RAIN_SUN
		Kind.FOG:
			return FOG_SUN
	return 1.0
