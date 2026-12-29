class_name ReplayPlayer
extends Node
## Plays a MatchReplay clip with visual stand-ins: the live match is paused and
## hidden, so no physics runs and nothing in it changes. Any tap, key or pad
## button returns to the results.

## Seconds the last frame stays.
const HOLD := 0.7
const GIF_FPS := 10.0
const GIF_WIDTH := 240
const GIF_MAX_FRAMES := 80
## Taps before this are ignored: the one that opened the replay must not close it.
const GRACE := 0.25
## A longer step between two frames is a respawn, not movement.
const TELEPORT := 8.0
const CAMERA_CLOSER := 0.85

var game: Game
var clip: Dictionary

var _world: Node3D
var _layer: CanvasLayer
var _badge: Control
var _buttons: Array[Button] = []
var _message: Label
var _hidden: Array[Node3D] = []
var _holes: Array[Hole] = []
## Per track: {node, born, gone, frames, offsets, cursor, shrink}.
var _actors: Array = []
## Tall standing things that may hide the player: {nodes, materials, rect, top, ghost}.
var _tall: Array = []
var _frame := 0
var _clock := 0.0
var _ghost_timer := 0.0
var _camera_was := Vector3.ZERO
var _paused_was := false
var _armed := false
var _stopped := false
var _exporting := false


func setup(p_game: Game, p_clip: Dictionary) -> void:
	game = p_game
	clip = p_clip
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_paused_was = get_tree().paused
	get_tree().paused = true
	_hide_match()
	_world = Node3D.new()
	_world.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_world)
	_build_standing()
	_build_actors()
	_build_holes()
	_build_overlay()
	_camera_was = game.camera.position
	game.camera.h_offset = 0.0
	game.camera.v_offset = 0.0
	_show_frame(0.0)
	_dev_screenshot()
	_dev_gif()


func duration() -> float:
	var times: PackedFloat32Array = clip.times
	return times[times.size() - 1] - times[0]


## `back` returns the focus to the results screen (not when leaving the match).
func stop(back := true) -> void:
	if _stopped:
		return
	_stopped = true
	for n in _hidden:
		if is_instance_valid(n):
			n.visible = true
	game.hud.visible = true
	game.camera.position = _camera_was
	get_tree().paused = _paused_was
	game.replay.player_node = null
	if back and is_instance_valid(game.hud.replay_button):
		game.hud.replay_button.grab_focus.call_deferred()
	queue_free()
	# Dev smoke run: `--autoplay --replay` ends with the replay.
	if GameState.autoplay and "--replay" in OS.get_cmdline_user_args():
		print("REPLAY_END seconds=%.1f actors=%d standing=%d score=%.0f" % [duration(), _actors.size(),
			(clip.standing as Array).size(), clip.score])
		if not _shot_wanted():
			get_tree().quit()


# --- Building ----------------------------------------------------------------


## Everything of the match but the light, the camera and the ground.
func _hide_match() -> void:
	for c in game.get_children():
		var n := c as Node3D
		if n == null or not n.visible or n == game.camera or n is Light3D or n is CollisionObject3D:
			continue
		if n is MeshInstance3D and (n as MeshInstance3D).material_override == game.ground_mat:
			continue
		n.visible = false
		_hidden.append(n)
	game.hud.visible = false


func _mesh(part: Array, xf: Transform3D, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = part[0]
	mi.material_override = part[2]
	mi.cast_shadow = part[3]
	mi.visibility_range_end = part[4]
	mi.transform = xf
	parent.add_child(mi)
	return mi


func _build_standing() -> void:
	for item in clip.standing:
		var nodes: Array[MeshInstance3D] = []
		var materials := []
		for part in item[0]:
			nodes.append(_mesh(part, item[1] * (part[1] as Transform3D), _world))
			materials.append(part[2])
		if item[3] > 3.0:
			_tall.append({"nodes": nodes, "materials": materials, "rect": item[2], "top": item[3], "ghost": false})


func _build_actors() -> void:
	var samples := {}   # id -> [frames, offsets]
	var ids: PackedInt64Array = clip.ids
	var counts: PackedInt32Array = clip.counts
	for f in counts.size():
		for n in counts[f]:
			var i := f * ReplayRules.MAX_ACTORS + n
			var id := ids[i]
			if not samples.has(id):
				samples[id] = [[], []]
			samples[id][0].append(f)
			samples[id][1].append(i * MatchReplay.POSE_STRIDE)
	for id in clip.tracks:
		var t: MatchReplay.Track = clip.tracks[id]
		var node := Node3D.new()
		node.transform = t.xf
		_world.add_child(node)
		for part in t.look:
			_mesh(part, part[1], node)
		var list: Array = samples.get(id, [[], []])
		_actors.append({"node": node, "look": t.look, "born": t.born, "gone": t.gone,
			"frames": PackedInt32Array(list[0]), "offsets": PackedInt32Array(list[1]), "cursor": 0,
			"shrink": 1.0, "here": true})


func _build_holes() -> void:
	for info in clip.who:
		var h := Hole.new()
		h.setup(info.name, info.color, _holes.is_empty(), info.pattern)
		h.team = info.team
		_world.add_child(h)
		_holes.append(h)
	_place_holes(0, 0, 0.0)
	var me := _holes[0]
	if GameState.trail != Cosmetics.Trail.NONE:
		var trail := PlayerTrail.new()
		_world.add_child(trail)
		trail.setup(GameState.trail, me, game.camera)
	SkinLooks.attach(game, me, _world)


func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 2
	add_child(_layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.make()
	_layer.add_child(root)
	UiTheme.apply_safe_area(root)

	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_top = 36.0
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	var title := UiTheme.label("● " + tr("REPLAY"), 58, HORIZONTAL_ALIGNMENT_CENTER, 800)
	title.add_theme_color_override("font_color", Color("ff4d6d"))
	top.add_child(title)
	_badge = title
	top.add_child(UiTheme.label(tr("REPLAY_SKIP"), 24, HORIZONTAL_ALIGNMENT_CENTER, 600))
	# The HUD is hidden during the replay, so the GIF result is told here.
	_message = UiTheme.label("", 26, HORIZONTAL_ALIGNMENT_CENTER, 700)
	_message.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	top.add_child(_message)

	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_left = 32.0
	row.offset_right = -32.0
	row.offset_top = -128.0
	row.offset_bottom = -40.0
	row.add_theme_constant_override("separation", 20)
	root.add_child(row)
	for spec in [["PLAY_AGAIN", game.hud.play_again], ["MENU", game.hud.to_menu]]:
		var b := Button.new()
		b.text = tr(spec[0])
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 88
		var leave: Signal = spec[1]
		b.pressed.connect(func():
			Sfx.play("ui")
			stop(false)
			leave.emit())
		row.add_child(b)
		_buttons.append(b)


	var gif := Button.new()
	gif.text = tr("SAVE_GIF")
	gif.focus_mode = Control.FOCUS_NONE
	gif.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gif.custom_minimum_size.y = 88
	gif.pressed.connect(func():
		Sfx.play("ui")
		_export_gif())
	row.add_child(gif)
	_buttons.append(gif)
# --- Playing -----------------------------------------------------------------


func _process(delta: float) -> void:
	if _stopped or _exporting:
		return
	_clock += delta
	if _clock > duration() + HOLD:
		stop()
		return
	_badge.modulate.a = 1.0 if fmod(_clock, 1.0) < 0.7 else 0.45
	_show_frame(delta)


func _show_frame(delta: float) -> void:
	var times: PackedFloat32Array = clip.times
	var t := minf(times[0] + _clock, times[times.size() - 1])
	while _frame < times.size() - 2 and times[_frame + 1] <= t:
		_frame += 1
	var next := mini(_frame + 1, times.size() - 1)
	var part := clampf((t - times[_frame]) / maxf(times[next] - times[_frame], 0.001), 0.0, 1.0)
	_place_holes(_frame, next, part)
	for a in _actors:
		_place_actor(a, t, part)
	_move_camera(delta)
	_update_ground(clip.zone[_frame])


func _place_holes(f: int, g: int, part: float) -> void:
	var data: PackedFloat32Array = clip.holes
	for i in _holes.size():
		var a := (f * Game.MAX_HOLES + i) * MatchReplay.HOLE_STRIDE
		var b := (g * Game.MAX_HOLES + i) * MatchReplay.HOLE_STRIDE
		var h := _holes[i]
		var flags := int(data[a + 3])
		var alive := flags & MatchReplay.ALIVE != 0
		if h.alive and not alive and _near_player(h.position):
			Sfx.play("eat_hole", 1.0, -6.0, 200)
		h.alive = alive
		h.visible = alive
		if not alive:
			continue
		var from := Vector3(data[a], 0, data[a + 1])
		var to := Vector3(data[b], 0, data[b + 1])
		var at := from.lerp(to, part) if from.distance_to(to) < TELEPORT else from
		var moved := at - h.position
		h.move_dir = Vector2(moved.x, moved.z).normalized()
		h.position = at
		var r := lerpf(data[a + 2], data[b + 2], part)
		if r != h.radius:
			h.radius = r
			h.last_radius = r
			h._apply_radius()
		var shifted := flags & MatchReplay.SHIFTED != 0
		if shifted != h.is_shifted():
			if shifted:
				h.effects[Powerup.Kind.SHIFT] = 10.0
			else:
				h.effects.clear()
		h._update_ring()
		h.set_crown(flags & MatchReplay.CROWNED != 0)


func _near_player(p: Vector3) -> bool:
	return p.distance_to(_holes[0].position) < _holes[0].radius * 2.0 + 8.0


func _place_actor(a: Dictionary, t: float, part: float) -> void:
	var node: Node3D = a.node
	var here: bool = t >= a.born and t < a.gone
	if a.here and not here and t >= a.gone and _near_player(node.position):
		Sfx.play("gulp", randf_range(0.8, 1.2), -8.0, 70)
	a.here = here
	node.visible = here
	var frames: PackedInt32Array = a.frames
	if not here or frames.is_empty():
		return
	var c: int = a.cursor
	while c < frames.size() - 1 and frames[c + 1] <= _frame:
		c += 1
	a.cursor = c
	var poses: PackedFloat32Array = clip.poses
	var o: int = a.offsets[c]
	var at := Vector3(poses[o], poses[o + 1], poses[o + 2])
	var turn := Quaternion(poses[o + 3], poses[o + 4], poses[o + 5], poses[o + 6])
	var shrink := poses[o + 7]
	# Blend only between two samples of neighbouring frames.
	if frames[c] == _frame and c < frames.size() - 1 and frames[c + 1] == _frame + 1:
		var p: int = a.offsets[c + 1]
		at = at.lerp(Vector3(poses[p], poses[p + 1], poses[p + 2]), part)
		turn = turn.slerp(Quaternion(poses[p + 3], poses[p + 4], poses[p + 5], poses[p + 6]), part)
		shrink = lerpf(shrink, poses[p + 7], part)
	node.transform = Transform3D(Basis(turn), at)
	if absf(shrink - float(a.shrink)) > 0.005:
		a.shrink = shrink
		for i in node.get_child_count():
			var base: Transform3D = a.look[i][1]
			(node.get_child(i) as Node3D).basis = base.basis * shrink


func _move_camera(delta: float) -> void:
	var me := _holes[0]
	var d := (24.0 + me.radius * 5.5) * CAMERA_CLOSER
	var pitch := deg_to_rad(MatchStage.CAM_PITCH)
	var want := me.position + Vector3(0, sin(pitch) * d, cos(pitch) * d)
	game.camera.position = want if delta <= 0.0 \
		else game.camera.position.lerp(want, 1.0 - exp(-6.5 * delta))
	game.sun.directional_shadow_max_distance = d * 1.6
	_ghost_timer -= delta
	if _ghost_timer > 0.0:
		return
	_ghost_timer = 0.1
	var eye := game.camera.position
	for item in _tall:
		var hides := ViewRules.hides(item.rect, item.top, eye, me.position, item.ghost)
		if hides == item.ghost:
			continue
		item.ghost = hides
		for i in item.nodes.size():
			(item.nodes[i] as MeshInstance3D).material_override = \
				game.see_through._ghost_material() if hides else item.materials[i]


## The cut-outs of the stand-in holes, as Game._update_ground does for live ones.
func _update_ground(zone: float) -> void:
	var n := 0
	for i in _holes.size():
		var h := _holes[i]
		if not h.alive:
			continue
		game._ground_pos[n] = Vector4(h.position.x, h.position.z, h.radius, i * 2.3)
		var c := (Powerup.COLORS[Powerup.Kind.SHIFT] as Color if h.is_shifted() else h.color).srgb_to_linear()
		game._ground_cols[n] = Vector4(c.r, c.g, c.b, h.pattern)
		n += 1
	for i in range(n, Game.MAX_HOLES):
		game._ground_pos[i] = Vector4.ZERO
		game._ground_cols[i] = Vector4.ZERO
	game.ground_mat.set_shader_parameter("holes", game._ground_pos)
	game.ground_mat.set_shader_parameter("hole_colors", game._ground_cols)
	game.ground_mat.set_shader_parameter("hole_count", n)
	if game.mode == GameState.Mode.BATTLE:
		game.ground_mat.set_shader_parameter("zone", Vector3(0, 0, zone))


# --- Input -------------------------------------------------------------------


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()
		return
	var pointer := event is InputEventScreenTouch or event is InputEventMouseButton
	if not (pointer or event is InputEventKey or event is InputEventJoypadButton):
		return
	if pointer:
		for b in _buttons:
			if b.get_global_rect().has_point(event.position):
				return
	get_viewport().set_input_as_handled()
	if _exporting:
		return
	# Leave on release, so the rest of this press reaches nothing underneath.
	if event.is_pressed():
		if not event.is_echo():
			_armed = _clock >= GRACE
	elif _armed:
		_armed = false
		stop.call_deferred()


# --- Dev ---------------------------------------------------------------------


func _shot_wanted() -> bool:
	return Array(OS.get_cmdline_user_args()).any(func(a: String): return a.begins_with("--screenshot="))


## `--replay --screenshot=/path.png [--shot-delay=N]`: a frame N s into the replay.
func _dev_screenshot() -> void:
	if not "--replay" in OS.get_cmdline_user_args():
		return
	var path := ""
	var delay := 3.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			path = arg.trim_prefix("--screenshot=")
		elif arg.begins_with("--shot-delay="):
			delay = arg.trim_prefix("--shot-delay=").to_float()
	if path.is_empty():
		return
	await get_tree().create_timer(delay).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	img.save_png(path)
	print("SCREENSHOT ", path)
	get_tree().quit()


## Captures the clip frame by frame (small, 10 frames a second) and saves a GIF.
## Encoding runs on a worker thread on PC and Android; Web has no threads.
func _export_gif() -> void:
	if _exporting or _stopped:
		return
	_exporting = true
	_layer.visible = false
	var clock_was := _clock
	_frame = 0
	var count := clampi(ceili(duration() * GIF_FPS) + 1, 2, GIF_MAX_FRAMES)
	var frames: Array = []
	var height := 0
	for i in count:
		_clock = float(i) / GIF_FPS
		_show_frame(0.0)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		if height == 0:
			height = maxi(1, roundi(float(GIF_WIDTH) * img.get_height() / img.get_width()))
		img.resize(GIF_WIDTH, height, Image.INTERPOLATE_BILINEAR)
		frames.append(img.get_data())
	_clock = clock_was
	_frame = 0
	_show_frame(0.0)
	_layer.visible = true
	_message.text = tr("GIF_SAVING")
	for b in _buttons:
		b.disabled = true
	var delay := roundi(100.0 / GIF_FPS)
	var result := [PackedByteArray()]
	if OS.has_feature("web"):
		result[0] = GifEncoder.encode(GIF_WIDTH, height, delay, frames)
	else:
		var task := WorkerThreadPool.add_task(func(): result[0] = GifEncoder.encode(GIF_WIDTH, height, delay, frames))
		while not WorkerThreadPool.is_task_completed(task):
			await get_tree().process_frame
		WorkerThreadPool.wait_for_task_completion(task)
	var stamp := int(Time.get_unix_time_from_system())
	var saved := ReplayGif.save(result[0], "openhole-%d.gif" % stamp)
	_exporting = false
	for b in _buttons:
		b.disabled = false
	if saved.is_empty() or (ReplayGif.can_share() and not ReplayGif.share(saved)):
		_message.text = tr("GIF_FAILED")
	elif ReplayGif.can_share():
		_message.text = ""
	else:
		_message.text = tr("GIF_SAVED") % saved


## `--replay --gif`: writes the replay GIF and ends the dev run.
func _dev_gif() -> void:
	if not "--replay" in OS.get_cmdline_user_args() or not "--gif" in OS.get_cmdline_user_args():
		return
	await get_tree().create_timer(1.0).timeout
	await _export_gif()
	print("GIF_END seconds=%.1f" % duration())
	get_tree().quit()
