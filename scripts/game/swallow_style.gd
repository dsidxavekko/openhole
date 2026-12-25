class_name SwallowStyle
extends RefCounted
## Turns the pooled eat burst of MatchFx into the chosen swallow effect.
## Everything but the default (Cosmetics.Swallow.BURST) is set up here.

## Most particles of one burst at full quality, per Cosmetics.Swallow.
const MAX_AMOUNT := [18, 20, 9, 2, 16]


## Once per pooled emitter, after the default setup.
static func setup(p: CPUParticles3D, kind: int) -> void:
	match kind:
		Cosmetics.Swallow.CONFETTI:
			var quad := QuadMesh.new()
			quad.size = Vector2(0.4, 0.24)
			var m := CosmeticShapes.material(true)
			quad.material = m
			p.mesh = quad
			p.lifetime = 0.9
			p.spread = 55.0
			p.gravity = Vector3(0, -9, 0)
			p.initial_velocity_min = 3.5
			p.initial_velocity_max = 6.5
			p.angle_min = -180.0
			p.angle_max = 180.0
			p.color_initial_ramp = _confetti_colors()
		Cosmetics.Swallow.STARS:
			_use(p, CosmeticShapes.disc(10, 0.45), true)
			p.lifetime = 0.8
			p.spread = 75.0
			p.gravity = Vector3(0, -3, 0)
			p.initial_velocity_min = 2.0
			p.initial_velocity_max = 4.0
			p.angle_min = -35.0
			p.angle_max = 35.0
			p.scale_amount_curve = _curve(1.0, 0.2)
		Cosmetics.Swallow.RIPPLE:
			_use(p, CosmeticShapes.ring(0.74, 32, true), false)
			p.lifetime = 0.55
			# The second ring follows the first one.
			p.explosiveness = 0.7
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINT
			p.gravity = Vector3.ZERO
			p.initial_velocity_min = 0.0
			p.initial_velocity_max = 0.0
			p.scale_amount_curve = _curve(0.25, 1.0)
			p.color_ramp = _fade()
		Cosmetics.Swallow.VORTEX:
			_use(p, CosmeticShapes.disc(8, 1.0), true)
			p.lifetime = 0.55
			p.explosiveness = 0.85
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
			p.emission_ring_axis = Vector3.UP
			p.emission_ring_height = 0.1
			# Any gravity gives the tangential pull its axis.
			p.gravity = Vector3(0, -0.5, 0)
			p.initial_velocity_min = 0.0
			p.initial_velocity_max = 0.0
			p.scale_amount_curve = _curve(1.0, 0.35)


## Fires one non-default burst. `size` is the eaten object's extent.
static func burst(p: CPUParticles3D, kind: int, at: Vector3, color: Color, size: float, hole_radius: float,
		graphics: int) -> void:
	# Two sizes at most: every change of the amount allocates new buffers.
	var amount: int = 10 if size < 2.0 else MAX_AMOUNT[kind]
	var lift := 0.3
	match kind:
		Cosmetics.Swallow.CONFETTI:
			p.color = Color.WHITE
			p.scale_amount_min = 0.8
			p.scale_amount_max = 1.3
		Cosmetics.Swallow.STARS:
			amount = 6 if size < 2.0 else MAX_AMOUNT[kind]
			p.color = Color("ffd60a")
			p.scale_amount_min = 0.3
			p.scale_amount_max = 0.5
		Cosmetics.Swallow.RIPPLE:
			amount = MAX_AMOUNT[kind]
			p.color = color.lightened(0.15)
			var r := maxf(size, hole_radius) * 1.3 + 0.6
			p.scale_amount_min = r
			p.scale_amount_max = r
		Cosmetics.Swallow.VORTEX:
			amount = MAX_AMOUNT[kind]
			p.color = color
			var r := maxf(size, hole_radius) + 0.9
			# Big objects widen the swirl, not the dots.
			var dot := minf(0.17 + r * 0.02, 0.32)
			p.emission_ring_radius = r
			p.emission_ring_inner_radius = r * 0.7
			var pull := 2.0 * r / (p.lifetime * p.lifetime)
			p.radial_accel_min = -pull
			p.radial_accel_max = -pull * 0.8
			p.tangential_accel_min = pull * 0.9
			p.tangential_accel_max = pull * 1.1
			p.scale_amount_min = dot * 0.7
			p.scale_amount_max = dot * 1.3
	# The object is already under the surface: draw above the ground.
	p.global_position = Vector3(at.x, maxf(at.y, 0.0) + lift, at.z)
	var n := amount if kind == Cosmetics.Swallow.RIPPLE else GraphicsQuality.particle_count(graphics, amount)
	if p.amount != n:
		p.amount = n
	p.restart()
	p.emitting = true


static func _use(p: CPUParticles3D, mesh: ArrayMesh, billboard: bool) -> void:
	mesh.surface_set_material(0, CosmeticShapes.material(billboard))
	p.mesh = mesh


static func _curve(from: float, to: float) -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0, from))
	c.add_point(Vector2(1, to))
	return c


static func _fade() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color.WHITE)
	g.set_color(1, Color(1, 1, 1, 0))
	return g


static func _confetti_colors() -> Gradient:
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8])
	g.colors = PackedColorArray([Color("f72585"), Color("ffd60a"), Color("80ed99"), Color("4cc9f0"), Color("b388eb")])
	return g
