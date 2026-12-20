extends SceneTree
## Batch 3 checks, windowed (pictures need a renderer). Prints what happens and saves a few stills.
##   --case=launch  the player skates into the nearest launch star on the home planet: pull, wind-up,
##                  flight, landing on the next planetoid (prints mode, body, height, distance to go)
##   --case=gates   the player skates down the first slalom line (prints each gate lit / scored)
##   --case=rings   the player jumps (a chain) under the first ring line (prints pops)
##   --case=sky     looks up from the home planet at the other planetoids (far, low detail)
##   godot --path . --audio-driver Dummy --position 400,1500 --resolution 900x700 \
##     -s res://tests/galaxy_look.gd -- --offline --bots=0 --case=launch --out=<prefix>

var main: Node
var f := 0
var case := "launch"
var out := ""
var _pad := {}
var _shots := []
var _was := -1
var _end := 400
var _go := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--case="):
			case = a.trim_prefix("--case=")
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _physics_process(_d: float) -> bool:
	f += 1
	var s: Skater = main.skater
	if f == 5:
		main.course.scored.connect(func(k: String) -> void: print("f%d scored %s" % [f, k]))
		s.trick.connect(func(n: String, clean: bool) -> void: print("f%d trick %s clean %s" % [f, n, clean]))
	if f == 10:
		match case:
			"launch":
				_pad = main.galaxy.pad_near(s, 999.0)
				var at: Vector3 = _pad["at"]
				var up: Vector3 = _pad["up"]
				var to := ((_pad["to"] as Vector3) - at)
				to = (to - up * to.dot(up)).normalized()
				s.place(at - to * 5.0, to)
				s.vel = to * 4.0
				_shots = [60, 75, 95, 120, 160]
				_end = 420
			"gates":
				var g: Dictionary = main.course._lines[0]["gates"][0]
				var along: Vector3 = g["along"]
				s.place((g["at"] as Vector3) - along * 4.0, along)
				s.vel = along * 5.5
				_shots = [40, 100]
				_end = 300
			"rings":
				var r: Dictionary = main.course._rings[0]
				var along: Vector3 = r["along"]
				var foot: Vector3 = (r["at"] as Vector3) - (r["up"] as Vector3) * 1.0
				s.place(foot - along * 7.0, along)
				s.vel = along * 5.5
				_shots = [50, 70]
				_end = 260
			"sky":
				_shots = [30]
				_end = 40
	match case:
		"launch":
			TouchControls.stick = Vector2(0, -0.5) if f < 40 else Vector2.ZERO
			if f % 10 == 0 or s.mode != _was:
				var c: Vector3 = Worlds.centre(s.body)
				print("f%d mode %d body %d height %.2f from centre %.2f speed %.1f" % [f, s.mode, s.body, s.height, (s.global_position - c).length(), s.vel.length()])
		"gates":
			TouchControls.stick = Vector2(0, -0.6)
			var line: Dictionary = main.course._lines[0]
			if f % 20 == 0:
				print("f%d next gate %d clean %s speed %.1f" % [f, line["next"], line["clean"], s.vel.length()])
		"rings":
			TouchControls.stick = Vector2.ZERO     # coasting straight down the line
			var rr: Dictionary = main.course._rings[0]
			var to_ring := ((rr["at"] as Vector3) - s.global_position).dot(rr["along"])
			if f > 12 and _go == 0 and to_ring < 3.5:
				_go = f
			var press := f == _go or (s.mode == Skater.Mode.LAND and _was == Skater.Mode.AIR and s.chain < 2)
			_press("jump", press)
			if f % 6 == 0:
				var r: Dictionary = main.course._rings[0]
				print("f%d mode %d height %.2f ring 0 at %.2f m ahead, %.2f m from the body's middle, waiting %.1f" % [f, s.mode, s.height,
					((r["at"] as Vector3) - s.global_position).dot(r["along"]), (r["at"] as Vector3).distance_to(s.global_position + s.up * (0.5 + s.height)), r["wait"]])
		"sky":
			if f == 20:
				var cam: Camera3D = main.cam
				cam.set_physics_process(false)
				var up := s.up
				var b := Worlds.centre(1)
				cam.global_transform = Transform3D(Basis.looking_at(b - (s.global_position + up * 2.0), up), s.global_position + up * 2.0)
	_was = s.mode
	if out != "" and f in _shots:
		_shot("%s_%s_%d.png" % [out, case, f])
	if f > _end:
		print("GALAXY LOOK DONE")
		quit()
	return false


func _press(action: String, on: bool) -> void:
	if Input.is_action_pressed(action) == on:
		return
	var e := InputEventAction.new()
	e.action = action
	e.pressed = on
	Input.parse_input_event(e)


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("SHOT ", path)
