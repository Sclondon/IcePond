extends SceneTree
## Do the scarf tails and the bobble move? Dresses the player in a scarf and a bobble hat, stands,
## skates fast, jumps; prints how far each tail's tip is from where the clip alone puts it, and
## how far behind the body it trails (along the travel, metres), plus the cloth's cost.
##   godot --headless --path . --audio-driver Dummy -s res://tests/cloth_probe.gd -- --offline [--kind=emperor]

var main: Node
var f := 0
var kind := "gentoo"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kind="):
			kind = a.trim_prefix("--kind=")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _physics_process(_d: float) -> bool:
	f += 1
	var s: Skater = main.skater
	if f == 2:
		s.dress({"kind": kind, "scarf": [Skater.PALETTE[0], Skater.PALETTE[1]], "beanie_bobble": [Skater.PALETTE[2], Skater.PALETTE[6]]})
		s.place(Vector3(0, 22, 0), Vector3(0, 0, -1))
		if "--nocloth" in OS.get_cmdline_user_args():
			s.cloth.wear([])
	TouchControls.stick = Vector2.ZERO if f < 120 else Vector2(0, -1)
	if f == 330:
		var e := InputEventAction.new()
		e.action = "jump"
		e.pressed = true
		Input.parse_input_event(e)
	if f == 334:
		var e := InputEventAction.new()
		e.action = "jump"
		e.pressed = false
		Input.parse_input_event(e)
	if f in [110, 320, 350] and not _hooked:
		_hooked = true
		s._skeleton.skeleton_updated.connect(_measure.bind(s), CONNECT_ONE_SHOT)
	var shot := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pic="):
			shot = a.trim_prefix("--pic=")
	if shot != "" and f >= 300 and f <= 345:
		var cam: Camera3D = root.get_viewport().get_camera_3d()
		var side := s.travel().cross(s.up)
		cam.global_transform = Transform3D(Basis.looking_at(-side, s.up), s.global_position + side * 2.6 + s.up * 0.9 - s.travel() * 0.4)
		if f == 318 or f == 345:
			_snap(shot + "_%d.png" % f)
	if f > 360:
		print("CLOTH PROBE DONE")
		quit()
	return false


var _hooked := false


## Read just after the modifiers ran (outside that the skeleton gives the clip's own pose).
func _measure(s: Skater) -> void:
	_hooked = false
	if true:
		var sk := s._skeleton
		var line := "%s speed %.1f mode %d:" % [kind, s.vel.length(), s.mode]
		var back := -s.travel() if s.vel.length() > 0.5 else -s.fwd
		for b in ["scarf_a_3", "scarf_b_3", "bobble_1"]:
			var i := sk.find_bone(b)
			if i < 0:
				continue
			var tip := sk.global_transform * sk.get_bone_global_pose(i).origin
			var neck := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("neck")).origin
			line += "  %s behind %.2f m" % [b, (tip - neck).dot(back)]
		line += "  cost %d us" % s.cloth.cost_usec
		print(line)
		print(line)


func _snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
