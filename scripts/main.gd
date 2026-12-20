extends Node3D
## The scene: a snowy planetoid in space with a frozen pond on its top, decorated trees round
## it, falling snow, and one skating penguin you steer. Built here in code from the models.
##
## Flags (after --): --shot=<png> --frames=<n> saves one picture and quits (tests/shots);
## --demo drives the penguin by itself.

const POND := preload("res://models/pond/pond.glb")
const ICE := preload("res://shaders/ice.gdshader")
const SNOW := preload("res://shaders/snow.gdshader")
const SKY := preload("res://shaders/space_sky.gdshader")
const NOISE := preload("res://textures/ice/noise.png")
const MARKS := preload("res://textures/ice/ice_marks.png")
const FOG := preload("res://textures/ice/ice_fog.png")

## Where the trees stand, (position, the ground's up there): from tools/build_pond.py.
const TREES := [
	[Vector3(20.43, 8.85, 0.57), Vector3(0.917, 0.398, 0.029)],
	[Vector3(15.24, 11.72, 11.32), Vector3(0.685, 0.527, 0.504)],
	[Vector3(6.46, 13.56, 16.49), Vector3(0.290, 0.611, 0.737)],
	[Vector3(-0.58, 14.88, 16.61), Vector3(-0.031, 0.666, 0.745)],
	[Vector3(-14.11, 11.02, 13.29), Vector3(-0.632, 0.491, 0.600)],
	[Vector3(-18.65, 11.73, 3.66), Vector3(-0.836, 0.525, 0.161)],
	[Vector3(-18.16, 11.80, -5.19), Vector3(-0.811, 0.538, -0.230)],
	[Vector3(-11.80, 12.82, -13.90), Vector3(-0.536, 0.572, -0.620)],
	[Vector3(-4.40, 13.86, -16.95), Vector3(-0.199, 0.616, -0.762)],
	[Vector3(6.62, 13.23, -16.68), Vector3(0.296, 0.590, -0.751)],
	[Vector3(15.89, 12.88, -8.90), Vector3(0.710, 0.588, -0.388)],
	[Vector3(6.70, -19.75, 7.97), Vector3(0.294, -0.878, 0.378)],
	[Vector3(15.27, -2.92, -15.98), Vector3(0.674, -0.131, -0.727)],
	[Vector3(4.45, -8.27, 20.19), Vector3(0.201, -0.356, 0.913)],
	[Vector3(4.03, -21.56, -4.17), Vector3(0.179, -0.973, -0.145)],
	[Vector3(19.29, -10.25, -4.76), Vector3(0.842, -0.474, -0.256)],
]

var skater: Skater
var cam: SkateCam
var ice_material: ShaderMaterial
## The feet's trails in the ice, read by the ice shader.
var trails: IceTrails
## The CPU penguins' heads, and every skater on the planet (the player first).
var bots: Array[SkaterBot] = []
var skaters: Array = []
const BOT_COUNT := 6
var _frame := 0
var _snow: CPUParticles3D
var _snow_follow: Node3D
var _args := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Controls.setup()
	_world()
	_planet()
	_trees()
	PondFish.populate(self)
	skater = Skater.new()
	skater.name = "Skater"
	add_child(skater)
	skater.place(Vector3(0.1, 1.0, 0.25).normalized() * Planet.R_ICE, Vector3(0, 0, -1))
	skater.scratch = trails.mark
	skaters.append(skater)
	_bots(int(_args.get("bots", str(BOT_COUNT))))
	cam = SkateCam.new()
	cam.skater = skater
	cam.process_physics_priority = 10
	add_child(cam)
	cam.current = true
	cam.snap()
	_falling_snow()
	var ui := CanvasLayer.new()
	add_child(ui)
	ui.add_child(TouchControls.new())


func _world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = SKY
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.45, 0.70)
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_hdr_threshold = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.82, 0.62)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 45.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun)
	sun.look_at_from_position(Vector3(30, 22, 18), Vector3.ZERO, Vector3.UP)
	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.5, 0.56, 0.95)
	fill.light_energy = 0.35
	fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(fill)
	fill.look_at_from_position(Vector3(-20, -10, -25), Vector3.ZERO, Vector3.UP)


func _planet() -> void:
	var pond := POND.instantiate()
	add_child(pond)
	var snow := ShaderMaterial.new()
	snow.shader = SNOW
	snow.set_shader_parameter(&"noise_tex", NOISE)
	snow.set_shader_parameter(&"noise_scale", 0.09)
	trails = IceTrails.new()
	add_child(trails)
	ice_material = ShaderMaterial.new()
	ice_material.shader = ICE
	ice_material.set_shader_parameter(&"marks", MARKS)
	ice_material.set_shader_parameter(&"fog_map", FOG)
	ice_material.set_shader_parameter(&"noise_tex", NOISE)
	ice_material.set_shader_parameter(&"scratches", trails.get_texture())
	for n in ["ground", "snowbanks", "ice_surface"]:
		var mi := _mesh(pond, n)
		if mi == null:
			push_warning("pond.glb has no " + n)
			continue
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, ice_material if n == "ice_surface" else snow)
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = mi.mesh.create_trimesh_shape()
		body.add_child(shape)
		add_child(body)
		body.global_transform = mi.global_transform
	_mesh(pond, "ice_surface").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _mesh(root: Node, name: String) -> MeshInstance3D:
	var n := root.find_child(name, true, false)
	if n is MeshInstance3D:
		return n
	if n != null:
		for c in n.get_children():
			if c is MeshInstance3D:
				return c
	return null


func _trees() -> void:
	var obstacles := []
	for i in TREES.size():
		var at: Vector3 = TREES[i][0]
		var n: Vector3 = (TREES[i][1] as Vector3).normalized()
		var t := DecoratedTree.new()
		t.variant = i % 3
		t.tree_seed = 3 + i * 7
		t.low = i >= 11
		var side := n.cross(Vector3(0.3, 0.1, 1.0)).normalized()
		t.transform = Transform3D(Basis(side, n, side.cross(n)).orthonormalized(), at)
		add_child(t)
		obstacles.append({"at": at, "radius": 0.9 + 0.25 * (i % 3)})
	# the rim rocks block too, roughly
	skater_obstacles = obstacles


var skater_obstacles := []


func _falling_snow() -> void:
	_snow_follow = Node3D.new()
	add_child(_snow_follow)
	_snow = CPUParticles3D.new()
	_snow.amount = 450
	_snow.lifetime = 9.0
	_snow.preprocess = 9.0
	_snow.local_coords = true
	_snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_snow.emission_box_extents = Vector3(16, 1, 16)
	_snow.position = Vector3(0, 11, 0)
	_snow.direction = Vector3(0, -1, 0)
	_snow.spread = 15.0
	_snow.initial_velocity_min = 0.4
	_snow.initial_velocity_max = 1.0
	_snow.gravity = Vector3(0, -0.9, 0)
	_snow.scale_amount_min = 0.5
	_snow.scale_amount_max = 1.3
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.07)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var dot := GradientTexture2D.new()
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(0.5, 0.0)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	dot.gradient = g
	m.albedo_texture = dot
	q.material = m
	_snow.mesh = q
	_snow_follow.add_child(_snow)


## CPU penguins spread round the pond, each its own clothes.
func _bots(count: int) -> void:
	for i in count:
		var b := Skater.new()
		b.name = "Bot%d" % i
		add_child(b)
		var phi := TAU * (i + 0.5) / count
		var theta := Planet.pond_angle(phi) * 0.55
		var at := Vector3(sin(theta) * cos(phi), cos(theta), sin(theta) * sin(phi)) * Planet.R_ICE
		b.place(at, Vector3(-sin(phi), 0, cos(phi)))
		b.scratch = trails.mark
		b.scratch_id = 2 * (i + 1)
		b.dress(Skater.random_look(100 + i))
		skaters.append(b)
		bots.append(SkaterBot.new(b, 7 + i * 13))
	for bot in bots:
		bot.others = skaters


## Penguins don't pass through each other: overlapping pairs are pushed apart and stop closing.
func _separate() -> void:
	for i in skaters.size():
		for j in range(i + 1, skaters.size()):
			var a: Skater = skaters[i]
			var b: Skater = skaters[j]
			var d := a.position - b.position
			var dist := d.length()
			if dist > 0.8 or dist < 0.0001:
				continue
			var n := d / dist
			var fix := (0.8 - dist) * 0.5
			a.position += n * fix
			b.position -= n * fix
			var closing := (b.vel - a.vel).dot(n)
			if closing > 0.0:
				a.vel += n * closing * 0.5
				b.vel -= n * closing * 0.5
				a.vel -= a.up * a.vel.dot(a.up)
				b.vel -= b.up * b.vel.dot(b.up)


func _physics_process(delta: float) -> void:
	if skater.obstacles.is_empty():
		for s in skaters:
			s.obstacles = skater_obstacles
	for bot in bots:
		var plan: Array = bot.think(delta)
		bot.skater.drive(delta, plan[0], plan[1], plan[2])
	var s := Controls.stick()
	var up := skater.up
	var cf := -cam.global_basis.z
	cf = (cf - up * cf.dot(up)).normalized()
	var cr := cf.cross(up)
	var want := cr * s.x + cf * (-s.y)
	if _args.has("demo"):
		want = _demo_want(up)
	var pressed := {}
	var held := {}
	for a in Controls.ACTIONS:
		pressed[a] = Input.is_action_just_pressed(a)
		held[a] = Input.is_action_pressed(a)
	skater.drive(delta, want, pressed, held)
	_separate()
	_frame += 1
	# snow falls round the skater, along its up
	_snow_follow.global_transform = Transform3D(Basis(skater.right(), skater.up, -skater.fwd), skater.global_position)
	if _args.has("shot") and _frame == int(_args.get("frames", "120")):
		_save_shot(_args["shot"])


func _demo_want(up: Vector3) -> Vector3:
	var t := _frame / 60.0
	var dir := skater.travel().rotated(up, sin(t * 0.7) * 0.6)
	return dir



func _save_shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("SHOT ", path)
	get_tree().quit()
