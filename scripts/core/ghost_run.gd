class_name GhostRun
extends RefCounted
## A recorded run on one city: the player's position, radius and city percent
## several times a second, and the file that keeps the best runs.
##
## The file is a header (magic, version, run count) followed by the runs, newest
## first, each as length, checksum and payload. Anything that does not check out
## is skipped, so a damaged or foreign file only costs the ghost.

const STEP := 0.2
const SAMPLE_BYTES := 8
const MAX_SAMPLES := 6000
## Runs kept: random Solo cities must not push out the Daily ones.
const KEEP_SOLO := 8
const KEEP_DAILY := 3
const MAGIC := 0x4847484F  # "OHGH"
const VERSION := 1
const MAX_FILE := 1 << 20
const POS_UNIT := 0.02
const FINE_UNIT := 0.01

var key := ""
var duration := 0.0
var final_percent := 0.0
var _data := PackedByteArray()
var _count := 0


## Identifies the exact city: everything that changes what there is to eat or
## for how long. `mode_key` is the record key ("solo", "daily_<date>").
static func city_key(mode_key: String, seed_value: int, theme: int, blocks: int, match_time: float) -> String:
	return "%s|%d|%d|%d|%d" % [mode_key, seed_value, theme, blocks, roundi(match_time)]


func count() -> int:
	return _count


## Records every sample due by `elapsed` seconds.
func record(elapsed: float, x: float, z: float, radius: float, percent: float) -> void:
	while _count < MAX_SAMPLES - 1 and elapsed >= _count * STEP:
		_add(x, z, radius, percent)


## Closes the run with the state at its last moment.
func finish(elapsed: float, x: float, z: float, radius: float, percent: float) -> void:
	record(elapsed - 0.001, x, z, radius, percent)
	_add(x, z, radius, percent)
	duration = minf(elapsed, (_count - 1) * STEP)
	final_percent = clampf(percent, 0.0, 100.0)


func _add(x: float, z: float, radius: float, percent: float) -> void:
	var at := _count * SAMPLE_BYTES
	if at >= _data.size():
		# Grow by a minute at a time instead of on every sample.
		_data.resize(at + 300 * SAMPLE_BYTES)
	_data.encode_s16(at, clampi(roundi(x / POS_UNIT), -32768, 32767))
	_data.encode_s16(at + 2, clampi(roundi(z / POS_UNIT), -32768, 32767))
	_data.encode_u16(at + 4, clampi(roundi(radius / FINE_UNIT), 0, 65535))
	_data.encode_u16(at + 6, clampi(roundi(percent / FINE_UNIT), 0, 10000))
	_count += 1


## State at sample `i` as a Vector4 of (world x, world z, radius, percent).
func sample(i: int) -> Vector4:
	var at := clampi(i, 0, _count - 1) * SAMPLE_BYTES
	return Vector4(_data.decode_s16(at) * POS_UNIT, _data.decode_s16(at + 2) * POS_UNIT,
		_data.decode_u16(at + 4) * FINE_UNIT, _data.decode_u16(at + 6) * FINE_UNIT)


## Interpolated state `t` seconds into a finished run; the ends are held.
func state_at(t: float) -> Vector4:
	if _count == 0:
		return Vector4.ZERO
	if t >= duration:
		return sample(_count - 1)
	var i := int(maxf(t, 0.0) / STEP)
	var from := i * STEP
	# The last sample sits at `duration`, which is usually off the grid.
	var to := minf((i + 1) * STEP, duration)
	return sample(i).lerp(sample(i + 1), clampf((t - from) / maxf(to - from, 0.001), 0.0, 1.0))


func encode() -> PackedByteArray:
	var name := key.to_utf8_buffer()
	var out := PackedByteArray()
	out.resize(2)
	out.encode_u16(0, name.size())
	out.append_array(name)
	var at := out.size()
	out.resize(at + 12)
	out.encode_float(at, duration)
	out.encode_float(at + 4, final_percent)
	out.encode_u32(at + 8, _count)
	out.append_array(_data.slice(0, _count * SAMPLE_BYTES))
	return out


## The run in `bytes`, or null if they do not describe one.
static func decode(bytes: PackedByteArray) -> GhostRun:
	if bytes.size() < 14:
		return null
	var at := 2 + bytes.decode_u16(0)
	if bytes.size() < at + 12:
		return null
	var run := GhostRun.new()
	run.duration = bytes.decode_float(at)
	run.final_percent = bytes.decode_float(at + 4)
	run._count = bytes.decode_u32(at + 8)
	if run._count < 2 or run._count > MAX_SAMPLES or bytes.size() != at + 12 + run._count * SAMPLE_BYTES:
		return null
	if not is_finite(run.duration) or run.duration <= (run._count - 2) * STEP - 0.01 \
			or run.duration > (run._count - 1) * STEP + 0.01:
		return null
	if not is_finite(run.final_percent) or run.final_percent < 0.0 or run.final_percent > 100.0:
		return null
	run.key = bytes.slice(2, at).get_string_from_utf8()
	run._data = bytes.slice(at + 12)
	return run


static func _checksum(bytes: PackedByteArray) -> int:
	# FNV-1a.
	var h := 0x811C9DC5
	for b in bytes:
		h = ((h ^ b) * 0x01000193) & 0xFFFFFFFF
	return h


static func pack(runs: Array[GhostRun]) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(8)
	out.encode_u32(0, MAGIC)
	out.encode_u16(4, VERSION)
	out.encode_u16(6, runs.size())
	for run in runs:
		var payload := run.encode()
		var head := PackedByteArray()
		head.resize(8)
		head.encode_u32(0, payload.size())
		head.encode_u32(4, _checksum(payload))
		out.append_array(head)
		out.append_array(payload)
	return out


static func unpack(bytes: PackedByteArray) -> Array[GhostRun]:
	var runs: Array[GhostRun] = []
	if bytes.size() < 8 or bytes.decode_u32(0) != MAGIC or bytes.decode_u16(4) != VERSION:
		return runs
	var at := 8
	for i in mini(bytes.decode_u16(6), KEEP_SOLO + KEEP_DAILY):
		if at + 8 > bytes.size():
			break
		var size := bytes.decode_u32(at)
		if size > bytes.size() - at - 8:
			break
		var payload := bytes.slice(at + 8, at + 8 + size)
		if _checksum(payload) == bytes.decode_u32(at + 4):
			var run := decode(payload)
			if run != null:
				runs.append(run)
		at += 8 + size
	return runs


static func load_all(path: String) -> Array[GhostRun]:
	var none: Array[GhostRun] = []
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_FILE:
		return none
	return unpack(file.get_buffer(file.get_length()))


static func find(path: String, city: String) -> GhostRun:
	for run in load_all(path):
		if run.key == city:
			return run
	return null


## `runs` with `run` in front, if it is the best for its city, within the caps.
## Empty when it is not.
static func with_run(runs: Array[GhostRun], run: GhostRun) -> Array[GhostRun]:
	var out: Array[GhostRun] = []
	for old in runs:
		if old.key == run.key and old.final_percent >= run.final_percent - 0.005:
			return out
	out.append(run)
	var daily := 1 if run.key.begins_with("daily") else 0
	var solo := 1 - daily
	for old in runs:
		if old.key == run.key:
			continue
		if old.key.begins_with("daily"):
			daily += 1
			if daily <= KEEP_DAILY:
				out.append(old)
		else:
			solo += 1
			if solo <= KEEP_SOLO:
				out.append(old)
	return out


## Stores `run` if it beats the kept one for its city; written atomically.
static func submit(path: String, run: GhostRun) -> bool:
	var runs := with_run(load_all(path), run)
	if runs.is_empty():
		return false
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(pack(runs))
	var ok := file.get_error() == OK
	file.close()
	return ok and DirAccess.rename_absolute(tmp, path) == OK
