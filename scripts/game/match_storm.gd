class_name MatchStorm
extends RefCounted
## The rare hurricane of one match: a storm crosses the city and every hole
## under it loses a share of its points each second. Only Classic, Battle and
## Team; Solo and Daily keep their records clean.

const HEIGHT := 0.6
const ARMS := 6
const ARM_STEPS := 28

var game: Game
var _hit := false
var _length := 0.0
var _start_at := 0.0
var _began_at := -1.0
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _mesh: MeshInstance3D
## Built with the match, so WarmUp can compile its shader early.
var _look: ArrayMesh
var _acc := {}


func _init(match_game: Game) -> void:
	game = match_game


## Rolls the storm for `seed_value`. Call once per match, after the city exists.
func setup(seed_value: int) -> void:
	if game.attract or GameState.daily or game.mode == GameState.Mode.SOLO:
		return
	var r := StormRules.roll(seed_value)
	var args := OS.get_cmdline_user_args()
	_hit = (StormRules.ENABLED and r.hit) or "--storm" in args or "--storm-near" in args
	if not _hit:
		return
	_length = game.time_left
	_start_at = _length * (float(r.start) if r.hit else StormRules.START_MIN)
	if "--storm-near" in args:
		_start_at = 5.0
	_look = _build_look()
	_from = (r.from as Vector2) * game.half_extent
	_to = (r.to as Vector2) * game.half_extent


## The storm's mesh for WarmUp, null in a match without a storm.
func sample() -> Mesh:
	return _look


## Per-tick part: starts the storm, moves it and drains the holes under it.
func step(delta: float) -> void:
	if not _hit:
		return
	var elapsed := _length - game.time_left
	if _began_at < 0.0:
		if elapsed >= _start_at and game.time_left >= StormRules.MIN_TIME_LEFT:
			_begin(elapsed)
		return
	var t := elapsed - _began_at
	if t >= StormRules.DURATION:
		_end()
		return
	var centre := StormRules.centre_at(t, _from, _to)
	_mesh.position = Vector3(centre.x, HEIGHT, centre.y)
	_mesh.rotation.y += delta * 1.4
	for h in game.holes:
		if not is_instance_valid(h) or not h.alive or h.is_shifted():
			continue
		if not StormRules.covers(centre, Vector2(h.position.x, h.position.z)):
			continue
		var r := StormRules.drain(h.points, delta, float(_acc.get(h, 0.0)))
		_acc[h] = r[1]
		if int(r[0]) != h.points:
			h.set_points(int(r[0]))


func _begin(elapsed: float) -> void:
	_began_at = elapsed
	if "--storm-near" in OS.get_cmdline_user_args():
		var at := Vector2(game.player.position.x, game.player.position.z)
		_from = at - Vector2(StormRules.RADIUS, 0)
		_to = at + Vector2(StormRules.RADIUS, 0)
	_mesh = MeshInstance3D.new()
	_mesh.mesh = _look
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.position = Vector3(_from.x, HEIGHT, _from.y)
	game.add_child(_mesh)
	if game.hud != null:
		game.hud.notice(tr("STORM_START"), 3.0)
	Sfx.play("bounty")


func _end() -> void:
	_hit = false
	if is_instance_valid(_mesh):
		_mesh.queue_free()
	_mesh = null
	if game.hud != null:
		game.hud.notice(tr("STORM_END"), 2.5)


## A ring at the edge and spiral arms with gaps between them, so the streets and
## the holes under the storm stay readable. One mesh, one draw call.
static func _build_look() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := Color(0.93, 0.96, 1.0, 0.8)
	for i in 64:
		var a := TAU * i / 64.0
		var b := TAU * (i + 1) / 64.0
		_quad(st, _at(a, StormRules.RADIUS - 0.7, 0.0), _at(a, StormRules.RADIUS, 0.0),
			_at(b, StormRules.RADIUS - 0.7, 0.0), _at(b, StormRules.RADIUS, 0.0), rim, rim)
	for arm in ARMS:
		var tint := Color(0.95, 0.97, 1.0) if arm % 2 == 0 else Color(0.42, 0.5, 0.64)
		for i in ARM_STEPS:
			var ends := []
			var shades := []
			for t: float in [float(i) / ARM_STEPS, float(i + 1) / ARM_STEPS]:
				var angle := TAU * arm / ARMS - t * TAU * 0.6
				var r := lerpf(StormRules.RADIUS - 1.5, 2.5, t)
				var half_width := 1.1 * sin(PI * clampf(t, 0.02, 0.98)) + 0.1
				# The arms climb towards the eye.
				ends.append(_at(angle, r - half_width, t * 2.5))
				ends.append(_at(angle, r + half_width, t * 2.5))
				shades.append(Color(tint, 0.6 * sin(PI * t)))
			_quad(st, ends[0], ends[1], ends[2], ends[3], shades[0], shades[1])
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.disable_fog = true
	st.set_material(mat)
	return st.commit()


static func _at(angle: float, r: float, y: float) -> Vector3:
	return Vector3(cos(angle) * r, y, sin(angle) * r)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, near: Color, far: Color) -> void:
	for v in [[a, near], [b, near], [c, far], [b, near], [d, far], [c, far]]:
		st.set_color(v[1])
		st.add_vertex(v[0])
