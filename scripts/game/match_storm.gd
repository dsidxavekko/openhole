class_name MatchStorm
extends RefCounted
## The rare hurricane of one match: a storm crosses the city and every hole
## under it loses a share of its points each second. Only Classic, Battle and
## Team; Solo and Daily keep their records clean.

var game: Game
var _hit := false
var _length := 0.0
var _start_at := 0.0
var _began_at := -1.0
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _mesh: MeshInstance3D
var _acc := {}


func _init(match_game: Game) -> void:
	game = match_game


## Rolls the storm for `seed_value`. Call once per match, after the city exists.
func setup(seed_value: int) -> void:
	if game.attract or GameState.daily or game.mode == GameState.Mode.SOLO:
		return
	var r := StormRules.roll(seed_value)
	_hit = r.hit or "--storm" in OS.get_cmdline_user_args()
	if not _hit:
		return
	_length = game.time_left
	_start_at = _length * (float(r.start) if r.hit else StormRules.START_MIN)
	_from = (r.from as Vector2) * game.half_extent
	_to = (r.to as Vector2) * game.half_extent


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
	_mesh.position = Vector3(centre.x, 0.6, centre.y)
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
	_mesh = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = StormRules.RADIUS
	disc.bottom_radius = StormRules.RADIUS
	disc.height = 0.4
	disc.radial_segments = 32
	_mesh.mesh = disc
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.85, 0.9, 1.0, 0.35)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = false
	_mesh.material_override = mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
