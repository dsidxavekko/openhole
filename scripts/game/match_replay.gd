class_name MatchReplay
extends RefCounted
## Records the last few seconds around the player into fixed ring buffers and
## keeps a copy of the best moment (ReplayRules, MomentFinder) for the results
## screen. Only data is kept (meshes and transforms, never nodes), so things may
## be freed at any time. Saves nothing and changes nothing in the match.

const HOLE_STRIDE := 4   # x, z, radius, flags
const POSE_STRIDE := 8   # position, rotation quaternion, shrink
const ALIVE := 1
const SHIFTED := 2
const CROWNED := 4
## Ground beyond the screen edge that is still recorded.
const MARGIN := 6.0
## Standing things copied per tick: the whole screenful at once would be a hitch.
const COPY_PER_TICK := 60


## One thing that moved, broke or was swallowed lately.
class Track:
	var look: Array      # parts, see look_of()
	var born := -1.0e9
	var gone := 1.0e9
	var xf := Transform3D.IDENTITY
	var seen := 0.0


var game: Game
var finder := MomentFinder.new()
var time := 0.0
## The best moment so far (see _capture), empty when there is none.
var clip := {}
var player_node: ReplayPlayer = null

var _ring := FrameRing.new(ReplayRules.FRAMES)
var _times := PackedFloat32Array()
var _holes := PackedFloat32Array()
var _counts := PackedInt32Array()
var _ids := PackedInt64Array()
var _poses := PackedFloat32Array()
var _zone := PackedFloat32Array()
var _tracks := {}   # instance id -> Track
## The clip being made, and the standing things it still has to copy:
## instance id -> [thing, transform at that moment].
var _next := {}
var _todo := {}
var _since_frame := 0.0
var _since_prune := 0.0


func _init(match_game: Game) -> void:
	game = match_game


## Called every physics tick of a running match.
func step(delta: float) -> void:
	if game.attract:
		return
	time += delta
	_since_frame += delta
	if _since_frame >= 1.0 / ReplayRules.RATE - delta * 0.5:
		_since_frame = 0.0
		_record()
	if finder.due(time):
		_capture()
	elif not _next.is_empty():
		_copy_standing(COPY_PER_TICK)
	_since_prune += delta
	if _since_prune >= 1.0:
		_since_prune = 0.0
		_prune()


## `e` is about to be freed by `h` (null: the eater is gone).
func on_eaten(e: Edible, h: Hole, gained: int) -> void:
	if game.attract:
		return
	if h == game.player:
		var chunk := e.kind == "debris"
		finder.add(time, ReplayRules.bite(gained, e.whole_points if chunk else e.points, chunk))
	_copy_now(e)
	if _near(e.position):
		var t := _track(e)
		if t:
			t.gone = time
			t.xf = e.global_transform


## `e` falls apart into `pieces` and is about to be freed.
func on_break(e: Edible, pieces: Array[Edible]) -> void:
	if game.attract:
		return
	_copy_now(e)
	if not _near(e.position):
		return
	var t := _track(e)
	if t:
		t.gone = time
		t.xf = e.global_transform
	for d in pieces:
		var chunk := _track(d)
		if chunk:
			chunk.born = time
			chunk.xf = d.global_transform


## Call before the victim's points are halved.
func on_hole_eaten(a: Hole, b: Hole, shifted: bool, crowned: bool) -> void:
	if not game.attract and a == game.player:
		finder.add(time, ReplayRules.kill(b.points, shifted, crowned))


## The match is over: copy a moment that still waits for its tail.
func finish() -> void:
	if finder.pending():
		_capture()
	if not _next.is_empty():
		_copy_standing(_todo.size())


func has_clip() -> bool:
	return not clip.is_empty()


func playing() -> bool:
	return is_instance_valid(player_node)


func start() -> void:
	if playing() or not has_clip():
		return
	player_node = ReplayPlayer.new()
	player_node.setup(game, clip)
	game.add_child(player_node)


func stop() -> void:
	if playing():
		player_node.stop()


# --- Recording ---------------------------------------------------------------


func _reach() -> Vector2:
	return game.view_reach() + Vector2(MARGIN, MARGIN)


func _near(p: Vector3) -> bool:
	var reach := _reach()
	var at := game.player.position
	return absf(p.x - at.x) <= reach.x and absf(p.z - at.z) <= reach.y


func _record() -> void:
	if _times.is_empty():
		var n := _ring.capacity
		_times.resize(n)
		_counts.resize(n)
		_zone.resize(n)
		_holes.resize(n * Game.MAX_HOLES * HOLE_STRIDE)
		_ids.resize(n * ReplayRules.MAX_ACTORS)
		_poses.resize(n * ReplayRules.MAX_ACTORS * POSE_STRIDE)
	var s := _ring.push()
	_times[s] = time
	_zone[s] = game.zone_radius
	var base := s * Game.MAX_HOLES * HOLE_STRIDE
	for i in mini(game.holes.size(), Game.MAX_HOLES):
		var h := game.holes[i]
		var flags := 0
		if h.alive:
			flags = ALIVE | (SHIFTED if h.is_shifted() else 0) | (CROWNED if h.has_crown() else 0)
		_holes[base + i * HOLE_STRIDE] = h.position.x
		_holes[base + i * HOLE_STRIDE + 1] = h.position.z
		_holes[base + i * HOLE_STRIDE + 2] = h.radius
		_holes[base + i * HOLE_STRIDE + 3] = flags
	_counts[s] = 0
	# Only what may move: standing things are in the snapshot of the clip.
	var reach := _reach()
	var at := game.player.position
	for e in game.falling:
		_put(s, e, reach, at)
	for e in game.awake:
		if is_instance_valid(e) and e.falling_into == null:
			_put(s, e, reach, at)
	for e in game.traffic.movers:
		_put(s, e, reach, at)
	if game.train:
		for car in game.train._cars:
			if is_instance_valid(car) and car.moving:
				_put(s, car, reach, at)
	var truck := game.events._truck
	if is_instance_valid(truck) and truck.moving:
		_put(s, truck, reach, at)


## Records the pose of `e` in slot `s` when it is within `reach` of the player.
func _put(s: int, e: Variant, reach: Vector2, at: Vector3) -> void:
	var n := _counts[s]
	if n >= ReplayRules.MAX_ACTORS or not is_instance_valid(e):
		return
	var thing := e as Edible
	var p := thing.position
	if absf(p.x - at.x) > reach.x or absf(p.z - at.z) > reach.y:
		return
	var t := _track(thing)
	if t == null:
		return
	t.seen = time
	var i := s * ReplayRules.MAX_ACTORS + n
	_ids[i] = thing.get_instance_id()
	var q := thing.quaternion
	var o := i * POSE_STRIDE
	_poses[o] = p.x
	_poses[o + 1] = p.y
	_poses[o + 2] = p.z
	_poses[o + 3] = q.x
	_poses[o + 4] = q.y
	_poses[o + 5] = q.z
	_poses[o + 6] = q.w
	_poses[o + 7] = 1.0 if thing.falling_into == null else _shrink(thing)
	_counts[s] = n + 1


## How much Game._scale_meshes has shrunk a sinking thing.
static func _shrink(e: Edible) -> float:
	for c in e.get_children():
		if c is Node3D and c.has_meta("base_scale"):
			var base: Vector3 = c.get_meta("base_scale")
			return (c as Node3D).scale.x / base.x if base.x != 0.0 else 1.0
	return 1.0


func _track(e: Edible) -> Track:
	var id := e.get_instance_id()
	var t: Track = _tracks.get(id)
	if t == null and _tracks.size() < ReplayRules.MAX_TRACKS:
		t = Track.new()
		t.look = look_of(e)
		t.xf = e.transform
		t.seen = time
		_tracks[id] = t
	return t


## What `e` looks like: [mesh, transform in the body, override material, shadow,
## visibility range] for every mesh of it.
func look_of(e: Edible) -> Array:
	var out := []
	# A ghosted building wears the see-through material: take the one it had.
	var ghosted: Array = game.see_through._ghosts.get(e, [])
	for c in e.get_children():
		_collect(c, Transform3D.IDENTITY, ghosted, out)
	return out


static func _collect(n: Node, parent: Transform3D, ghosted: Array, out: Array) -> void:
	if not n is Node3D or n is CollisionShape3D or not (n as Node3D).visible:
		return
	var xf := (n as Node3D).transform
	if n.has_meta("base_scale"):
		xf.basis = Basis(xf.basis.get_rotation_quaternion()).scaled_local(n.get_meta("base_scale"))
	xf = parent * xf
	var mi := n as MeshInstance3D
	if mi and mi.mesh:
		var material := mi.material_override
		for pair in ghosted:
			if pair[0] == mi:
				material = pair[1]
		out.append([mi.mesh, xf, material, mi.cast_shadow, mi.visibility_range_end])
	for c in n.get_children():
		_collect(c, xf, ghosted, out)


func _prune() -> void:
	var cutoff := time - ReplayRules.WINDOW - 0.5
	for id in _tracks.keys():
		var t: Track = _tracks[id]
		var last := t.gone if t.gone < 1.0e8 else maxf(t.seen, t.born)
		if last < cutoff:
			_tracks.erase(id)


# --- The kept clip -----------------------------------------------------------


## Copies the recording and the standing city around it. Happens only when a
## clearly better moment has ended.
func _capture() -> void:
	if _ring.count < int(ReplayRules.RATE):
		return
	finder.take()
	var times := PackedFloat32Array()
	var holes := PackedFloat32Array()
	var counts := PackedInt32Array()
	var ids := PackedInt64Array()
	var poses := PackedFloat32Array()
	var zone := PackedFloat32Array()
	var hole_block := Game.MAX_HOLES * HOLE_STRIDE
	var pose_block := ReplayRules.MAX_ACTORS * POSE_STRIDE
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var radius := 0.0
	for i in _ring.count:
		var s := _ring.slot(i)
		times.append(_times[s])
		counts.append(_counts[s])
		zone.append(_zone[s])
		holes.append_array(_holes.slice(s * hole_block, (s + 1) * hole_block))
		ids.append_array(_ids.slice(s * ReplayRules.MAX_ACTORS, (s + 1) * ReplayRules.MAX_ACTORS))
		poses.append_array(_poses.slice(s * pose_block, (s + 1) * pose_block))
		# The player is the first hole.
		var p := Vector2(_holes[s * hole_block], _holes[s * hole_block + 1])
		lo = lo.min(p)
		hi = hi.max(p)
		radius = maxf(radius, _holes[s * hole_block + 2])

	var tracks := {}
	for id in _tracks:
		var t: Track = _tracks[id]
		if t.gone <= times[0]:
			continue
		var copy := Track.new()
		copy.look = t.look
		copy.born = t.born
		copy.gone = t.gone
		copy.xf = t.xf
		if t.gone >= 1.0e8:
			var e := instance_from_id(id) as Edible
			if e:
				copy.xf = e.transform
		tracks[id] = copy

	_todo.clear()
	var screen := game.get_viewport().get_visible_rect().size
	var reach := ViewRules.ground_reach(24.0 + radius * 5.5, screen.x / maxf(screen.y, 1.0))
	var from := game._cell_of(Vector3(lo.x - reach.x, 0, lo.y - reach.y))
	var to := game._cell_of(Vector3(hi.x + reach.x, 0, hi.y + reach.y))
	for x in range(from.x, to.x + 1):
		for z in range(from.y, to.y + 1):
			for e: Edible in game.grid.get(Vector2i(x, z), Game.NO_EDIBLES):
				var id := e.get_instance_id()
				if not tracks.has(id) and not e.is_queued_for_deletion():
					_todo[id] = [e, e.transform]

	var who := []
	for i in mini(game.holes.size(), Game.MAX_HOLES):
		var h := game.holes[i]
		who.append({"name": h.hole_name, "color": h.color, "pattern": h.pattern, "team": h.team})
	_next = {"times": times, "counts": counts, "zone": zone, "holes": holes, "ids": ids, "poses": poses,
		"tracks": tracks, "standing": [], "who": who, "score": finder.best}


## Copies up to `limit` of the queued standing things; the new clip replaces
## the older one once all are in.
func _copy_standing(limit: int) -> void:
	for id in _todo.keys().slice(0, limit):
		var item: Array = _todo[id]
		if is_instance_valid(item[0]):
			_add_standing(item[0], item[1])
		_todo.erase(id)
	if _todo.is_empty():
		clip = _next
		_next = {}


## `e` is about to be freed: a queued copy of it cannot wait.
func _copy_now(e: Edible) -> void:
	var id := e.get_instance_id()
	if _todo.has(id):
		_add_standing(e, _todo[id][1])
		_todo.erase(id)


func _add_standing(e: Edible, xf: Transform3D) -> void:
	_next.standing.append([look_of(e), xf, game._footprint(e), xf.origin.y + e.height * 0.5])


## Bytes of the fixed ring buffers.
func ring_bytes() -> int:
	return _times.size() * 4 + _counts.size() * 4 + _zone.size() * 4 + _holes.size() * 4 \
		+ _ids.size() * 8 + _poses.size() * 4
