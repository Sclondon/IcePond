extends SceneTree
## Batch 4 checks, windowed (pictures need a renderer). Prints what happens and saves a few stills.
##   --case=belly  skate, dive onto the belly, slide and steer, pop up; then a jump with a dive in
##                 the air landing into a slide (prints mode, speed; the combo's points and banks)
##   --case=sled   by the first sled: jump in (drives), push along and steer, hop, spin, bail
##   --case=combo  a run of tricks (axels, a spin attack, a belly slide) and the combo banking
##   --case=back   skate, a tap of spin (out backward), C-cuts: stills from behind and the side
##   --case=hud    a still of the combo readout mid-combo
##   godot --path . --audio-driver Dummy --position 400,1500 --resolution 900x700 \
##     -s res://tests/batch4_look.gd -- --offline --bots=0 --case=belly --out=<prefix>

var main: Node
var f := 0
var case := "belly"
var out := ""
var _shots := []
var _was := -1
var _end := 400
var _plan := {}                       # frame -> [action, on]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--case="):
			case = a.trim_prefix("--case=")
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _tap(at: int, action: String) -> void:
	_plan[at] = [action, true]
	_plan[at + 2] = [action, false]


func _physics_process(_d: float) -> bool:
	f += 1
	var s: Skater = main.skater
	var combo: Combo = main.combo
	if f == 5:
		s.trick.connect(func(n: String, clean: bool) -> void: print("f%d trick %s clean %s combo %d x%d" % [f, n, clean, combo.points, combo.multiplier()]))
		combo.banked.connect(func(t: int) -> void: print("f%d BANKED %d best %d" % [f, t, combo.best]))
	if f == 10:
		match case:
			"belly":
				_tap(70, "belly")
				_tap(200, "belly")
				_tap(260, "jump")
				_tap(290, "belly")
				_shots = [90, 140, 300]
				_end = 420
			"sled":
				var sl: Dictionary = main.sleds._sleds[0]
				var f0: Vector3 = sl["fwd"]
				s.place((sl["at"] as Vector3) + f0 * 0.55 + (sl["fwd"] as Vector3).cross(sl["up"]) * 0.8, f0)
				_tap(20, "jump")
				_tap(140, "jump")
				_tap(200, "spin")
				_tap(300, "belly")
				_shots = [30, 120, 150, 215, 320]
				_end = 380
			"back":
				_tap(80, "spin")
				_shots = [170, 200]
				_end = 260
			"combo", "hud":
				_tap(60, "jump")
				_tap(130, "spin")
				_tap(170, "belly")
				_tap(230, "belly")
				_shots = [175] if case == "hud" else []
				_end = 200 if case == "hud" else 420
	if _plan.has(f):
		_press(_plan[f][0], _plan[f][1])
	match case:
		"belly":
			TouchControls.stick = Vector2(0, -1) if f < 70 else (Vector2(0.8, -0.2) if f > 100 and f < 160 else Vector2.ZERO)
		"sled":
			TouchControls.stick = Vector2(0, -1) if f > 30 and f < 130 else (Vector2(-0.8, -0.5) if f > 220 and f < 290 else Vector2.ZERO)
		"back":
			TouchControls.stick = Vector2(0, -1) if f < 230 else Vector2.ZERO
			if f == 185:
				var cam: Camera3D = main.cam
				cam.set_physics_process(false)
				var side := s.fwd.cross(s.up)
				cam.global_transform = Transform3D(Basis.looking_at(-side * 3.0 - s.up * 0.6, s.up), s.global_position + side * 3.0 + s.up * 1.0)
			if f > 185:
				var cam2: Camera3D = main.cam
				var side2 := s.fwd.cross(s.up)
				cam2.global_transform = Transform3D(Basis.looking_at(-side2 * 3.0 - s.up * 0.6, s.up), s.global_position + side2 * 3.0 + s.up * 1.0)
		"combo", "hud":
			TouchControls.stick = Vector2(0, -1) if f < 60 or (f > 100 and f < 160) else Vector2.ZERO
	if f % 10 == 0 or s.mode != _was:
		var sl: Dictionary = main.sleds._sleds[0]
		print("f%d mode %d speed %.2f height %.2f walking %s sled %d seat %d | sled0 at %s | combo %d x%d t %.2f" % [f, s.mode, s.vel.length(), s.height,
			s.walking, s.sled, s.seat, str((sl["at"] as Vector3).distance_to(s.global_position)).pad_decimals(2), combo.points, combo.multiplier(), combo.timer])
	_was = s.mode
	if out != "" and f in _shots:
		_shot("%s_%s_%d.png" % [out, case, f])
	if f > _end:
		print("BATCH4 LOOK DONE best %d" % combo.best)
		quit()
	return false


func _press(action: String, on: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = on
	Input.parse_input_event(e)


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("SHOT ", path)
