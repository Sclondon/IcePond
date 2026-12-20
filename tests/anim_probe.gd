extends SceneTree
## Does the pose follow speed and turning? Waddles on snow at walk and run and measures how fast
## the standing (lowest) foot slides over the ground (should be near 0); then skates up to speed
## and carves, printing the tuck, stride length, cadence and lean the AnimationTree is given.
##   godot --headless --path . --audio-driver Dummy -s res://tests/anim_probe.gd -- --offline

var main: Node
var f := 0
var last := [Vector3.ZERO, Vector3.ZERO]
var slide := []


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _physics_process(delta: float) -> bool:
	f += 1
	var s: Skater = main.skater
	if f == 2:
		# out on the snow, well off the ice
		var p := Vector3(0, 0, 1).rotated(Vector3(1, 0, 0), 0.0)
		for a in range(0, 180, 3):
			var q := Vector3(0, cos(deg_to_rad(a)), sin(deg_to_rad(a))) * 22.0
			if Planet.inside_pond(q) < -3.0:
				p = q
				break
		s.place(p, Vector3(1, 0, 0))
	if f < 300:
		TouchControls.stick = Vector2(0, -0.55) if f < 160 else Vector2(0, -1)
		if s.walking and (f == 150 or f == 290):
			print("WADDLE speed %.2f m/s rate %.2f  standing foot slides %.2f m/s (median)" % [s.vel.length(), s.waddle_rate(s.vel.length()), _median()])
			slide.clear()
		if s.walking and f > 40:
			var a: Array = s._foot(0)
			var b: Array = s._foot(1)
			var low: int = 0 if a[1] < b[1] else 1
			var pos: Vector3 = (a if low == 0 else b)[0]
			if last[low] != Vector3.ZERO and absf(a[1] - b[1]) > 0.005:
				slide.append(pos.distance_to(last[low]) / delta)
			last[0] = a[0]
			last[1] = b[0]
	elif f == 300:
		s.place(Vector3(0, 22, 0), Vector3(0, 0, -1))
	elif f < 900:
		TouchControls.stick = Vector2(0, -1) if f < 700 else Vector2(0.8, -0.6)
		if f % 100 == 0 or f == 850:
			print("SKATE speed %.1f tuck %.2f long %.2f cadence %.2f lean %.2f turn pull %.1f stride %.2f" % [
				s.vel.length(), s._tuck, s._long, s.cadence(), s._lean, s._turning, s.stride])
	else:
		print("ANIM PROBE DONE")
		quit()
	return false


func _median() -> float:
	if slide.is_empty():
		return -1.0
	var c := slide.duplicate()
	c.sort()
	return c[c.size() / 2]
