class_name ViewRules
extends RefCounted
## Which tall things stand between the camera and the player.

## Lower things cannot hide the hole from the steep camera for long.
const MIN_TOP := 5.0
## Slack around a box: the wider one keeps a ghost from flickering at the edge.
const ENTER_MARGIN := 0.3
const LEAVE_MARGIN := 1.5
## A box this close to the camera counts as surrounding it.
const EYE_MARGIN := 2.0


## True when a box standing on `rect` (x, z) up to `top` hides `focus` from
## `eye`, or when the eye is inside it. `ghosted`: it is see-through already.
static func hides(rect: Rect2, top: float, eye: Vector3, focus: Vector3, ghosted := false) -> bool:
	if top < MIN_TOP:
		return false
	var box := AABB(Vector3(rect.position.x, 0.0, rect.position.y), Vector3(rect.size.x, top, rect.size.y))
	if box.grow(EYE_MARGIN + (LEAVE_MARGIN if ghosted else 0.0)).has_point(eye):
		return true
	return box.grow(LEAVE_MARGIN if ghosted else ENTER_MARGIN).intersects_segment(eye, focus) != null


## Half size of the ground the match camera can see around the player: `dist` is
## the camera distance, `aspect` width / height of the screen. Rounded up.
static func ground_reach(dist: float, aspect: float) -> Vector2:
	return Vector2(dist * maxf(0.67 * aspect, 0.35), dist * 0.75)
