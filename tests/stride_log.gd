extends SceneTree
## Does the skating follow speed and the stick? Drives the player: push from a standstill (3 s),
## cruise (stick held, 3 s), let go (2 s), a hard turn (2 s), a tap of spin (the attack, coming out backward) and push backward (3 s).
## Prints every 0.25 s: speed, stride (0 gliding .. 1 pushing), the stride clip's playback rate,
## the lean blend and tuck; and the same for one CPU penguin. --pics=<dir>: a picture every other
## frame through the first 3 s (for a short GIF of getting up to speed).
##   godot --path . --audio-driver Dummy --position 400,1500 --resolution 600x600 \
##     -s res://tests/stride_log.gd -- --offline --bots=1 [--pics=<dir>]

var main: Node
var f := 0
var pics := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pics="):
			pics = a.trim_prefix("--pics=")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _physics_process(_d: float) -> bool:
	f += 1
	var s: Skater = main.skater
	var t := f / 60.0
	var phase := ""
	if t < 3.0:
		phase = "push"
		TouchControls.stick = Vector2(0, -1)
	elif t < 6.0:
		phase = "cruise"
		TouchControls.stick = Vector2(0, -1)
	elif t < 8.0:
		phase = "let go"
		TouchControls.stick = Vector2.ZERO
	elif t < 10.0:
		phase = "turn"
		TouchControls.stick = Vector2(-1, -0.6)
	elif t < 13.0:
		phase = "backward"
		# a tap of spin (the attack, out backward), then hold the stick the way it is going
		TouchControls.stick = Vector2(0, -1)
		if f == 601 or f == 604:
			var e := InputEventAction.new()
			e.action = "spin"
			e.pressed = f == 601
			Input.parse_input_event(e)
	if f == 2:
		s.place(s.global_position, s.fwd)
	if f % 15 == 0:
		var lean: Vector2 = s.tree.get("parameters/f_lean/blend_position")
		print("%5.2fs %-8s speed %4.1f stride %.2f rate %.2f lean %+.2f tuck %.2f back %s mode %d" % [t, phase,
			s.vel.length(), s.stride, s.tree.get("parameters/f_rate/scale"), lean.x, lean.y, s.backward, s.mode])
		if main.arena.bots.size() > 0:
			var b: Skater = main.arena.bots[0].skater
			print("        cpu      speed %4.1f stride %.2f rate %.2f back %s" % [b.vel.length(), b.stride,
				b.tree.get("parameters/b_rate/scale" if b.backward else "parameters/f_rate/scale"), b.backward])
	if pics != "" and f >= 20 and f < 200 and f % 2 == 0:
		_shot("%s/f%04d.png" % [pics, f])
	if t > 13.0:
		print("STRIDE LOG DONE")
		quit()
	return false


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
