class_name PaintJobs
extends RefCounted
## More colours for cars and suburban houses at no extra cost. The parts of a
## Kenney model take their colour from swatches of one small atlas, so moving
## the UVs of the body to another swatch repaints just the body: glass, wheels
## and lights stay, and so do the material and the texture. The choice comes
## from the position, like the choice of the model: the same seed looks the same.

## The atlases are 8 swatch pairs (plain and gradient) wide and 4 rows high.
const GRID := Vector2(8, 4)

const CAR_COLORS: Array[Vector2i] = [
	Vector2i(6, 1), Vector2i(7, 1), Vector2i(3, 1), Vector2i(4, 1), Vector2i(5, 1),  # red, blue, green, amber, orange
	Vector2i(6, 2), Vector2i(5, 2), Vector2i(1, 2), Vector2i(4, 2),                  # white, silver, black, graphite
	Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3), Vector2i(7, 3), Vector2i(1, 3),  # deep blue, teal, lavender, rose, yellow
	Vector2i(1, 1), Vector2i(0, 1), Vector2i(0, 0), Vector2i(1, 0),                  # sand, brown, sky, purple
]
## Swatch of the body per car. Taxis, police and service vehicles keep theirs.
const CAR_BODY := {
	"sedan": Vector2i(6, 1), "sedan-sports": Vector2i(6, 1), "hatchback-sports": Vector2i(3, 1),
	"suv": Vector2i(3, 1), "suv-luxury": Vector2i(4, 1), "van": Vector2i(7, 1), "truck": Vector2i(3, 1),
}
## Colours in use per car model: every one is a mesh of its own.
const PER_CAR := 9

const HOUSE_ROOF := Vector2i(0, 1)
const HOUSE_WALL := Vector2i(3, 2)
## [roof, wall] swatches of the suburban atlas.
const HOUSES := [
	[Vector2i(0, 1), Vector2i(3, 2)],  # stock: green, white
	[Vector2i(3, 1), Vector2i(7, 2)],  # red, cream
	[Vector2i(4, 1), Vector2i(3, 2)],  # blue, white
	[Vector2i(5, 2), Vector2i(6, 2)],  # brown, peach
	[Vector2i(2, 3), Vector2i(5, 1)],  # clay, pale blue
	[Vector2i(1, 2), Vector2i(7, 2)],  # dark, cream
	[Vector2i(2, 1), Vector2i(3, 2)],  # orange, white
	[Vector2i(6, 1), Vector2i(2, 2)],  # purple, silver
	[Vector2i(1, 2), Vector2i(3, 3)],  # dark, salmon
	[Vector2i(5, 2), Vector2i(1, 1)],  # brown, yellow
]
## Paints in use per house model: each one also needs its own chunk meshes.
const PER_HOUSE := 4


static func _name(path: String) -> String:
	return path.get_file().get_basename()


static func _is_house(path: String) -> bool:
	return path.contains("suburban/building-type-")


## How many looks the model at `path` has; 1 = only the stock one.
static func count(path: String) -> int:
	if _is_house(path):
		return PER_HOUSE
	return PER_CAR if path.contains("/cars/") and CAR_BODY.has(_name(path)) else 1


## The look for the model at `path` standing at `p`, 0 .. count - 1.
static func pick(path: String, p: Vector3) -> int:
	return posmod(hash(Vector2i(roundi(p.x * 10.0), roundi(p.z * 10.0))), count(path))


## Swatches to exchange for look `paint`: [[from, to], ...].
static func swaps(path: String, paint: int) -> Array:
	var n := count(path)
	if n == 1:
		return []
	# Every model starts elsewhere in the list, so together they use all of it.
	if _is_house(path):
		var first := _name(path).unicode_at(_name(path).length() - 1) * 3
		var look: Array = HOUSES[(first + paint * 3) % HOUSES.size()]
		return [[HOUSE_ROOF, look[0]], [HOUSE_WALL, look[1]]]
	var start := CAR_BODY.keys().find(_name(path)) * 5
	return [[CAR_BODY[_name(path)], CAR_COLORS[(start + paint * 2) % CAR_COLORS.size()]]]


## `uvs` with the swatches of look `paint` exchanged.
static func repaint(uvs: PackedVector2Array, path: String, paint: int) -> PackedVector2Array:
	var list := swaps(path, paint)
	if list.is_empty():
		return uvs
	var out := uvs.duplicate()
	for i in uvs.size():
		var at := Vector2i((uvs[i] * GRID).floor())
		for swap in list:
			if at == swap[0]:
				out[i] = uvs[i] + Vector2(swap[1] - swap[0]) / GRID
				break
	return out
