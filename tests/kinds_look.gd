extends SceneTree
## Every kind of penguin in a row, dressed, from the front, the side, the back and above (four pictures), to check the
## models, their clothes and crests. In a window (it needs a renderer):
##   godot --path . --audio-driver Dummy --position 400,1500 --resolution 1600x700 -s res://tests/kinds_look.gd -- <out_prefix> [clip]

var f := 0
var cam: Camera3D
var out := "user://kinds"
var penguins: Array = []


func _initialize() -> void:
	pass


func _setup() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var clip: String = args[1] if args.size() > 1 else "fwd"
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.32, 0.36, 0.44)
	env.environment.ambient_light_color = Color(0.7, 0.75, 0.85)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	world.add_child(sun)
	var looks := [
		{"scarf": [Skater.PALETTE[0], Skater.PALETTE[1]], "beanie_bobble": [Skater.PALETTE[2], Skater.PALETTE[6]]},
		{"scarf": [Skater.PALETTE[3], Skater.PALETTE[6]], "earmuffs": [Skater.PALETTE[4], Skater.PALETTE[4]]},
		{"beanie": [Skater.PALETTE[5], Skater.PALETTE[5]]},
	]
	for i in Skater.KINDS.size():
		var s := Skater.new()
		var l: Dictionary = (looks[i % looks.size()] as Dictionary).duplicate()
		l["kind"] = Skater.KINDS[i]
		s.look = l
		world.add_child(s)
		s.global_transform = Transform3D(Basis(), Vector3((i - 4) * 1.25, 0, 0))
		s.visual.transform = Transform3D()
		if clip != "fwd":
			s.tree.set("parameters/state/transition_request", clip)
			if clip == "back":
				s.tree.set("parameters/b_push/blend_amount", 1.0)    # pushing: the C-cuts
				s.tree.set("parameters/b_rate/scale", 1.0)
		penguins.append(s)
	cam = Camera3D.new()
	world.add_child(cam)
	cam.fov = 40
	cam.look_at_from_position(Vector3(0, 1.2, -11.0), Vector3(0, 0.6, 0))


func _process(delta: float) -> bool:
	f += 1
	if f == 1:
		_setup()
		return false
	for s in penguins:
		s.tree.advance(delta)
	if f == 30:
		_shot(out + "_front.png")
	elif f == 33:
		cam.look_at_from_position(Vector3(-6.0, 1.6, -7.0), Vector3(-1.5, 0.6, 0))
	elif f == 36:
		_shot(out + "_side.png")
	elif f == 39:
		cam.look_at_from_position(Vector3(0, 1.2, 11.0), Vector3(0, 0.6, 0))
	elif f == 42:
		_shot(out + "_back.png")
	elif f == 45:
		cam.look_at_from_position(Vector3(0, 12.0, 0.5), Vector3(0, 0.3, 0))
	elif f == 48:
		_shot(out + "_above.png")
	elif f == 52:
		quit()
	return false


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("SHOT ", path)
