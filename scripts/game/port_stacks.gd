class_name PortStacks
extends RefCounted
## Hangs stacked things of the Port theme (upper containers, crane beams) on
## what holds them, with the same support links as debris, so they stay put
## until the thing below is eaten or knocked away.


## `bases` are the ground positions of the holders' specs, `placed` maps those to
## what was built there. False when a holder is missing: `e` must be dropped.
static func link(e: Edible, bases: Array, placed: Dictionary) -> bool:
	for p in bases:
		if not placed.has(p):
			return false
	for p in bases:
		var base: Edible = placed[p]
		base.supports.append(e)
		e.held_by.append(base)
	# Losing any one holder drops it.
	e.supporters = 1
	e.grounded = false
	return true
