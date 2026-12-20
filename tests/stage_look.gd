extends SceneTree

const ClothPieces := preload("res://scripts/cloth_pieces.gd")
## Pictures of the spin attack, a crystal smashed, and the judges' cards (windowed: the effects need
## a renderer). --case=crystal: the player skates at the nearest crystal and holds spin.
## --case=judges: the player axels in front of a panel of judges; the camera looks at them.
##   godot --path . --audio-driver Dummy --position 400,1500 --resolution 900x700 \
##     -s res://tests/stage_look.gd -- --offline --bots=0 --case=crystal --out=<prefix>

var main: Node
var f := 0
var case := "crystal"
var out := "user://stage"
var _target := Vector3.ZERO
var _spot_cam := false
var angle := 0.0                  # --angle=<degrees>: the judges seen from round the side (0: from the front)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--angle="):
			angle = float(a.trim_prefix("--angle="))
		if a.begins_with("--case="):
			case = a.trim_prefix("--case=")
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _press(action: String, on: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = on
	Input.parse_input_event(e)


func _physics_process(_d: float) -> bool:
	f += 1
	var s: Skater = main.skater
	if f == 3:
		if case == "crystal":
			var c: Dictionary = main.crystals._crystals[0]
			var best := 1e9
			for cc in main.crystals._crystals:
				var u: Vector3 = cc["up"]
				if Planet.inside_pond(u * Planet.R_ICE) > 3.0 and u.dot(s.up) > 0.0:
					var d: float = (cc["at"] as Vector3).distance_to(s.global_position)
					if d < best:
						best = d
						c = cc
			_target = c["at"]
			var up: Vector3 = c["up"]
			var side := up.cross(Vector3(0.2, 0.3, 1.0)).normalized()
			s.place((up * Planet.R_ICE - side * 4.5).normalized() * Planet.R_ICE, side)
			s.vel = side * 3.0
		else:
			var j: Skater = main.judges._judges[0]["skater"]
			var to := j.fwd
			var p := (j.global_position + to * 6.0).normalized() * Planet.R_ICE
			var along := to.cross(j.up).normalized()
			s.place(p, along)
			s.vel = along * 4.5
			_target = j.global_position
	if case == "crystal":
		TouchControls.stick = Vector2(0, -0.4) if f < 40 else Vector2.ZERO
		if f == 28:
			_press("spin", true)
		if f == 75:
			_press("spin", false)
		if f in [44, 50, 58, 80]:
			_shot("%s_%d.png" % [out, f])
	else:
		TouchControls.stick = Vector2.ZERO
		if f == 20:
			_press("jump", true)
		if f == 22:
			_press("jump", false)
		if f > 60:
			_spot_cam = true
		if f in [100, 130, 160]:
			_shot("%s_%d.png" % [out, f])
			if case == "judges":
				for j in main.judges._judges:
					print("judge ", (j["skater"] as Skater).mode, " score ", j["score"], " wait ", j["wait"])
					var js: Skater = j["skater"]
					var tips: Array = js.flipper_tips()
					var sh: Dictionary = ClothPieces.KINDS[js.kind()]["shapes"]["nape"]
					var nb := js._skeleton.find_bone(sh["bone"])
					var top: Vector3 = js._skeleton.global_transform * js._skeleton.get_bone_global_pose(nb) * (js._skeleton.get_bone_global_rest(nb).affine_inverse() * (sh["b"] as Vector3)) + js.up * float(sh["rb"])
					var base := js.global_position
					print("   %s mode %d tips at %.2f / %.2f m, head top %.2f m, tips apart %.2f m" % [js.kind(), js.mode, ((tips[0] as Vector3) - base).dot(js.up), ((tips[1] as Vector3) - base).dot(js.up), (top - base).dot(js.up), (tips[0] as Vector3).distance_to(tips[1])])
	if _spot_cam:
		var cam: Camera3D = main.cam
		cam.set_physics_process(false)
		var up := _target.normalized()
		var j: Skater = main.judges._judges[0]["skater"]
		var from := _target + j.fwd.rotated(up, deg_to_rad(angle)) * 3.2 + up * 1.3
		cam.global_transform = Transform3D(Basis.looking_at(_target + up * 0.9 - from, up), from)
	if f > 170:
		print("STAGE LOOK DONE")
		quit()
	return false


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("SHOT ", path)
