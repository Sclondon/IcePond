class_name SpinFx
extends Node3D
## The spin attack's and the jumps' effects, our own take on a Mario Galaxy spin (the user: the
## first ones "look lame and also cause a hitch in the frame rate"). One per penguin, made once and
## reused (no nodes made at the moment of a move), in world space:
## - a swoosh: a bright ribbon trailing each flipper tip round as it whips, fading fast
## - a shock ring of frost spreading flat over the ice
## - glittering star sparkles flung out with drag, twinkling as they fade
## - a little spray of ice off the surface
## - a flash: a soft glow on the penguin and its rim lit up
## Jumps use the same pieces: a glint at the top, a spiral of sparkles through the air, a ring and
## spray on landing (bigger for doubles and triples). The camera's punch is SkateCam's (a quick FOV
## kick). All of it is drawn with four standard materials (unshaded, additive), shared by every
## penguin and drawn once at load (`prewarm`) so their shaders are compiled before the first use.

const WHIP := 0.12                 # seconds into the attack clip that the flippers whip out
const SWOOSH_END := 0.42           # the swoosh is drawn till then...
const SWOOSH_LIFE := 0.16          # ...each piece of it fading over this long
const RING_TIME := 0.3

static var _mats := {}             # name -> StandardMaterial3D, shared
static var _star_tex: ImageTexture
static var _ring_tex: ImageTexture
static var _glow_tex: GradientTexture2D

var skater: Skater
var _t := -1.0                     # time into the attack's effects (-1: none)
var _ribbon: MeshInstance3D
var _ribbon_mesh: ImmediateMesh
var _trail := [[], []]             # per flipper: [[tip, inner, age]]
var _ring: MeshInstance3D
var _ring_t := 1.0                 # 0..1 through the ring spreading (1: none)
var _ring_size := 2.4
var _ring_at := Vector3.ZERO
var _ring_up := Vector3.UP
var _glow: MeshInstance3D
var _glow_t := 1.0
var _glow_size := 1.0
var _apex: CPUParticles3D           # the glint at the top of a jump
var _bursts: Array[CPUParticles3D] = []   # ground bursts (landings, the attack), used in turn
var _burst_i := 0
var _spiral: CPUParticles3D
var _spray: CPUParticles3D


func _ready() -> void:
	top_level = true
	_ribbon_mesh = ImmediateMesh.new()
	_ribbon = MeshInstance3D.new()
	_ribbon.mesh = _ribbon_mesh
	_ribbon.material_override = mat("ribbon")
	_ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ribbon.top_level = true
	add_child(_ribbon)
	_ring = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2, 2)
	_ring.mesh = plane
	_ring.material_override = mat("ring").duplicate()
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	add_child(_ring)
	_glow = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.6)
	_glow.mesh = q
	_glow.material_override = mat("glow").duplicate()
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow.visible = false
	add_child(_glow)
	# Each emitter keeps its amount for good: changing a CPUParticles3D's amount clears every sparkle
	# still alive, and one emitter for the glint and the landing cut the glint off as it landed (the
	# user: "The sparkles when you jump glitch out"). So the glint has its own, and bursts take turns.
	_apex = _make_stars(22)
	add_child(_apex)
	for i in 2:
		var b := _make_stars(34)
		add_child(b)
		_bursts.append(b)
	# the spiral of sparkles a jump leaves through the air: a few at a time, hanging where they were
	_spiral = _make_stars(40)
	_spiral.one_shot = false
	_spiral.explosiveness = 0.0
	_spiral.lifetime = 0.6
	_spiral.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINT
	_spiral.initial_velocity_min = 0.0
	_spiral.initial_velocity_max = 0.3
	_spiral.radial_accel_min = 0.0
	_spiral.radial_accel_max = 0.0
	_spiral.tangential_accel_min = 0.0
	_spiral.tangential_accel_max = 0.0
	_spiral.scale_amount_max = 1.2
	add_child(_spiral)
	_spray = CPUParticles3D.new()
	_spray.amount = 26
	_spray.lifetime = 0.55
	_spray.one_shot = true
	_spray.emitting = false
	_spray.explosiveness = 0.9
	_spray.local_coords = false
	_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_spray.emission_ring_axis = Vector3.UP
	_spray.emission_ring_radius = 0.45
	_spray.emission_ring_inner_radius = 0.2
	_spray.emission_ring_height = 0.02
	_spray.direction = Vector3.UP
	_spray.spread = 70.0
	_spray.initial_velocity_min = 1.0
	_spray.initial_velocity_max = 2.6
	_spray.radial_accel_min = 2.0
	_spray.radial_accel_max = 4.0
	_spray.damping_min = 1.0
	_spray.damping_max = 2.0
	_spray.scale_amount_min = 0.6
	_spray.scale_amount_max = 1.3
	_spray.mesh = Skater._flakes()
	add_child(_spray)


## Starts the spin attack's effects (the whip comes WHIP s later).
func play() -> void:
	_t = 0.0
	_trail = [[], []]


## A jump's moments: "apex" (a glint and a soft glow at the top), "air" on / off (the spiral of
## sparkles), "land" (ring of frost and spray, bigger with `size` 1..3 for single..triple).
func jump(moment: String, size := 1.0) -> void:
	if skater == null:
		return
	match moment:
		"apex":
			_glint(_apex, skater.global_position + skater.up * 0.6, skater.up, 0.5 + 0.25 * size)
		"air":
			_spiral.emitting = true
		"air_off":
			_spiral.emitting = false
		"land":
			_spiral.emitting = false
			_ground_burst(skater.global_position, skater.up, 1.4 + 0.5 * size, 14 + int(6 * size))
			_glow_at(0.8 + 0.2 * size)


func _physics_process(delta: float) -> void:     # in step with the skater's own moves
	if skater == null:
		return
	if _spiral.emitting:
		# the sparkles come off the flippers as it turns, so they wind round in a spiral
		var tips: Array = skater.flipper_tips()
		# stood up the planet's way (not the world's +Y), falling gently toward its centre
		_spiral.global_transform = Transform3D(_frame(skater.up), tips[int(Time.get_ticks_msec() / 40) % 2])
		_spiral.gravity = -skater.up * 1.5
	if _t >= 0.0:
		var before := _t
		_t += delta
		if before < WHIP and _t >= WHIP:
			_ground_burst(skater.global_position, skater.up, 2.6, 34)
			_glow_at(1.0)
		# the swoosh: sample both flipper tips while they whip round
		if _t >= WHIP - 0.02 and _t < SWOOSH_END and skater.mode == Skater.Mode.SPIN_ATTACK:
			var tips: Array = skater.flipper_tips()
			var mid := skater.global_position + skater.up * 0.55
			for i in 2:
				var tip: Vector3 = tips[i]
				(_trail[i] as Array).append([tip, tip.lerp(mid, 0.45), 0.0])
		_draw_ribbon(delta)
		if _t > SWOOSH_END + SWOOSH_LIFE + 0.05:
			_t = -1.0
			_ribbon_mesh.clear_surfaces()
	# the ring of frost spreading
	if _ring_t < 1.0:
		_ring_t = minf(_ring_t + delta / RING_TIME, 1.0)
		var grow := 1.0 - pow(1.0 - _ring_t, 3.0)
		var side := _ring_up.cross(Vector3(0.3, 0.2, 0.9)).normalized()
		_ring.global_transform = Transform3D(Basis(side, _ring_up, side.cross(_ring_up)).orthonormalized().scaled(Vector3.ONE * (0.3 + _ring_size * grow)), _ring_at + _ring_up * 0.03)
		(_ring.material_override as StandardMaterial3D).albedo_color = Color(0.75, 0.92, 1.0) * (1.0 - _ring_t) * 1.4
	_ring.visible = _ring_t < 1.0
	# the glow and the penguin's flash
	if _glow_t < 1.0:
		_glow_t = minf(_glow_t + delta / 0.16, 1.0)
		_glow.global_position = skater.global_position + skater.up * 0.55
		_glow.scale = Vector3.ONE * (0.7 + 0.6 * _glow_t) * _glow_size
		(_glow.material_override as StandardMaterial3D).albedo_color = Color(0.8, 0.95, 1.0) * (1.0 - _glow_t) * 1.2
		skater.flash(1.0 - _glow_t)
	_glow.visible = _glow_t < 1.0


func _ground_burst(at: Vector3, up: Vector3, ring_size: float, stars: int) -> void:
	_ring_t = 0.0
	_ring_at = at
	_ring_up = up
	_ring_size = ring_size
	_burst_i = (_burst_i + 1) % _bursts.size()
	_glint(_bursts[_burst_i], at + up * 0.5, up, 0.6 + 0.4 * clampf(stars / 34.0, 0.0, 1.0))
	var basis := _frame(up)
	_spray.global_transform = Transform3D(basis, at)
	_spray.gravity = -up * 9.0
	_spray.restart()


func _glint(p: CPUParticles3D, at: Vector3, up: Vector3, spread: float) -> void:
	p.global_transform = Transform3D(_frame(up), at)
	p.gravity = -up * 2.5
	p.radial_accel_min = 14.0 * spread
	p.radial_accel_max = 26.0 * spread
	p.restart()


func _glow_at(size: float) -> void:
	_glow_t = 0.0
	_glow_size = size


func _frame(up: Vector3) -> Basis:
	var side := up.cross(Vector3(0.3, 0.2, 0.9)).normalized()
	return Basis(side, up, side.cross(up)).orthonormalized()


func _draw_ribbon(delta: float) -> void:
	_ribbon_mesh.clear_surfaces()
	var any := false
	for i in 2:
		var pts: Array = _trail[i]
		for p in pts:
			p[2] += delta
		while not pts.is_empty() and pts[0][2] > SWOOSH_LIFE:
			pts.pop_front()
		if pts.size() < 2:
			continue
		if not any:
			_ribbon_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			any = true
		for j in pts.size() - 1:
			var a: Array = pts[j]
			var b: Array = pts[j + 1]
			var ka: float = 1.0 - a[2] / SWOOSH_LIFE
			var kb: float = 1.0 - b[2] / SWOOSH_LIFE
			var ca := Color(0.85, 0.97, 1.0) * ka * ka * 1.6
			var cb := Color(0.85, 0.97, 1.0) * kb * kb * 1.6
			var ci := Color(0, 0, 0, 0)
			# the outer edge bright, fading to nothing toward the body
			_tri(a[0], ca, b[0], cb, b[1], ci)
			_tri(a[0], ca, b[1], ci, a[1], ci)
	if any:
		_ribbon_mesh.surface_end()


func _tri(p0: Vector3, c0: Color, p1: Vector3, c1: Color, p2: Vector3, c2: Color) -> void:
	_ribbon_mesh.surface_set_color(c0)
	_ribbon_mesh.surface_add_vertex(p0)
	_ribbon_mesh.surface_set_color(c1)
	_ribbon_mesh.surface_add_vertex(p1)
	_ribbon_mesh.surface_set_color(c2)
	_ribbon_mesh.surface_add_vertex(p2)


## Star sparkles: flung out round a point, slowed by drag, twinkling as they fade.
static func _make_stars(count: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = count
	p.lifetime = 0.75
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.92
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.5
	p.emission_ring_inner_radius = 0.3
	p.emission_ring_height = 0.35
	p.direction = Vector3.UP
	p.spread = 35.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.0
	p.radial_accel_min = 14.0
	p.radial_accel_max = 26.0
	p.tangential_accel_min = 10.0
	p.tangential_accel_max = 18.0
	p.damping_min = 5.0
	p.damping_max = 8.0
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.8
	var size := Curve.new()
	size.add_point(Vector2(0, 0.4))
	size.add_point(Vector2(0.12, 1.0))
	size.add_point(Vector2(1, 0.0))
	p.scale_amount_curve = size
	# twinkle: brightness steps up and down as it fades
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 1))
	ramp.add_point(0.25, Color(0.7, 0.92, 1.0, 1))
	ramp.add_point(0.4, Color(1.0, 1.0, 1.0, 1))
	ramp.add_point(0.55, Color(0.45, 0.7, 1.0, 1))
	ramp.add_point(0.7, Color(0.9, 0.97, 1.0, 1))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.3, 0.5, 1.0, 0))
	p.color_ramp = ramp
	p.hue_variation_min = -0.04
	p.hue_variation_max = 0.06
	var q := QuadMesh.new()
	q.size = Vector2(0.3, 0.3)
	q.material = mat("star")
	p.mesh = q
	return p


## A burst of star sparkles out of a smashed crystal (made per smash; its material is the shared one).
static func sparkles(parent: Node, at: Vector3, up: Vector3) -> void:
	var p := _make_stars(30)
	p.radial_accel_min = 6.0
	p.radial_accel_max = 12.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.3
	p.spread = 180.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5
	p.gravity = -up * 4.0
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)


## The shared materials: "ribbon" (vertex colours), "ring", "glow" and "star", all unshaded and
## added onto what is behind.
static func mat(name: String) -> StandardMaterial3D:
	if _mats.is_empty():
		_make_textures()
		for n in ["ribbon", "ring", "glow", "star"]:
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.no_depth_test = false
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			match n:
				"ribbon":
					m.vertex_color_use_as_albedo = true
				"ring":
					m.albedo_texture = _ring_tex
				"glow":
					m.albedo_texture = _glow_tex
					m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
				"star":
					m.albedo_texture = _star_tex
					m.vertex_color_use_as_albedo = true
					m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			_mats[n] = m
	return _mats[name]


## Painted once in code (pictures, not shader maths): a four-pointed star with a bright core and soft
## glow, and a frost ring.
static func _make_textures() -> void:
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		for x in s:
			var u := (x + 0.5) / s * 2.0 - 1.0
			var v := (y + 0.5) / s * 2.0 - 1.0
			var r := sqrt(u * u + v * v)
			var core := exp(-r * r * 60.0)
			var halo := exp(-r * 5.0) * 0.45
			var spikes := exp(-absf(u) * 26.0) * exp(-absf(v) * 2.6) + exp(-absf(v) * 26.0) * exp(-absf(u) * 2.6)
			var diag := (exp(-absf(u - v) * 30.0) + exp(-absf(u + v) * 30.0)) * exp(-r * 5.0) * 0.35
			var a := clampf(core + halo + spikes * 0.8 + diag, 0.0, 1.0) * clampf((1.0 - r) * 3.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()     # (sampled with mipmaps: without them the texture reads empty on Compatibility)
	_star_tex = ImageTexture.create_from_image(img)
	var n := 128
	var ring := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (x + 0.5) / n * 2.0 - 1.0
			var v := (y + 0.5) / n * 2.0 - 1.0
			var r := sqrt(u * u + v * v)
			var band := exp(-pow((r - 0.86) / 0.06, 2.0))
			var inner := smoothstep(0.3, 0.85, r) * (1.0 - smoothstep(0.85, 0.9, r)) * 0.25
			ring.set_pixel(x, y, Color(1, 1, 1, clampf(band + inner, 0.0, 1.0)))
	ring.generate_mipmaps()
	_ring_tex = ImageTexture.create_from_image(ring)
	_glow_tex = GradientTexture2D.new()
	_glow_tex.fill = GradientTexture2D.FILL_RADIAL
	_glow_tex.fill_from = Vector2(0.5, 0.5)
	_glow_tex.fill_to = Vector2(0.5, 0.0)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.add_point(0.3, Color(1, 1, 1, 0.35))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
	_glow_tex.gradient = g


## Draws every effect material once, tiny, just in front of the camera, so their shaders are
## compiled during loading rather than at the first use (the usual cure for a first-use hitch,
## worst on the web). Frees itself after a few frames.
static func prewarm(parent: Node, cam: Camera3D) -> void:
	var holder := Node3D.new()
	parent.add_child(holder)
	var at := cam.global_transform * Vector3(0, 0, -1.0)
	var i := 0
	for n in ["ribbon", "ring", "glow", "star"]:
		var q := QuadMesh.new()
		q.size = Vector2(0.002, 0.002)
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = mat(n)
		holder.add_child(mi)
		mi.global_position = at + cam.global_basis.x * 0.001 * i
		i += 1
	var stars := _make_stars(4)
	holder.add_child(stars)
	stars.global_position = at
	stars.emitting = true
	var tree := parent.get_tree()
	for _f in 4:
		await tree.process_frame
	holder.queue_free()
