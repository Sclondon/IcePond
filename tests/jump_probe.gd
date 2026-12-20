extends SceneTree
## Does any move take the stick away? For each move (axel, double, turn-around, spin, hockey stop)
## skates straight, presses its button (as a real input event), and holds the stick to one side
## through the move, then the same with the stick let go; prints how far the path turned and how
## long the move took. "Mario-like": the stick should bend every move, less than on the ground.
##   godot --headless --path . --audio-driver Dummy -s res://tests/jump_probe.gd -- --offline

var main: Node
var f := 0
var trials := [
	["jump", Vector2(1, 0)], ["jump", Vector2.ZERO], ["jump2", Vector2(-1, 0)],
	["turn", Vector2(1, 0)], ["turn", Vector2.ZERO],
	["spin", Vector2(1, 0)], ["spin", Vector2.ZERO],
	["stop", Vector2(-1, 0)], ["stop", Vector2.ZERO],
]
var i := 0
var phase := 0
var t0 := 0
var v0 := Vector3.ZERO
var chained := false


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _act(a: String, down: bool) -> void:
	var e := InputEventAction.new()
	e.action = a
	e.pressed = down
	Input.parse_input_event(e)


func _physics_process(_d: float) -> bool:
	f += 1
	var s: Skater = main.skater
	var since := f - t0
	if i >= trials.size():
		print("MOVES PROBE DONE")
		quit()
		return false
	var tr: Array = trials[i]
	var act: String = tr[0]
	var button := "jump" if act == "jump2" else ("spin" if act == "turn" else act)
	match phase:
		0:  # skate straight a while (back to forward first)
			if since == 1:
				s.place(Vector3(0, 22.0 * cos(0.35), 22.0 * sin(0.35)), Vector3(0, 0, -1))
				s.backward = false
			TouchControls.stick = Vector2(0, -1)
			if since > 130 and s.mode == Skater.Mode.SKATE and not s.backward and s.vel.length() > 2.0:
				v0 = s.vel
				_act(button, true)
				chained = false
				phase = 1
				t0 = f
		1:
			TouchControls.stick = tr[1]
			if since == 3 and act != "spin":
				_act(button, false)
			if act == "spin" and since == 40:
				_act(button, false)
			if act == "jump2" and not chained and s.mode == Skater.Mode.LAND:
				_act("jump", true)
				chained = true
			if act == "jump2" and chained and s.mode == Skater.Mode.TAKEOFF:
				_act("jump", false)
			if since > 3 and s.mode == Skater.Mode.SKATE:
				var deg := rad_to_deg(atan2(v0.cross(s.vel).dot(s.up), v0.dot(s.vel)))
				print("%-6s stick %-8s path turned %4.0f deg, speed %.1f -> %.1f m/s, move took %.2f s%s" % [act,
					"side" if tr[1] != Vector2.ZERO else "let go", deg, v0.length(), s.vel.length(),
					since / 60.0, (" chain reached %d" % s.chain) if act == "jump2" else ""])
				i += 1
				phase = 0
				t0 = f
			elif since > 600:
				print("%s stuck in mode %d" % [act, s.mode])
				i += 1
				phase = 0
				t0 = f
	if f > 6000:
		print("MOVES PROBE TIMED OUT")
		quit()
	return false
