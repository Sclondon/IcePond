extends SceneTree
## Quick look at the moves headless: does each one end facing the way it should?
##   godot --headless --path . --audio-driver Dummy --fixed-fps 60 -s res://tests/moves_probe.gd

var main: Node
var frame := 0
var log_lines := []


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _tap(action: String) -> void:
	Input.action_press(action)
	await process_frame
	await physics_frame
	await physics_frame
	Input.action_release(action)


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 5:
		_run()
	return false


func _angle(a: Vector3, b: Vector3, up: Vector3) -> float:
	return rad_to_deg(atan2(a.cross(b).dot(up), a.dot(b)))


func _wait(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	var s: Skater = main.skater
	Input.action_press("move_up")
	await _wait(150)
	print("PUSHED speed %.2f on_ice %s mode %d" % [s.speed(), s.on_ice, s.mode])
	Input.action_release("move_up")
	var f0: Vector3 = s.fwd
	_tap("spin")
	await _wait(60)
	print("TURN backward=%s turned %.1f deg (want 180) speed %.2f" % [s.backward, _angle(f0, s.fwd, s.up), s.speed()])
	f0 = s.fwd
	_tap("jump")
	await _wait(100)
	print("TOE LOOP backward=%s turned %.1f deg (want 0) mode %d" % [s.backward, _angle(f0, s.fwd, s.up), s.mode])
	_tap("spin")
	await _wait(60)
	f0 = s.fwd
	_tap("jump")
	await _wait(110)
	print("AXEL backward=%s turned %.1f deg (want 180) mode %d speed %.2f" % [s.backward, _angle(f0, s.fwd, s.up), s.mode, s.speed()])
	Input.action_press("move_up")
	await _wait(120)
	Input.action_release("move_up")
	f0 = s.fwd
	_tap("stop")
	await _wait(60)
	print("STOP turned %.1f deg (want 90) speed %.2f" % [_angle(f0, s.fwd, s.up), s.speed()])
	Input.action_press("spin")
	await _wait(150)
	Input.action_release("spin")
	await _wait(60)
	print("SPIN mode %d" % s.mode)
	print("PROBE DONE")
	quit()
