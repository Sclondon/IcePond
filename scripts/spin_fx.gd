class_name SpinFx
extends Node3D
## The spin attack's effects (our own look): a swirl of ice sparkles whipped round the penguin and
## a ring of frosty air spreading out flat from it. World space: it stays where the attack was.
## Standard materials only (no new shader). Frees itself when done.

const LIFE := 0.55

static var _sparkle_mesh: QuadMesh
static var _ring_mesh: TorusMesh

var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _t := 0.0


## One burst at `at`, flat on the ground under `up`, swirling the way `spin` says (+1 to the left).
static func burst(parent: Node, at: Vector3, up: Vector3, spin := 1.0) -> void:
	var fx := SpinFx.new()
	parent.add_child(fx)
	var side := up.cross(Vector3(0.3, 0.1, 0.9)).normalized()
	fx.global_transform = Transform3D(Basis(side, up, side.cross(up)).orthonormalized(), at)
	fx._build(spin)


func _build(spin: float) -> void:
	# sparkles whipped round in a ring, flung out and up a little, falling back to the planet
	var p := CPUParticles3D.new()
	p.amount = 46
	p.lifetime = 0.5
	p.one_shot = true
	p.explosiveness = 0.85
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.55
	p.emission_ring_inner_radius = 0.35
	p.emission_ring_height = 0.5
	p.position = Vector3(0, 0.55, 0)
	p.direction = Vector3(0, 1, 0)
	p.spread = 25.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.6
	p.tangential_accel_min = 26.0 * spin
	p.tangential_accel_max = 34.0 * spin
	p.radial_accel_min = 4.0
	p.radial_accel_max = 8.0
	p.damping_min = 2.0
	p.damping_max = 3.0
	p.gravity = -global_basis.y * 3.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var fade := Curve.new()
	fade.add_point(Vector2(0, 1))
	fade.add_point(Vector2(1, 0))
	p.scale_amount_curve = fade
	p.mesh = _sparkle()
	add_child(p)
	p.emitting = true
	# the ring of frosty air
	_ring = MeshInstance3D.new()
	_ring.mesh = _torus()
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ring_mat.albedo_color = Color(0.6, 0.85, 1.0, 0.8)
	_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.position = Vector3(0, 0.35, 0)
	_ring.scale = Vector3.ONE * 0.4
	add_child(_ring)


func _process(delta: float) -> void:
	_t += delta
	var k := clampf(_t / 0.32, 0.0, 1.0)
	var grow := 1.0 - pow(1.0 - k, 3.0)
	_ring.scale = Vector3(0.4 + 1.9 * grow, 1.0 - 0.6 * k, 0.4 + 1.9 * grow)
	_ring_mat.albedo_color.a = 0.8 * (1.0 - k)
	_ring.visible = k < 1.0
	if _t > LIFE + 0.1:
		queue_free()


## A burst of sparkles out of a smashed crystal, every way, falling back to the planet.
static func sparkles(parent: Node, at: Vector3, up: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.amount = 40
	p.lifetime = 0.7
	p.one_shot = true
	p.explosiveness = 0.95
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.35
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.0
	p.damping_min = 2.0
	p.damping_max = 4.0
	p.gravity = -up * 5.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.6
	var fade := Curve.new()
	fade.add_point(Vector2(0, 1))
	fade.add_point(Vector2(1, 0))
	p.scale_amount_curve = fade
	p.mesh = _sparkle()
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)

static func _sparkle() -> QuadMesh:
	if _sparkle_mesh == null:
		_sparkle_mesh = QuadMesh.new()
		_sparkle_mesh.size = Vector2(0.09, 0.09)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = Color(0.75, 0.92, 1.0)
		var dot := GradientTexture2D.new()
		dot.fill = GradientTexture2D.FILL_RADIAL
		dot.fill_from = Vector2(0.5, 0.5)
		dot.fill_to = Vector2(0.5, 0.0)
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.add_point(0.25, Color(0.8, 0.95, 1.0, 0.8))
		g.set_color(g.get_point_count() - 1, Color(0.6, 0.85, 1, 0))
		dot.gradient = g
		m.albedo_texture = dot
		_sparkle_mesh.material = m
	return _sparkle_mesh


static func _torus() -> TorusMesh:
	if _ring_mesh == null:
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.82
		_ring_mesh.outer_radius = 1.0
		_ring_mesh.rings = 32
		_ring_mesh.ring_segments = 6
	return _ring_mesh
