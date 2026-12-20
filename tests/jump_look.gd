extends SceneTree
## Pictures of a triple axel chain (windowed: the effects need a renderer). The player skates, jumps,
## and presses jump again as it touches down each time; prints height, rise, mode and the air clip's
## speed every few frames, and saves every other frame for 3 s from the first takeoff.
##   godot --path . --audio-driver Dummy --position 400,1500 --resolution 900x700 \
##     -s res://tests/jump_look.gd -- --offline --bots=0 --out=<dir>

var main: Node
var f := 0
var out := ""
var _n := 0
var _was := -1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _physics_process(_d: float) -> bool:
	f += 1
	var s: Skater = main.skater
	TouchControls.stick = Vector2(0, -1) if f > 10 and f < 70 else Vector2.ZERO
	var press := f == 80
	if s.mode == Skater.Mode.LAND and _was == Skater.Mode.AIR and s.chain < 2:
		press = true
	_was = s.mode
	_press("jump", press)
	if f >= 78 and f % 3 == 0:
		print("f%d mode %d chain %d height %.2f rise %.2f air_rate %.2f facing %s" % [f, s.mode, s.chain, s.height, s.rise, s._air_rate, s.fwd])
	if out != "" and f >= 78 and f < 78 + 180 and f % 2 == 0:
		_shot("%s/j%03d.png" % [out, _n])
		_n += 1
	if f > 78 + 190:
		print("JUMP LOOK DONE")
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
