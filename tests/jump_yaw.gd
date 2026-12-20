extends SceneTree
## Does a jump start from where the penguin faces? Sets the player going at several headings (forward
## and backward), presses jump, and prints the body's world heading (the skeleton's body bone, what
## you see) every frame from 3 before the press to 10 after, measured in the ground's own frame:
## the numbers before and after the press must match (no snap), then turn smoothly.
##   godot --headless --path . --audio-driver Dummy -s res://tests/jump_yaw.gd -- --offline --bots=0

var main: Node
var f := 0
var trial := 0
const HEADINGS := [0.0, 1.3, 2.6, -2.0]
var _press := 0
var _back := false


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _heading(s: Skater) -> float:
	var sk: Skeleton3D = s._skeleton
	var i := sk.find_bone("body")
	var b := (sk.global_transform * sk.get_bone_global_pose(i)).basis
	# the model faces -Z; the body bone's own axes: measure its forward against the start frame
	var face := -(s.visual.global_basis * Vector3.FORWARD) if false else b * Vector3(0, 1, 0)
	var up := s.up
	var east := Vector3.UP.cross(up).normalized()
	var north := up.cross(east)
	face -= up * face.dot(up)
	return rad_to_deg(atan2(face.dot(north), face.dot(east)))


func _physics_process(_d: float) -> bool:
	f += 1
	var s: Skater = main.skater
	var local := f - trial * 120
	if local == 2:
		var up := Vector3(0.1, 1.0, 0.25).normalized()
		var east := Vector3.UP.cross(up).normalized()
		var north := up.cross(east)
		var h: float = HEADINGS[trial % HEADINGS.size()]
		var dir := east * cos(h) + north * sin(h)
		_back = trial >= HEADINGS.size()
		s.place(up * Planet.R_ICE, -dir if _back else dir)
		s.backward = _back
		s.vel = dir * 4.0
		_press = trial * 120 + 40
	if f == _press:
		var e := InputEventAction.new()
		e.action = "jump"
		e.pressed = true
		Input.parse_input_event(e)
	if f == _press + 2:
		var e := InputEventAction.new()
		e.action = "jump"
		e.pressed = false
		Input.parse_input_event(e)
	if f >= _press - 3 and f <= _press + 10:
		var fw := s.fwd
		var up := s.up
		var east := Vector3.UP.cross(up).normalized()
		var north := up.cross(east)
		var q: Quaternion = s.tree.get_root_motion_rotation()
		var rm := rad_to_deg(2.0 * atan2(q.y, q.w))
		print("   rm %.2f vel %.1f pivot %.2f back %s chain %d" % [rm, s.vel.length(), s._pivot, s.backward, s.chain])
		print("trial %d %s f%+d mode %d facing %7.1f body %7.1f" % [trial, "back" if _back else "fwd ", f - _press,
			s.mode, rad_to_deg(atan2(fw.dot(north), fw.dot(east))), _heading(s)])
	if local >= 119:
		trial += 1
		if trial >= HEADINGS.size() * 2:
			print("JUMP YAW DONE")
			quit()
	return false
