class_name WarmUp
extends Node3D
## Draws one tiny copy of everything that first shows up in the middle of a
## match (chunks, dust, crown, rings, event props...) under the ground while the
## match opens. The GPU driver compiles their shaders then, instead of freezing
## a frame when the first building breaks or the first crown appears.

const FRAMES := 4
const DEPTH := -3.0

var game: Game
var _frames := 0


static func run(match_game: Game) -> void:
	var w := WarmUp.new()
	w.game = match_game
	match_game.add_child(w)
	w._fill()


func _fill() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	position = Vector3(game.player.position.x, DEPTH, game.player.position.z)
	var library := ModelLibrary.shared()
	var car := library.flat_mesh(library.pick("car", Vector3.ZERO))
	var building := library.flat_mesh(library.pick("building", Vector3.ZERO))
	# Chunks: the textured outside and the cut faces, with and without shadow.
	var tri := {"p": PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.BACK]),
		"n": PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP]),
		"uv": PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])}
	var chunk: Mesh = game.demolition._build_mesh({"soups": [tri], "cap": tri},
		[building.surface_get_material(0)], Color.WHITE)
	_add(chunk, null, true)
	_add(chunk)
	# Buildings in front of the camera turn see-through.
	var see_through := game.see_through._ghost_material()
	for mesh: Mesh in [car, building, chunk]:
		_add(mesh, see_through)
	_add(Hole._shared_crown_mesh())
	if game.runway != null:
		# The airfield may come into view only later.
		var plane := game.runway._planes[0].get_child(1) as MeshInstance3D
		_add(plane.mesh, null, true)
		_add(plane.mesh, see_through)
	var ring := game.player._ring
	_add(ring.mesh, ring.material_override)
	game.fx.ring(position, 0.01, 0.02, Color.WHITE)
	game.explosions.warm_up(self)
	if game.storm.sample() != null:
		_add(game.storm.sample())
	for body: Edible in game.events.samples():
		var look := body.get_child(body.get_child_count() - 1) as Node3D
		body.remove_child(look)
		look.scale = Vector3.ONE * 0.01
		add_child(look)
		body.free()
	for p: CPUParticles3D in [game.demolition._dust[0], game.fx._bursts[0]]:
		p.global_position = position
		p.restart()
		p.emitting = true
	# Also puts the digits of the "+N" popups into the font texture.
	var label := game.fx._popups[0]
	label.text = "+0123456789"
	label.pixel_size = 0.0001
	label.position = position
	label.visible = true


func _add(mesh: Mesh, material: Material = null, shadow := false) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.scale = Vector3.ONE * 0.01
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _process(_delta: float) -> void:
	_frames += 1
	if _frames < FRAMES:
		# The arrows at the edge of the screen, drawn outside of it.
		var off := Vector2(-500, -500)
		game.hud.set_pointers([{"p": off, "a": 0.0, "c": Color.RED, "d": 1.0, "t": true, "crown": true},
			{"p": off, "a": 0.0, "c": Color.WHITE, "event": true}])
		return
	for p: CPUParticles3D in [game.demolition._dust[0], game.fx._bursts[0]]:
		p.emitting = false
	game.explosions.stop_warm_up()
	if game.fx._popups[0].text == "+0123456789":
		game.fx._popups[0].visible = false
	queue_free()
