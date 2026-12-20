extends SceneTree
## Does a jump land facing the way it took off? (the user: "The jump reverses your skate direction
## when you land"). Skating forward and backward at 5 m/s, it jumps a single, a double and a triple
## (chained by pressing again on each landing) and compares, before the takeoff and once skating
## again: backward or not, and the facing against the way it travels (+1 forward, -1 backward).
##   godot --headless --path . --audio-driver Dummy -s res://tests/jump_land.gd -- --offline --bots=0

var main: Node
var _not_skate := 0
var f := 0
var trial := 0
var start := 0
var phase := 0                     # 0 skating up, 1 jumping, 2 done
var before := ""
var release_at := -1
var lands := 0
var was_land := false
var fails := 0
var last_body := 0.0
var worst := 0.0                   # the biggest change of the body's heading in a frame, landing to skating
const TRIALS := [[false, 1], [false, 2], [false, 3], [true, 1], [true, 2], [true, 3]]


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _press(on: bool) -> void:
	var e := InputEventAction.new()
	e.action = "jump"
	e.pressed = on
	Input.parse_input_event(e)


## The heading of the body bone (what you see), in the ground's frame, degrees.
func _body(s: Skater) -> float:
	var sk: Skeleton3D = s._skeleton
	var b := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("body"))).basis
	var face := b * Vector3(0, 1, 0)
	var east := Vector3.UP.cross(s.up).normalized()
	var north := s.up.cross(east)
	return rad_to_deg(atan2(face.dot(north), face.dot(east)))


func _state(s: Skater) -> String:
	var along := s.fwd.dot(s.vel.normalized()) if s.vel.length() > 0.3 else 0.0
	return "back=%s facing.travel=%+.2f speed %.1f" % [s.backward, along, s.vel.length()]


func _physics_process(_d: float) -> bool:
	f += 1
	if main.skater.mode != Skater.Mode.SKATE:
		_not_skate = f
	var s: Skater = main.skater
	if f == release_at:
		_press(false)
	if trial >= TRIALS.size():
		if f > release_at + 2:
			print("JUMP LAND DONE, %d failed" % fails)
			quit()
		return false
	var back: bool = TRIALS[trial][0]
	var want: int = TRIALS[trial][1]
	if phase == 0 and f - start == 2:
		var up := Vector3(0.1, 1.0, 0.25).normalized()
		var east := Vector3.UP.cross(up).normalized()
		var dir := up.cross(east).normalized()
		s.place(up * Planet.R_ICE, -dir if back else dir)
		s.backward = back
		s.vel = dir * 5.0
		lands = 0
	if phase == 0 and f - start == 30:
		before = _state(s)
		_press(true)
		release_at = f + 2
		phase = 1
	elif phase == 1:
		var is_land := s.mode == Skater.Mode.LAND
		if is_land and not was_land:
			lands += 1
			if lands < want:
				_press(true)
				release_at = f + 2
		var bh := _body(s)
		if lands >= want:
			worst = maxf(worst, absf(wrapf(bh - last_body, -180.0, 180.0)))
		last_body = bh
		was_land = is_land
		if s.mode == Skater.Mode.SKATE and lands >= want and f - _skate_since(s) > 12:
			var after := _state(s)
			var ok := after.begins_with("back=%s" % back) and (s.fwd.dot(s.vel.normalized()) < 0.0) == back
			if not ok:
				fails += 1
			print("%s %s: before %s | after %s | %s" % ["back" if back else "fwd ", ["single", "double", "triple"][want - 1],
				before, after, "PASS" if ok else "FAIL"])
			print("   biggest body turn in one frame from the last landing on: %.1f degrees" % worst)
			worst = 0.0
			trial += 1
			phase = 0
			start = f
	return false


func _skate_since(_s: Skater) -> int:
	return _not_skate
