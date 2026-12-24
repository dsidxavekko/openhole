class_name DebrisRules
extends RefCounted
## Pure rules for breaking things into chunks (see Demolition).

## Downward slack (m) allowed between two chunks that still count as stacked:
## Voronoi chunks of one building pile up loosely and touch faces, so the top of
## a lower chunk may sit slightly under the bottom of the one above it. It must
## stay small: a big value links chunks that are far apart in the pile.
const GAP_SLACK := 0.45
## A chunk with its bottom lower than this lies on the ground.
const GROUND_BOTTOM := 0.4


static func breakable_kind(kind: String, size: Vector3) -> bool:
	match kind:
		"building", "house", "bus", "rock":
			return true
		"tree":
			return size.y >= 4.0
	return false


static func piece_count(kind: String, size: Vector3) -> int:
	match kind:
		"building":
			return clampi(roundi(pow(size.x * size.y * size.z, 1.0 / 3.0) * 0.85), 8, 16)
		"house":
			return 8
		"tree":
			return 3
	return 4


## Splits `total` points between chunks by volume; the shares always add up to
## `total` exactly. Every chunk gets at least one point when there are enough,
## otherwise some chunks are worth nothing.
static func split_points(total: int, volumes: PackedFloat64Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	var count := volumes.size()
	if count == 0:
		return out
	var sum := 0.0
	for v in volumes:
		sum += v
	var base := 1 if total >= count else 0
	var rest := total - base * count
	var left := rest
	var fraction := PackedFloat64Array()
	for v in volumes:
		var exact := rest * (v / sum if sum > 0.0 else 1.0 / count)
		var whole := floori(exact)
		out.append(base + whole)
		fraction.append(exact - whole)
		left -= whole
	# Rounding leftovers go one by one to the chunks that lost the most.
	while left > 0:
		var best := 0
		for i in range(1, count):
			if fraction[i] > fraction[best]:
				best = i
		out[best] += 1
		fraction[best] -= 1.0
		left -= 1
	return out


## Who holds up whom: a chunk supports the ones resting on it (just above it
## and overlapping from above). Chunks on the ground are grounded.
static func link_supports(pieces: Array[Edible]) -> void:
	for d in pieces:
		d.grounded = d.position.y - d.height * 0.5 < GROUND_BOTTOM
	for a in pieces:
		for c in pieces:
			if a == c or not _is_below(a, c):
				continue
			var lo_top := a.position.y + a.height * 0.5
			var c_bottom := c.position.y - c.height * 0.5
			var flat := Vector2(a.position.x - c.position.x, a.position.z - c.position.z).length()
			# Neighbours that are not quite touching still count: Voronoi chunks of
			# one building pile up loosely and only touch faces. The slack is small,
			# so a chunk hanging high above a lower one is not mistaken for resting
			# on it (that was the reason whole upper floors stayed up in mid-air).
			if flat >= (a.extent + c.extent) * 0.5:
				continue
			if lo_top > c_bottom - GAP_SLACK:
				link(a, c)
	for d in pieces:
		# Nothing below it at all (an overhang): the building holds it.
		if not d.grounded and d.supporters == 0:
			d.grounded = true


static func link(lower: Edible, upper: Edible) -> void:
	lower.supports.append(upper)
	upper.held_by.append(lower)
	upper.supporters += 1


## Forgets everything that held `d` up, on both sides.
static func unlink_holders(d: Edible) -> void:
	for item in d.held_by:
		if is_instance_valid(item):
			item.supports.erase(d)
	d.held_by.clear()
	d.supporters = 0


## Centre of a chunk's box, wherever and however it has come to lie.
static func bounds_center(e: Edible) -> Vector3:
	return e.transform * e.box_center


## Half size of the world-aligned box around a chunk that may be tumbled.
static func half_bounds(e: Edible) -> Vector3:
	var b := e.transform.basis
	var half := e.size * 0.5
	return b.x.abs() * half.x + b.y.abs() * half.y + b.z.abs() * half.z


static func on_ground(e: Edible) -> bool:
	return bounds_center(e).y - half_bounds(e).y < GROUND_BOTTOM


## Does `upper`, as it lies now, rest on `lower`? The same test as
## link_supports(), but for chunks that have moved and turned since the split.
static func rests_on(upper: Edible, lower: Edible) -> bool:
	var u := bounds_center(upper)
	var l := bounds_center(lower)
	if is_equal_approx(u.y, l.y) or l.y > u.y:
		return false
	var uh := half_bounds(upper)
	var lh := half_bounds(lower)
	var reach := maxf(uh.x, uh.z) + maxf(lh.x, lh.z)
	if Vector2(u.x - l.x, u.z - l.z).length_squared() >= reach * reach:
		return false
	return l.y + lh.y > u.y - uh.y - GAP_SLACK


## True when `a` sits below `c`; chunks at the same height never hold each other.
static func _is_below(a: Edible, c: Edible) -> bool:
	if is_equal_approx(a.position.y, c.position.y):
		return false
	return a.position.y < c.position.y
