class_name FrameRing
extends RefCounted
## Slot bookkeeping of a fixed ring buffer: the data lives in the owner's
## preallocated arrays, one block per slot.

var capacity := 0
var count := 0
var _head := 0


func _init(size: int) -> void:
	capacity = maxi(size, 1)


## The slot to write the next frame into (the oldest one once full).
func push() -> int:
	var s := _head
	_head = (_head + 1) % capacity
	count = mini(count + 1, capacity)
	return s


## Slot of the i-th oldest frame.
func slot(i: int) -> int:
	return posmod(_head - count + i, capacity)


func clear() -> void:
	count = 0
	_head = 0
