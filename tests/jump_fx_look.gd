extends SceneTree
## Stills of a chained triple jump's sparkles (glint at the top, spiral through the air, bursts on
## landing): a picture every 6 frames from the takeoff to after the last landing, into --out.
## For checking that every sparkle stays where it was made and fades out, none cut off or jumping.
##   godot --path . --audio-driver Dummy --position 400,1500 --resolution 450x800 -s res://tests/jump_fx_look.gd -- --offline --bots=0 --out=<dir>

var main: Node
var f := 0
var out := "user://jump_fx"
var release_at := -1
var lands := 0
var was_land := false
var n := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _press(on: bool) -> void:
	var e := InputEventAction.new()
	e.action = "jump"
	e.pressed = on
	Input.parse_input_event(e)


func _physics_process(_d: float) -> bool:
	f += 1
	var s: Skater = main.skater
	if f == release_at:
		_press(false)
	if f == 2:
		var up := Vector3(0.1, 1.0, 0.25).normalized()
		var east := Vector3.UP.cross(up).normalized()
		var dir := up.cross(east).normalized()
		s.place(up * Planet.R_ICE, dir)
		s.vel = dir * 4.0
	if f == 40:
		_press(true)
		release_at = f + 2
	var is_land := s.mode == Skater.Mode.LAND
	if f > 40 and is_land and not was_land:
		lands += 1
		if lands < 3:
			_press(true)
			release_at = f + 2
	was_land = is_land
	return false


func _process(_d: float) -> bool:
	if f >= 40 and f % 6 == 0 and n < 40:
		root.get_texture().get_image().save_png(out.path_join("f%03d.png" % n))
		n += 1
	if n >= 40:
		print("JUMP FX done ", out)
		quit()
	return false
