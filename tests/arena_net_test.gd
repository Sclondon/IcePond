extends SceneTree
## Two copies of the game on one shared pond (run by tools/arena_net_test.sh). Copy A joins first
## (so it runs the room's CPU penguins) and skates forward; copy B joins second and watches.
##   godot --headless --path . --audio-driver Dummy --max-fps 60 -s res://tests/arena_net_test.gd -- --server=<url> --role=a|b

var main: Node
var role := "a"
var t := 0.0
var b_first := Vector3.ZERO
var b_seen := false
var done := false
var b_took := false
var last_p := Vector3.ZERO
var worst_step := 0.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="):
			role = a.trim_prefix("--role=")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _process(delta: float) -> bool:
	t += delta
	var arena: Arena = main.arena
	if role == "a":
		TouchControls.stick = Vector2(0, -1) if t > 4.0 else Vector2.ZERO
		if t > 13.0 and not done:
			done = true
			_check("A is in the room", arena.me > 0)
			_check("A runs the room's CPU penguins (5 with two players in)", arena.bots.size() == 5)
			_check("A sees B", _visible(arena) == 1)
			quit()
	else:
		var q1: Skater = arena.puppets.get(1)
		if q1 and q1.visible and t > 5.0 and not done:
			if last_p != Vector3.ZERO:
				worst_step = maxf(worst_step, q1.position.distance_to(last_p))
			last_p = q1.position
		if t > 6.0 and not b_seen:
			var p: Skater = arena.puppets.get(1)
			if p and p.visible:
				b_seen = true
				b_first = p.position
		if t > 16.0 and done and not b_took:
			b_took = true
			_check("B runs the CPU penguins once A has gone (%d)" % arena.bots.size(), arena.bots.size() == 6 and arena.puppets.is_empty())
			quit()
		if t > 9.0 and not done:
			done = true
			_check("B is in the room", arena.me > 0)
			_check("B runs no CPU penguins", arena.bots.is_empty())
			_check("B sees A and A's 5 CPU penguins", _visible(arena) == 6)
			var p: Skater = arena.puppets.get(1)
			_check("A's penguin moves on B's screen (%.1f m)" % (p.position.distance_to(b_first) if p else 0.0), p != null and b_seen and p.position.distance_to(b_first) > 2.0)
			var moving := 0
			for q in arena.puppets.values():
				if (q as Skater).vel.length() > 0.5:
					moving += 1
			_check("CPU penguins skate on B's screen (%d moving)" % moving, moving >= 3)
			_check("A's penguin glides, no jumps (worst step a frame %.3f m)" % worst_step, worst_step < 0.25)
	return false


func _visible(arena: Arena) -> int:
	var n := 0
	for p in arena.puppets.values():
		if (p as Skater).visible:
			n += 1
	return n


func _check(what: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + role.to_upper() + ": " + what)
