extends Node3D
## The scene: a snowy planetoid in space with a frozen pond on its top, decorated trees round
## it, falling snow, and one skating penguin you steer. Built here in code from the models.
##
## Flags (after --): --shot=<png> --frames=<n> saves one picture and quits (tests/shots);
## --demo drives the penguin by itself.

const POND := preload("res://models/pond/pond.glb")
const ICE := preload("res://shaders/ice.gdshader")
const SNOW := preload("res://shaders/snow.gdshader")
const NOISE := preload("res://textures/ice/noise.png")
const FOG := preload("res://textures/ice/ice_fog.png")

## Where the trees stand on the snow islands, (position, up: straight out from the planet's
## centre): the TREE lines of tools/build_pond.py.
const TREES := [
	[Vector3(-10.82, 17.16, 9.52), Vector3(-0.483, 0.766, 0.425)],
	[Vector3(-9.51, 16.36, 11.90), Vector3(-0.425, 0.732, 0.532)],
	[Vector3(-7.29, 18.43, 10.63), Vector3(-0.324, 0.819, 0.473)],
	[Vector3(12.88, 14.86, -10.83), Vector3(0.574, 0.662, -0.482)],
	[Vector3(14.03, 15.76, -7.77), Vector3(0.624, 0.701, -0.346)],
	[Vector3(11.73, 17.90, -6.42), Vector3(0.525, 0.801, -0.287)],
	[Vector3(12.90, 3.98, 17.99), Vector3(0.574, 0.177, 0.800)],
	[Vector3(11.82, 6.87, 17.70), Vector3(0.529, 0.307, 0.791)],
	[Vector3(-19.30, 0.41, -11.47), Vector3(-0.860, 0.018, -0.511)],
	[Vector3(-20.37, 5.35, -7.47), Vector3(-0.912, 0.239, -0.334)],
	[Vector3(-6.68, -9.63, -19.03), Vector3(-0.299, -0.431, -0.851)],
	[Vector3(-7.54, -6.38, -20.15), Vector3(-0.336, -0.284, -0.898)],
	[Vector3(-1.15, -14.87, 16.76), Vector3(-0.051, -0.663, 0.747)],
	[Vector3(-2.64, -16.79, 14.56), Vector3(-0.118, -0.750, 0.651)],
	[Vector3(10.88, -19.54, -2.78), Vector3(0.483, -0.867, -0.123)],
	[Vector3(-4.23, -22.10, -0.68), Vector3(-0.188, -0.982, -0.030)],
]
## Things further from the camera than this (m) are round the planet's curve, out of sight, and
## not drawn: the frozen patches and fish, and (further) the trees.
const FROZEN_RANGE := 20.0
const TREE_RANGE := 32.0

var skater: Skater
var cam: SkateCam
var ice_material: ShaderMaterial
## The feet's trails in the ice, read by the ice shader.
var trails: IceTrails
## Everyone else on the pond: other players and CPU penguins (online or offline).
var arena: Arena
const BOT_COUNT := 6
var snow_material: ShaderMaterial
var galaxy: Galaxy
var course: Course
var crystals: IceCrystals
var judges: Judges
var combo: Combo
var sleds: Sleds
var _posted := 0
var _frame := 0
var _snow: CPUParticles3D
var _snow_follow: Node3D
var _args := {}
## Most 3D pixels drawn on a phone (about a twice-dense phone screen; a three-times one has ~3 million).
const PHONE_3D_PIXELS := 1300000.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	# phones in a browser (an iPad says it is a Mac, so: a Mac with a touch screen)
	Worlds.low_mem = _args.has("lowmem") or OS.has_feature("web_ios") or OS.has_feature("web_android") \
			or (OS.has_feature("web_macos") and DisplayServer.is_touchscreen_available())
	Controls.setup()
	if Worlds.low_mem:
		get_viewport().size_changed.connect(_fit_3d)
		_fit_3d()
	_world()
	_planet()
	_trees()
	PondFish.populate(self)
	skater = Skater.new()
	skater.name = "Skater"
	skater.main_cloth = true
	skater.look = _player_look()
	add_child(skater)
	skater.place(Vector3(0.1, 1.0, 0.25).normalized() * Planet.R_ICE, Vector3(0, 0, -1))
	skater.scratch = trails.mark
	skater.obstacles = skater_obstacles
	arena = Arena.new()
	arena.world = self
	arena.player = skater
	arena.trails = trails
	arena.obstacles = skater_obstacles
	arena.offline_count = int(_args.get("bots", str(BOT_COUNT)))
	add_child(arena)
	arena.start(_server())
	# the other planetoids and the launch stars between them (see CLAUDE.md, "Decision: the galaxy")
	Worlds.trails = [trails]
	galaxy = Galaxy.new()
	galaxy.ice_material = ice_material
	galaxy.snow_material = snow_material
	galaxy.skaters = arena.skaters
	galaxy.obstacles = skater_obstacles
	add_child(galaxy)
	# ice crystals to smash, and judges on the snow who score the player's tricks
	crystals = IceCrystals.new()
	crystals.obstacles = skater_obstacles
	crystals.skaters = arena.skaters
	crystals.player = skater
	add_child(crystals)
	judges = Judges.new()
	judges.player = skater
	judges.obstacles = skater_obstacles
	add_child(judges)
	skater.trick.connect(judges.on_trick)
	# slalom gates and rings
	course = Course.new()
	course.player = skater
	course.skaters = arena.skaters
	course.obstacles = skater_obstacles
	add_child(course)
	course.scored.connect(_on_course)
	SkaterBot.galaxy = galaxy
	SkaterBot.course = course
	sleds = Sleds.new()
	sleds.skaters = arena.skaters
	add_child(sleds)
	cam = SkateCam.new()
	cam.skater = skater
	cam.process_physics_priority = 10
	add_child(cam)
	cam.current = true
	cam.snap()
	SpinFx.prewarm(self, cam)     # the effects' shaders compiled now, not at the first spin
	_falling_snow()
	var ui := CanvasLayer.new()
	add_child(ui)
	ui.add_child(TouchControls.new())
	# the combo (scored tricks) and its readout; a banked combo goes to the arcade's leaderboard
	combo = Combo.new()
	combo.skater = skater
	ui.add_child(combo)
	skater.trick.connect(combo.add)
	course.scored.connect(func(kind: String) -> void: combo.add(kind))
	crystals.smashed.connect(func(_at: Vector3, by: Skater) -> void:
		if by == skater:
			combo.add("crystal"))
	judges.card.connect(func(_score: int) -> void:
		if combo.active():
			combo.add("card"))
	combo.banked.connect(_post_score)


## Phones: the 3D is drawn at no more than PHONE_3D_PIXELS and scaled up to the screen, so its
## buffers (colour, depth, glow: ~17 bytes a pixel) stay small on a phone's three-times-dense screen.
func _fit_3d() -> void:
	var size := DisplayServer.window_get_size()
	var px := maxf(float(size.x * size.y), 1.0)
	var most := float(_args.get("px3d", str(PHONE_3D_PIXELS)))
	get_viewport().scaling_3d_scale = clampf(sqrt(most / px), 0.25, 1.0)


## A banked combo to the arcade's leaderboard (best single combo; the site keeps the best).
func _post_score(total: int) -> void:
	if total <= _posted or not OS.has_feature("web"):
		return                         # (only a better one than this visit has sent)
	_posted = total
	JavaScriptBridge.eval("window.parent.postMessage({type: 'PLAYER_DIED', score: %d}, '*')" % total)

## A clean slalom run: the judges near by score it.
func _on_course(kind: String) -> void:
	if kind == "slalom":
		judges.on_trick("slalom", true)


func _world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var space := SpaceSky.new()
	add_child(space)
	env.sky = space.sky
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
	if Worlds.low_mem:
		# the shadow map is 4096 square by default on the web (32 MB); a phone app's own default is 2048
		RenderingServer.directional_shadow_atlas_set_size(2048, true)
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
	snow_material = snow
	trails = IceTrails.new()
	add_child(trails)
	ice_material = ShaderMaterial.new()
	ice_material.shader = ICE
	ice_material.set_shader_parameter(&"marks", load("res://textures/ice/ice_marks_1k.png" if Worlds.low_mem else "res://textures/ice/ice_marks.png"))
	ice_material.set_shader_parameter(&"fog_map", FOG)
	ice_material.set_shader_parameter(&"noise_tex", NOISE)
	ice_material.set_shader_parameter(&"scratches", trails.get_texture())
	snow_material.set_shader_parameter(&"grooves", trails.get_texture())     # belly slides' grooves
	snow_material.set_shader_parameter(&"groove", 1.0)
	for n in ["ground", "ice_surface"]:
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
	# the frozen patches under the ice: only those near enough to be seen are drawn
	for c in pond.find_children("frozen_*", "", true, false):
		_cull(c, FROZEN_RANGE)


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
		_cull.call_deferred(t, TREE_RANGE)
		obstacles.append({"at": at, "radius": 0.9 + 0.25 * (i % 3)})
	skater_obstacles = obstacles


var skater_obstacles := []


## Stops drawing everything under `n` further than `range_m` from the camera.
func _cull(n: Node, range_m: float) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).visibility_range_end = range_m
	for c in n.get_children():
		_cull(c, range_m)


func _falling_snow() -> void:
	_snow_follow = Node3D.new()
	add_child(_snow_follow)
	_snow = CPUParticles3D.new()
	_snow.amount = 450
	_snow.lifetime = 9.0
	_snow.preprocess = 9.0
	_snow.local_coords = false     # flakes stay where they fall; only where new ones appear follows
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


func _physics_process(delta: float) -> void:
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
	arena.step(delta)
	sleds.step(delta)
	_frame += 1
	# snow falls round the skater toward the planet's centre; the box goes with it but never turns
	# with its facing (world space flakes, gravity along the local down)
	_snow_follow.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, skater.up)), skater.global_position)
	_snow.gravity = -skater.up * 0.9
	if _args.has("shot") and _frame == int(_args.get("frames", "120")):
		_save_shot(_args["shot"])


## Where the arena is: the site's server, or --server=<url> / ?server=<url>; none with --offline /
## ?offline, and none for test scripts unless they give --server.
func _server() -> String:
	var query := {}
	if OS.has_feature("web"):
		var search: Variant = JavaScriptBridge.eval("location.search", true)
		if search is String:
			for part in (search as String).trim_prefix("?").split("&", false):
				var kv := part.split("=", true, 1)
				query[kv[0]] = kv[1].uri_decode() if kv.size() > 1 else "1"
	if _args.has("offline") or query.has("offline"):
		return ""
	if _args.has("server"):
		return _args["server"]
	if query.has("server"):
		return query["server"]
	if get_tree().get_script() != null:
		return ""
	return Arena.SERVER


## The player's clothes: a random mix each visit, so the room isn't all one penguin.
func _player_look() -> Dictionary:
	return Skater.random_look(randi())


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
