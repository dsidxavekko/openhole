class_name ThemePalettes
extends RefCounted
## Per-theme colour palettes: pure data with one lookup, no nodes and no
## autoloads, so it stays testable headless (like the rest of scripts/core).
## CityGen picks spec colours from here; EdibleFactory turns them into model
## tints (a tint MULTIPLIES the model's own colours, so Color.WHITE keeps the
## stock Kenney look). Palette lists may be any size: CityGen maps a fixed
## number of rng draws onto them, so the layout for a given seed never depends
## on the palette contents.

## City: muted pastels over the neutral commercial colormap.
const BUILDING_CITY := [Color("d8c3a5"), Color("8e8d8a"), Color("e98074"), Color("a3bcb6"),
	Color("c9ada7"), Color("f2e9e4"), Color("9a8c98"), Color("b5c99a")]
## More wall colours per theme (the "more" key). CityGen can only reach the
## first eight of a list with its fixed draws; vary() adds these by position.
const MORE_CITY := [Color("7fb3c8"), Color("e8b04a"), Color("c8553d"), Color("6f9f7f"),
	Color("e6a4b4"), Color("7d86b8"), Color("f4d9a0"), Color("5f8f9a"), Color("b98bc0"), Color("d98c5f")]
const MORE_MEXICO := [Color("e8748a"), Color("5fb0b0"), Color("f0b840"), Color("c8553d"),
	Color("7f9fd0"), Color("a8c070"), Color("e89060"), Color("c890c0")]
const MORE_WINTER := [Color("8fb8c8"), Color("c89a9a"), Color("9a9fc8"), Color("d8c8a8"),
	Color("8fb0a0"), Color("b8a8c8")]
const MORE_RAILWAY := [Color("8f4a3a"), Color("d8a050"), Color("6f8a98"), Color("98a070"),
	Color("b07888"), Color("e8d8b8")]
const MORE_PORT := [Color("3f7f8f"), Color("d8a040"), Color("8f3f3a"), Color("5a8a68"),
	Color("b8c8d0"), Color("7a7fa0")]

## Suburban houses are colourful out of the box: stock white, no tint.
const HOUSE_STOCK := [Color.WHITE]
## Street vehicles: bikes are primitives coloured directly; the drawn colour
## of cars is dead (their models take the car_tint wash instead).
const CAR_CITY := [Color("e63946"), Color("f1fa8c"), Color("457b9d"), Color("f4a261"),
	Color("2a9d8f"), Color("ffffff"), Color("222222"), Color("8e44ad")]
## Drawn for rng parity only; person models use person_tint.
const SHIRT_CITY := [Color("e76f51"), Color("264653"), Color("e9c46a"), Color("06d6a0"),
	Color("118ab2"), Color("ef476f")]

## Mexico City: sand, terracotta and ochre, plus a warm dust wash on everything.
const BUILDING_MEXICO := [Color("f2c193"), Color("e8a97d"), Color("f0d6b0"), Color("d99a70"),
	Color("efcaa0"), Color("e0b48c")]
const CAR_MEXICO := [Color("c25b3a"), Color("d9a45b"), Color("8a9a6b"), Color("e8d5b0"),
	Color("5d4a3a"), Color("b8b0a0"), Color("a34a2e"), Color("e0c9a0")]

## Winter: frosted pastels, a cool wash on everything.
const BUILDING_WINTER := [Color("c5d3e0"), Color("a9b8c9"), Color("e4ebf2"), Color("8fa3b8"),
	Color("d6dde6"), Color("b7c4d1")]
const CAR_WINTER := [Color("c1121f"), Color("e9ecef"), Color("2b4a6f"), Color("adb5bd"),
	Color("1d3557"), Color("f1faee"), Color("495057"), Color("e76f51")]

## Railway: brick, ochre and soot, a faint warm wash.
const BUILDING_RAILWAY := [Color("c97b5a"), Color("a8553f"), Color("d9b38c"), Color("8c8f94"),
	Color("b9a28a"), Color("e3cfa8"), Color("7d8a78"), Color("c4906c")]

const CITY := {
	"building": BUILDING_CITY,
	"more": MORE_CITY,
	"house": HOUSE_STOCK,
	"car": CAR_CITY,
	"shirt": SHIRT_CITY,
	"car_tint": Color.WHITE,
	"person_tint": Color.WHITE,
	"prop_tint": Color.WHITE,
	"hydrant": Color("d62828"),
	"trash": Color("3a5a40"),
	"mailbox": Color("1d4ed8"),
}
## The suburb layout does the work there, the dim light does it at night:
## both keep the city palette.
const SUBURB := CITY
const NIGHT := CITY
const MEXICO := {
	"building": BUILDING_MEXICO,
	"more": MORE_MEXICO,
	"car": CAR_MEXICO,
	"shirt": SHIRT_CITY,
	"car_tint": Color(1.0, 0.84, 0.62),
	"person_tint": Color(1.0, 0.88, 0.68),
	"prop_tint": Color(1.0, 0.93, 0.78),
	"hydrant": Color("d62828"),
	"trash": Color("3a5a40"),
	"mailbox": Color("b3541e"),
}
const WINTER := {
	"building": BUILDING_WINTER,
	"more": MORE_WINTER,
	"house": HOUSE_STOCK,
	"car": CAR_WINTER,
	"shirt": SHIRT_CITY,
	"car_tint": Color(0.9, 0.95, 1.0),
	"person_tint": Color(0.92, 0.96, 1.0),
	"prop_tint": Color(0.93, 0.96, 1.0),
	"hydrant": Color("d62828"),
	"trash": Color("3a5a40"),
	"mailbox": Color("1d4ed8"),
}
const RAILWAY := {
	"building": BUILDING_RAILWAY,
	"more": MORE_RAILWAY,
	"house": HOUSE_STOCK,
	"car": CAR_CITY,
	"shirt": SHIRT_CITY,
	"car_tint": Color(0.97, 0.93, 0.87),
	"person_tint": Color(0.98, 0.95, 0.9),
	"prop_tint": Color(0.95, 0.91, 0.85),
	"hydrant": Color("d62828"),
	"trash": Color("3a5a40"),
	"mailbox": Color("1d4ed8"),
}


## Port: corrugated reds, slate blues and concrete greys under a sea light.
const BUILDING_PORT := [Color("b5533c"), Color("8f9ba6"), Color("5f7f99"), Color("c9763f"),
	Color("a7adb3"), Color("7a4a3a"), Color("6d8a80"), Color("d8d2c4")]
const PORT := {
	"building": BUILDING_PORT,
	"more": MORE_PORT,
	"house": HOUSE_STOCK,
	"car": CAR_CITY,
	"shirt": SHIRT_CITY,
	"car_tint": Color(0.93, 0.96, 1.0),
	"person_tint": Color(1.0, 0.86, 0.62),
	"prop_tint": Color(0.93, 0.95, 0.97),
	"hydrant": Color("d62828"),
	"trash": Color("3a5a40"),
	"mailbox": Color("1d4ed8"),
}


## Airport: the pale whites and blues of hotels and offices by the runway.
const BUILDING_AIRPORT := [Color("d9dee5"), Color("9fb4c9"), Color("c2c9d1"), Color("7f9bb8"),
	Color("e8e2d4"), Color("aebbc4"), Color("8da8b5"), Color("cfc3ae")]
const AIRPORT := {
	"building": BUILDING_AIRPORT,
	"house": HOUSE_STOCK,
	"car": CAR_CITY,
	"shirt": SHIRT_CITY,
	"car_tint": Color.WHITE,
	"person_tint": Color.WHITE,
	"prop_tint": Color.WHITE,
	"hydrant": Color("d62828"),
	"trash": Color("3a5a40"),
	"mailbox": Color("1d4ed8"),
}


## `theme` is a GameState.MapTheme value (kept as int so core stays autoload-free).
static func for_theme(theme: int) -> Dictionary:
	match theme:
		1: return SUBURB
		2: return NIGHT
		3: return MEXICO
		4: return WINTER
		5: return RAILWAY
		6: return PORT
		7: return AIRPORT
		_: return CITY


## The wall colour `c` drawn by CityGen, or for about half of the buildings one
## of the theme's extra colours. Depends on the position only: no rng draws.
static func vary(c: Color, palette: Dictionary, p: Vector3) -> Color:
	var more: Array = palette.get("more", [])
	var h := absi(hash(Vector2i(roundi(p.x * 10.0), roundi(p.z * 10.0))))
	if more.is_empty() or h % 100 >= 55:
		return c
	return more[(h / 100) % more.size()]


## A double-sided copy of `m` with the palette tint applied; the source is
## never changed. Debris chunks use this so a painted building does not pop
## back to the stock Kenney colours when it breaks.
static func chunk_material(m: Material, tint: Color) -> Material:
	if m == null:
		return null
	var c := m.duplicate() as Material
	if c is BaseMaterial3D:
		(c as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
		if tint != Color.WHITE:
			(c as BaseMaterial3D).albedo_color = (c as BaseMaterial3D).albedo_color * tint
	return c
