extends SceneTree
## Pictures of the sky from the planet: the aurora and a constellation over the horizon, the
## moons, the two great comets, the constellations over the poles.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 800x800 -s res://tests/sky_look.gd -- --out=<dir>

var out := "user://sky_look"
var main: Node
var cam: Camera3D
var frame := 0
var shots := []


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.far = 500.0
	root.add_child(cam)


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 5:
		var space: SpaceSky = _find_sky(main)
		var top := Vector3.UP * 24.0
		var horizon := Vector3(cos(deg_to_rad(75.0)), 0.12, sin(deg_to_rad(75.0))).normalized()
		shots = [
			["horizon", top, top + horizon * 10.0 + Vector3.UP * 3.0, Vector3.UP],
			["tree_side", top, top + Vector3(cos(deg_to_rad(165.0)), 0.15, sin(deg_to_rad(165.0))) * 10.0 + Vector3.UP * 2.0, Vector3.UP],
			["north", Vector3(0.3, 1, 0).normalized() * 24.0, Vector3(0.3, 1, 0).normalized() * 24.0 + Vector3(0.15, 1, 0.1) * 10.0, Vector3.RIGHT],
		]
		var m: Array = space.material.get_shader_parameter(&"moon")
		for i in 3:
			var md := Vector3(m[i].x, m[i].y, m[i].z)
			var pos := md * 24.0
			shots.append(["moon_%d" % i, pos, pos + md * 10.0, Vector3.UP if absf(md.y) < 0.9 else Vector3.RIGHT])
		cam.global_position = top
		cam.look_at(top + horizon * 10.0 + Vector3.UP * 3.0, Vector3.UP)
		cam.make_current()
		var sun := Vector3(30, 22, 18).normalized()
		var cs: Array = space.material.get_shader_parameter(&"comet")
		for i in cs.size():
			var h := Vector3(cs[i].x, cs[i].y, cs[i].z)
			var tail := -(sun - h * h.dot(sun)).normalized()
			var aim := (h + tail * 0.35).normalized()
			shots.append(["comet_%d" % i, aim * 24.0, aim * 34.0, Vector3.UP])
	if frame > 10 and (frame - 10) % 6 == 0:
		var k := (frame - 10) / 6 - 1
		if k >= 0 and k < shots.size():
			var img := root.get_texture().get_image()
			if k > 0:
				img.save_png(out.path_join(shots[k - 1][0] + ".png"))
			var s: Array = shots[k]
			cam.global_position = s[1]
			cam.look_at(s[2], s[3])
			cam.make_current()
		elif k == shots.size():
			root.get_texture().get_image().save_png(out.path_join(shots[k - 1][0] + ".png"))
			print("SKY_LOOK done ", out)
			quit()
	return false


func _find_sky(n: Node) -> Node:
	if n is SpaceSky:
		return n
	for c in n.get_children():
		var f := _find_sky(c)
		if f:
			return f
	return null
