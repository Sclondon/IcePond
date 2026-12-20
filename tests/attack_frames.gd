extends SceneTree
## Frame times round the spin attack (windowed: effects compile and draw only with a renderer).
## The player skates and taps spin three times; prints the longest frame in the half second after
## each tap against the longest in the half second before it.
##   godot --path . --audio-driver Dummy --position 400,1500 --resolution 900x700 \
##     -s res://tests/attack_frames.gd -- --offline --bots=0 [--pics=<prefix>]

var main: Node
var f := 0
var _last := 0
var _times := {}                   # frame -> ms
var pics := ""
const TAPS := [90, 200, 310]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pics="):
			pics = a.trim_prefix("--pics=")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	var now := Time.get_ticks_usec()
	if _last > 0:
		_times[f] = (now - _last) / 1000.0
	_last = now
	return false


func _physics_process(_d: float) -> bool:
	f += 1
	TouchControls.stick = Vector2(0, -1) if f > 10 else Vector2.ZERO
	for t in TAPS:
		if f == t or f == t + 3:
			var e := InputEventAction.new()
			e.action = "spin"
			e.pressed = f == t
			Input.parse_input_event(e)
	if pics != "" and f in [TAPS[1] + 8, TAPS[1] + 12, TAPS[1] + 16, TAPS[1] + 22]:
		_shot("%s_%d.png" % [pics, f - TAPS[1]])
	if f > TAPS[-1] + 40:
		for t in TAPS:
			var before := 0.0
			var after := 0.0
			for k in range(t - 30, t):
				before = maxf(before, _times.get(k, 0.0))
			for k in range(t, t + 30):
				after = maxf(after, _times.get(k, 0.0))
			print("tap at frame %d: longest frame before %.1f ms, after %.1f ms" % [t, before, after])
		print("ATTACK FRAMES DONE")
		quit()
	return false


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
