class_name Explosions
extends RefCounted
## Gas cylinders, fuel barrels and petrol stations: placed after the city from
## their own rng, lit when a hole swallows or disturbs one, and setting each
## other off. Rules are in ExplosiveRules.

const FIRE_POOL := 4
const EMBER_POOL := 4
const SPARK_POOL := 4
const FIRE := Color("ff7b00")
## `--explosives-near`: seconds before the cluster beside the player is lit.
const NEAR_LIGHT_TIME := 3.0


class Charge extends RefCounted:
	var body: Edible
	var kind := 0
	var pos := Vector3.ZERO
	var lit := false
	var fuse := 0.0
	var age := 0.0
	## Shared by all charges of one chain: {owner: Hole, n: blasts, over: bool}.
	var chain: Dictionary
	var spark: CPUParticles3D = null
	var flashing := false


var game: Game
var charges: Array[Charge] = []
var blasts := 0
var best_chain := 0
var _meshes: ExplosiveMeshes
var _factory: EdibleFactory
## Things still to be broken or thrown: [edible, origin, reach, throws left in a cell].
var _wreck: Array = []
var _gap := 0.0
var _overlay: StandardMaterial3D
var _fires: Array[CPUParticles3D] = []
var _fire_next := 0
var _embers: Array[CPUParticles3D] = []
var _ember_next := 0
var _sparks: Array[CPUParticles3D] = []
var _near := false
var _near_time := 0.0


func _init(match_game: Game) -> void:
	game = match_game


# --- Placement ---------------------------------------------------------------

## Called right after the city is built, with the same seed. Nothing in the menu.
func setup(seed_value: int, blocks: int) -> void:
	if game.attract:
		return
	_meshes = ExplosiveMeshes.new()
	_factory = EdibleFactory.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("explosives:%d" % seed_value)
	_near = "--explosives-near" in OS.get_cmdline_user_args()
	var spots: Array[Vector3] = []
	for i in ExplosiveRules.station_count(blocks):
		var at: Variant = _place_station(rng, blocks, spots)
		if at != null:
			spots.append(at)
			# A few cylinders wait by the shop.
			_place_cluster(rng, blocks, at, 5.5, 3)
	var placed := 0
	for attempt in 200:
		if placed >= ExplosiveRules.cluster_count(blocks):
			break
		var half := CityGen.map_extent(blocks) / 2.0
		var cell := Vector2i(rng.randi() % blocks, rng.randi() % blocks)
		var at := Vector3(-half + CityGen.ROAD + cell.x * CityGen.PITCH + rng.randf_range(2.0, CityGen.BLOCK - 2.0), 0,
			-half + CityGen.ROAD + cell.y * CityGen.PITCH + rng.randf_range(2.0, CityGen.BLOCK - 2.0))
		if _crowded(at, spots):
			continue
		if _place_cluster(rng, blocks, at, 1.8, rng.randi_range(3, 5)):
			spots.append(at)
			placed += 1
	_make_effects()


func _crowded(at: Vector3, spots: Array[Vector3]) -> bool:
	for p in spots:
		if p.distance_to(at) < ExplosiveRules.CLUSTER_GAP:
			return true
	return false


## `count` cylinders and barrels within `spread` of `at`; false if under two fit
## (nothing is left behind then). Around a station they are kept at any number.
func _place_cluster(rng: RandomNumberGenerator, blocks: int, at: Vector3, spread: float, count: int) -> bool:
	var made: Array[Edible] = []
	var barrel_share := rng.randf()
	for attempt in count * 6:
		if made.size() >= count:
			break
		var kind: int = ExplosiveRules.Kind.BARREL if rng.randf() < barrel_share else ExplosiveRules.Kind.CYLINDER
		var p := at + Vector3(rng.randf_range(-spread, spread), 0, rng.randf_range(-spread, spread))
		if ExplosiveRules.forbidden(ExplosiveRules.footprint(kind, p.x, p.z), blocks, game.port_edge):
			continue
		var e := _meshes.build(_factory, kind, p)
		if game._overlaps_existing(e):
			e.free()
			continue
		_add(e, kind)
		made.append(e)
	if made.size() >= 2 or spread > 3.0:
		return not made.is_empty()
	for e in made:
		charges.pop_back()
		game._grid_remove(e)
		e.free()
	return false


func _add(e: Edible, kind: int) -> void:
	game.world.add_child(e)
	game._grid_add(e)
	var c := Charge.new()
	c.body = e
	c.kind = kind
	c.pos = e.position
	e.set_meta("charge", true)
	charges.append(c)


## A station takes a free spot, or the place of the least valuable small
## building (and the clutter around it). Returns the ground point, or null.
func _place_station(rng: RandomNumberGenerator, blocks: int, spots: Array[Vector3]) -> Variant:
	var half := CityGen.map_extent(blocks) / 2.0
	var candidates: Array[Vector3] = []
	for bi in blocks:
		for bj in blocks:
			for offset: Vector2 in [Vector2(9, 9), Vector2(21, 9), Vector2(9, 21), Vector2(21, 21), Vector2(15, 15)]:
				candidates.append(Vector3(-half + CityGen.ROAD + bi * CityGen.PITCH + offset.x, 0,
					-half + CityGen.ROAD + bj * CityGen.PITCH + offset.y))
	var best: Variant = null
	var best_cost := INF
	var best_under: Array = []
	var start := rng.randi() % candidates.size()
	# A prime step visits the candidates in a scattered order.
	for i in candidates.size():
		var at := candidates[(start + i * 37) % candidates.size()]
		var rect := ExplosiveRules.footprint(ExplosiveRules.Kind.STATION, at.x, at.z)
		if ExplosiveRules.forbidden(rect, blocks, game.port_edge) or _crowded(at, spots):
			continue
		var under: Variant = _things_under(rect)
		if under == null:
			continue
		var cost := 0.0
		for o: Edible in under:
			cost += o.points
		if cost < best_cost:
			best_cost = cost
			best = at
			best_under = under
	if best == null:
		return null
	for o: Edible in best_under:
		if not o.has_meta("bonus"):
			game.total_points -= o.points
			game.total_count -= 1
		game._grid_remove(o)
		o.free()
	var station := _meshes.build(_factory, ExplosiveRules.Kind.STATION, best)
	_add(station, ExplosiveRules.Kind.STATION)
	# Build the meshes of its pieces now, not in the tick it blows up.
	for part in _meshes.parts(_factory, station):
		part.free()
	return best


## What a station on `rect` would have to clear away, or null if something
## there cannot go (vehicles, tall buildings, stacks, other charges).
func _things_under(rect: Rect2) -> Variant:
	var out: Array = []
	var centre := Vector3(rect.get_center().x, 0, rect.get_center().y)
	for bucket in game._cells_around(centre, 16.0):
		for o: Edible in bucket:
			if not rect.intersects(game._footprint(o).grow(-0.05)):
				continue
			var building := o.kind == "building" or o.kind == "house"
			if o.moving or o.has_meta("charge") or not o.supports.is_empty() \
					or (building and o.height > ExplosiveRules.STATION_REPLACES_HEIGHT) \
					or (not building and o.extent > 2.5):
				return null
			out.append(o)
	return out


# --- Lighting ----------------------------------------------------------------

func _light(c: Charge, delay: float, chain: Dictionary) -> void:
	c.lit = true
	c.fuse = delay
	c.chain = chain


## `strong` chains reach stations too. The level counts when the hole lights the
## first charge; Shift blasts and the meteor (no owner) are always strong.
func _new_chain(owner: Hole, strong := false) -> Dictionary:
	return {"owner": owner, "n": 0,
		"strong": strong or (owner != null and ExplosiveRules.sets_off_station(owner.level))}


## A blast at `origin` (of a charge, a Shift kill or the meteor) sets off the
## charges in reach, each a little later than the nearer ones.
func on_blast(origin: Vector3, reach: float, chain := {}) -> void:
	for c in charges:
		var extent: float = ExplosiveRules.SIZES[c.kind].x
		var d := Vector2(c.pos.x - origin.x, c.pos.z - origin.z).length() - extent * 0.4
		if d >= reach:
			continue
		var delay := ExplosiveRules.chain_delay(d)
		if chain.is_empty():
			chain = _new_chain(null, true)
		if c.kind == ExplosiveRules.Kind.STATION and not chain.strong:
			continue
		if not c.lit:
			_light(c, delay, chain)
		elif c.chain.n == 0 and not is_same(c.chain, chain):
			c.fuse = minf(c.fuse, delay)
			c.chain = chain


## The hole that must have nudged the charge at `p`.
func _nearest_hole(p: Vector3) -> Hole:
	var best: Hole = null
	var best_d := INF
	for h in game.holes:
		var d := Vector2(h.position.x - p.x, h.position.z - p.z).length() - h.magnet_radius()
		if h.alive and not h.is_shifted() and d < 3.0 and d < best_d:
			best_d = d
			best = h
	return best


func _watch(c: Charge, valid: bool) -> void:
	if not valid:
		_light(c, ExplosiveRules.FUSES[c.kind], _new_chain(null))
	elif c.body.falling_into != null:
		_light(c, ExplosiveRules.FUSES[c.kind], _new_chain(c.body.falling_into as Hole))
	elif not c.body.freeze:
		_light(c, ExplosiveRules.FUSES[c.kind], _new_chain(_nearest_hole(c.pos)))
	elif c.kind == ExplosiveRules.Kind.STATION:
		var rect := game._footprint(c.body)
		for h in game.holes:
			if h.alive and not h.is_shifted() and ExplosiveRules.sets_off_station(h.level) \
					and rect.has_point(Vector2(h.position.x, h.position.z)):
				_light(c, ExplosiveRules.FUSES[c.kind], _new_chain(h))
				return


# --- Per tick ----------------------------------------------------------------

func step(delta: float) -> void:
	if game.attract:
		return
	if _near:
		_near_step(delta)
	_gap -= delta
	var due: Charge = null
	var burning := 0
	for c in charges:
		var valid := is_instance_valid(c.body) and not c.body.is_queued_for_deletion()
		if valid:
			c.pos = c.body.position
		if not c.lit:
			_watch(c, valid)
			if c.lit:
				_fizz(c)
			continue
		c.fuse -= delta
		c.age += delta
		burning += 1
		if valid:
			# Blink faster as the fuse runs out.
			var on := fmod(c.age * (5.0 + c.age * 9.0), 1.0) < 0.5
			if on != c.flashing:
				c.flashing = on
				_set_overlay(c.body, _overlay if on else null)
		if c.spark == null:
			_attach_spark(c)
		if c.spark != null:
			c.spark.position = c.pos + Vector3(0, ExplosiveRules.SIZES[c.kind].y * 0.55, 0)
		if c.fuse <= 0.0 and (due == null or c.fuse < due.fuse):
			due = c
	if due != null and _gap <= 0.0:
		_gap = ExplosiveRules.BLOW_GAP
		_blow(due)
	_wreck_step()


func _fizz(c: Charge) -> void:
	if _near_player(c.pos):
		Sfx.play("fuse", randf_range(0.9, 1.15), -6.0, 250)


func _set_overlay(body: Node, material: Material) -> void:
	for child in body.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).material_overlay = material


func _attach_spark(c: Charge) -> void:
	for p in _sparks:
		if not p.emitting:
			c.spark = p
			p.position = c.pos + Vector3(0, ExplosiveRules.SIZES[c.kind].y * 0.55, 0)
			p.restart()
			p.emitting = true
			return


func _near_player(p: Vector3) -> bool:
	return p.distance_to(game.player.position) < 45.0 + game.player.radius * 4.0


func _blow(c: Charge) -> void:
	charges.erase(c)
	if c.spark != null:
		c.spark.emitting = false
	var reach: float = ExplosiveRules.REACHES[c.kind]
	var at := Vector3(c.pos.x, 0, c.pos.z)
	if is_instance_valid(c.body) and not c.body.is_queued_for_deletion():
		_set_overlay(c.body, null)
		# A swallowed one goes on down the hole, as food.
		if c.body.falling_into == null:
			var wreck: Array[Edible] = []
			if c.kind == ExplosiveRules.Kind.STATION:
				wreck = _meshes.parts(_factory, c.body)
			game.demolition.release(c.body)
			game.demolition._remove(c.body)
			_scatter(wreck, at, reach)
	blasts += 1
	c.chain.n += 1
	best_chain = maxi(best_chain, c.chain.n)
	on_blast(at, reach, c.chain)
	_queue_wreck(at, reach, ExplosiveRules.MAX_WOKEN[c.kind])
	_slow_holes(at, reach, ExplosiveRules.SLOW_TIMES[c.kind])
	_show(c, at, reach)
	if GameState.autoplay:
		print("BLAST %s at %.1f s chain=%d" % [ExplosiveRules.NAMES[c.kind],
			GameState.match_time() - game.time_left, c.chain.n])


## Station parts are thrown outwards and lie there for anyone to eat.
func _scatter(wreck: Array[Edible], origin: Vector3, reach: float) -> void:
	for e in wreck:
		game.world.add_child(e)
		game._grid_add(e)
		e.freeze = false
		game.awake[e] = true
		game.demolition._throw(e, origin, HoleRules.blast_power(e.position.distance_to(origin), reach),
			ExplosiveRules.THROW_FORCE)


## What the blast will break and throw, over the next ticks.
func _queue_wreck(origin: Vector3, reach: float, budget: int) -> void:
	var room := {"n": budget}
	for bucket in game._cells_around(origin, reach):
		for e: Edible in bucket:
			# Other charges stay where they are and go off in turn.
			if e.falling_into == null and not e.has_meta("charge") \
					and (e.breakable or e.kind == "debris" or e.extent < 3.0):
				_wreck.append([e, origin, reach, room])


func _wreck_step() -> void:
	var throws := 0
	var breaks := 0
	while not _wreck.is_empty() and throws < ExplosiveRules.THROWS_PER_TICK \
			and breaks < ExplosiveRules.BREAKS_PER_TICK:
		var item: Array = _wreck.pop_back()
		if not is_instance_valid(item[0]):
			continue
		var e: Edible = item[0]
		var room: Dictionary = item[3]
		if e.is_queued_for_deletion() or e.falling_into != null or room.n <= 0:
			continue
		# Throwing what another blast already has in the air would send it flying.
		if not e.freeze and e.linear_velocity.length_squared() > 1.0:
			continue
		if e.breakable and e.kind != "debris" and game.demolition.live_count() > ExplosiveRules.DEBRIS_ROOM:
			continue
		var before: int = game.demolition.fractured
		var thrown: int = game.demolition.blast_one(e, item[1], item[2], mini(room.n, ExplosiveRules.THROWS_PER_TICK),
			ExplosiveRules.THROW_FORCE)
		room.n -= thrown
		throws += thrown
		breaks += game.demolition.fractured - before


## Never kills: holes caught in it crawl for a moment.
func _slow_holes(origin: Vector3, reach: float, seconds: float) -> void:
	for h in game.holes:
		if h.alive and not h.is_shifted() \
				and Vector2(h.position.x - origin.x, h.position.z - origin.z).length() < reach * 0.7:
			h.slow_timer = maxf(h.slow_timer, seconds)


# --- Effects -----------------------------------------------------------------

func _show(c: Charge, at: Vector3, reach: float) -> void:
	var big := c.kind == ExplosiveRules.Kind.STATION
	var dist := at.distance_to(game.player.position)
	var mine: bool = c.chain.owner == game.player
	if mine and c.chain.n >= 2:
		game.fx.popup(game.player, tr_key("BLAST_CHAIN") % c.chain.n, Color("ffd60a"))
		if not _burning(c.chain):
			game.hud.feed(tr_key("BLAST_CHAIN") % c.chain.n, game.player.color)
	if not _near_player(at):
		return
	_fireball(at, reach * (0.26 if big else 0.36))
	var p := _embers[_ember_next]
	_ember_next = (_ember_next + 1) % _embers.size()
	p.global_position = at + Vector3(0, 0.6, 0)
	p.initial_velocity_min = reach * 0.6
	p.initial_velocity_max = reach * (1.2 if big else 1.6)
	p.restart()
	p.emitting = true
	game.demolition._puff(at, 7.0 if big else 2.5, 48 if big else 16)
	game.fx.ring(at, 0.6, reach * 0.8, FIRE)
	Sfx.play("explosion", (0.7 if big else 1.05) * randf_range(0.92, 1.08), 0.0 if big or dist < 14.0 else -5.0, 90)
	var close := clampf(1.0 - dist / (30.0 + game.player.radius * 3.0), 0.0, 1.0)
	game.fx.add_shake((0.9 if big else 0.4) * close)
	if close > 0.4:
		GameState.vibrate(90 if big else 35)
		if big:
			game.hud.flash(FIRE)


static func tr_key(key: String) -> String:
	return TranslationServer.translate(key)


func _burning(chain: Dictionary) -> bool:
	for c in charges:
		if c.lit and is_same(c.chain, chain):
			return true
	return false


## A cloud of soft puffs that flashes, turns to fire and rises as smoke.
func _fireball(at: Vector3, size: float) -> void:
	var p := _fires[_fire_next]
	_fire_next = (_fire_next + 1) % _fires.size()
	p.global_position = at + Vector3(0, size * 0.5, 0)
	p.emission_sphere_radius = size * 0.55
	p.initial_velocity_min = size * 0.4
	p.initial_velocity_max = size * 1.6
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size * 1.1
	p.restart()
	p.emitting = true


func _make_effects() -> void:
	_overlay = StandardMaterial3D.new()
	_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_overlay.albedo_color = Color(1.0, 0.95, 0.7, 0.7)
	var puff := _puff_texture()
	for i in FIRE_POOL:
		var p := _particles(26, 2.0, 0.95, puff)
		p.one_shot = true
		p.explosiveness = 0.92
		p.direction = Vector3.UP
		p.spread = 100.0
		p.gravity = Vector3(0, 2.5, 0)
		p.damping_min = 2.0
		p.damping_max = 4.0
		p.scale_amount_curve = _swell()
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.12, 0.35, 0.6, 1.0])
		ramp.colors = PackedColorArray([Color("fff6c2"), Color("ffb703"), Color("f4510b", 0.95),
			Color(0.25, 0.19, 0.17, 0.75), Color(0.35, 0.33, 0.32, 0.0)])
		p.color_ramp = ramp
		_fires.append(p)
	for i in EMBER_POOL:
		var p := _particles(32, 0.3, 0.8, puff)
		p.one_shot = true
		p.explosiveness = 0.95
		p.direction = Vector3.UP
		p.spread = 75.0
		p.gravity = Vector3(0, -16, 0)
		_embers.append(p)
	for i in SPARK_POOL:
		var p := _particles(12, 0.3, 0.35, puff)
		p.direction = Vector3.UP
		p.spread = 40.0
		p.gravity = Vector3(0, -8, 0)
		p.initial_velocity_min = 2.0
		p.initial_velocity_max = 4.0
		_sparks.append(p)


func _swell() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.5))
	c.add_point(Vector2(0.18, 1.0))
	c.add_point(Vector2(1.0, 1.0))
	return c


func _puff_texture() -> Texture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 64
	t.height = 64
	return t


## The amount is set once, here: changing it later reallocates the buffers.
func _particles(amount: int, size: float, lifetime: float, texture: Texture2D = null) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = GraphicsQuality.particle_count(GameState.graphics, amount)
	p.lifetime = lifetime
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.3
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var ramp := Gradient.new()
	ramp.set_color(0, Color("fff3b0"))
	ramp.add_point(0.4, FIRE)
	ramp.set_color(ramp.get_point_count() - 1, Color(0.35, 0.1, 0.05))
	p.color_ramp = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	if texture != null:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = texture
	quad.material = m
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	game.add_child(p)
	return p


## One of each effect, drawn under the ground while the match opens (WarmUp).
func warm_up(w: WarmUp) -> void:
	if _fires.is_empty():
		return
	var lit := MeshInstance3D.new()
	lit.mesh = BoxMesh.new()
	lit.material_overlay = _overlay
	lit.scale = Vector3.ONE * 0.01
	w.add_child(lit)
	for p: CPUParticles3D in [_fires[0], _embers[0], _sparks[0]]:
		p.global_position = w.position
		p.restart()
		p.emitting = true


func stop_warm_up() -> void:
	if not _fires.is_empty():
		for p: CPUParticles3D in [_fires[0], _embers[0], _sparks[0]]:
			p.emitting = false


# --- Dev ---------------------------------------------------------------------

## `--explosives-near`: the player waits beside the first station, which is lit
## through its cylinders after a few seconds.
func _near_step(delta: float) -> void:
	if charges.is_empty():
		return
	if _near_time == 0.0:
		var station: Charge = null
		for c in charges:
			if c.kind == ExplosiveRules.Kind.STATION:
				station = c
				break
		if station == null:
			station = charges[0]
		game.player.position = Vector3(station.pos.x, 0, station.pos.z + 9.0)
		game.player.reset_physics_interpolation()
		game.player.move_dir = Vector2.ZERO
		game._player_bot = null
		_near_time = NEAR_LIGHT_TIME
		return
	if _near_time < 0.0:
		return
	_near_time -= delta
	if _near_time <= 0.0:
		_near_time = -1.0
		var first: Charge = null
		for c in charges:
			if c.kind != ExplosiveRules.Kind.STATION and c.pos.distance_to(game.player.position) < 24.0:
				first = c
				break
		if first != null and not first.lit:
			_light(first, ExplosiveRules.FUSES[first.kind], _new_chain(game.player, true))
