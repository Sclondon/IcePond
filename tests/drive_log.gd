extends SceneTree
## Drives the skater with a script of stick and button inputs and logs its state, looking for
## glitches: NaNs, flips of facing or up, jumps in position, state ping-pong.
##   godot --headless --path . --audio-driver Dummy --fixed-fps 60 -s res://tests/drive_log.gd [-- --every=1]

var main: Node
var frame := 0
var every := 10
var last_pos := Vector3.ZERO
var last_fwd := Vector3.ZERO
var last_mode := -1
var mode_changes := 0
var worst_jump := 0.0
var worst_turn := 0.0
var faults := 0

## [frames, stick x, stick y, button or ""]. "chain": jump, then jump again on each landing.
const SCRIPT := [
	[60, 0.0, 0.0, ""], [140, 0.0, -1.0, ""], [70, -1.0, -0.5, ""], [20, 0.0, -1.0, "turn"], [100, 0.0, -1.0, ""],
	[20, 0.0, -1.0, "turn"], [40, 0.0, -1.0, ""], [200, 0.0, -0.4, "chain"], [60, 0.0, -1.0, ""], [180, 0.0, -1.0, ""], [120, -1.0, -0.6, ""], [120, 1.0, -0.6, ""], [90, 0.0, 1.0, ""],
	[20, 0.0, -1.0, "turn"], [120, 0.0, -1.0, ""], [90, 0.6, -0.8, ""], [20, 0.0, 0.0, "jump"], [100, 0.0, 0.0, ""],
	[20, 0.0, -1.0, "turn"], [150, 0.0, -1.0, ""], [20, 0.0, -1.0, "jump"], [120, 0.0, -1.0, ""],
	[20, 0.0, 0.0, "stop"], [60, 0.0, 0.0, ""], [90, 0.0, 0.0, "spin"], [80, 0.0, 0.0, ""],
	[300, 0.0, -1.0, ""], [300, -0.3, -1.0, ""], [200, 0.0, 1.0, ""],
]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--every="):
			every = int(a.trim_prefix("--every="))
		elif a.begins_with("--shots="):
			shots_dir = a.trim_prefix("--shots=")
		elif a.begins_with("--until="):
			shots_until = int(a.trim_prefix("--until="))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


var step := 0
var step_left := 0
var held := ""
var _held_for := 0


func _physics_process(_d: float) -> bool:
	frame += 1
	if frame < 3:
		return false
	var s: Skater = main.skater
	if step_left <= 0:
		if held != "":
			Input.action_release(held)
			held = ""
		if step >= SCRIPT.size():
			print("DONE frames %d faults %d mode changes %d worst step %.3f m worst facing change %.1f deg" % [frame, faults, mode_changes, worst_jump, worst_turn])
			quit()
			return true
		var e: Array = SCRIPT[step]
		step += 1
		step_left = e[0]
		TouchControls.stick = Vector2(e[1], e[2])
		if e[3] != "":
			held = "jump" if e[3] == "chain" else ("spin" if e[3] == "turn" else e[3])   # "turn": a tap of spin
			_held_for = 0
			Input.action_press(held)
	step_left -= 1
	if SCRIPT[step - 1][3] == "chain" and s.mode == Skater.Mode.LAND and last_mode != Skater.Mode.LAND:
		held = "jump"
		_held_for = 0
		Input.action_press(held)
		step_left = maxi(step_left, 90)
	_held_for += 1
	if held != "" and _held_for > 4 and (held != "spin" or SCRIPT[step - 1][3] == "turn"):
		Input.action_release(held)
		held = ""
	var p := s.global_position
	var bad := not (p.is_finite() and s.fwd.is_finite() and s.vel.is_finite() and s.up.is_finite())
	var jump := p.distance_to(last_pos) if frame > 4 else 0.0
	var turn := rad_to_deg(last_fwd.angle_to(s.fwd)) if frame > 4 else 0.0
	worst_jump = maxf(worst_jump, jump)
	if s.mode == Skater.Mode.SKATE:
		worst_turn = maxf(worst_turn, turn)
	if s.mode != last_mode:
		mode_changes += 1
	var flag := bad or jump > 0.3 or (turn > 12.0 and s.mode == Skater.Mode.SKATE) or absf(s.fwd.dot(s.up)) > 0.01
	if flag:
		faults += 1
	if flag or frame % every == 0 or s.mode != last_mode:
		print("%4d %s r=%.2f spd=%.2f mode=%d back=%s steer=%+.2f ice=%s clip=%s step=%.3f dturn=%.1f fdotup=%.3f walk=%s chain=%d stride=%.2f valong=%.2f want=%s %s" % [
			frame, _v(p), p.length(), s.speed(), s.mode, s.backward, s.steer, s.on_ice,
			s.tree.get("parameters/state/current_state"), jump, turn, s.fwd.dot(s.up), s.walking, s.chain, s.stride,
			s.vel.dot(s.travel()) / maxf(s.speed(), 0.001), _cam_ang(s), "FAULT" if flag else ""])
	if frame % 10 == 0 and OS.get_cmdline_user_args().has("--feet"):
		print("FEET %d mode=%d walk=%s spd=%.1f lift=%.3f %.3f down=%s rest=%.3f clip=%s" % [frame, s.mode, s.walking, s.speed(), s._foot(0)[1], s._foot(1)[1], s._down, s._foot_rest, s._clip])
	if shots_dir != "" and frame % 30 == 0 and frame <= shots_until:
		_shot("%s/f%04d_m%d.png" % [shots_dir, frame, s.mode])
	if frame % 300 == 0:
		var line := "BOTS"
		for b in main.arena.bots:
			var k: Skater = b.skater
			line += " [in=%.1f m=%d w=%s spd=%.1f back=%s]" % [Planet.inside_pond(k.position), k.mode, k.walking, k.speed(), k.backward]
		print(line)
	last_pos = p
	last_fwd = s.fwd
	last_mode = s.mode
	return false


## Degrees from the way it travels to the camera's forward (+ left).
func _cam_ang(s: Skater) -> String:
	var cf: Vector3 = -(main.cam as Camera3D).global_basis.z
	cf = (cf - s.up * cf.dot(s.up)).normalized()
	var t := s.travel()
	return "%.0f" % rad_to_deg(atan2(t.cross(cf).dot(s.up), t.dot(cf)))


## In a window (--shots=<dir> [--until=<frame>]): a picture every 30 frames.
var shots_dir := ""
var shots_until := 900


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(path)


func _v(v: Vector3) -> String:
	return "(%.1f,%.1f,%.1f)" % [v.x, v.y, v.z]
