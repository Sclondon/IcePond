extends SceneTree
## A picture of the pond from above after the CPU penguins have skated a while: the ice's colour
## and cloudy patches, and the trails their feet leave.
##   godot --path . --audio-driver Dummy --position 400,1500 --resolution 800x800 -s res://tests/ice_look.gd -- --out=<png> [--frames=900] [--high=16]

var main: Node
var frame := 0
var frames := 900
var high := 16.0
var out := "user://ice_look.png"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--frames="):
			frames = int(a.trim_prefix("--frames="))
		elif a.begins_with("--high="):
			high = float(a.trim_prefix("--high="))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	frame += 1
	if frame == frames:
		var cam: Camera3D = main.cam
		cam.set_physics_process(false)
		cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var p := Vector3(0.0, Planet.R_ICE + high, 0.0)
		cam.global_transform = Transform3D(Basis.IDENTITY, p).looking_at(Vector3(0, Planet.R_ICE, -1.5), Vector3.FORWARD)
	if frame == frames + 3:
		_save()
	return false


func _save() -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out)
	var t := (main.trails as SubViewport).get_texture().get_image()
	t.convert(Image.FORMAT_RGB8)
	t.save_png(out.get_basename() + "_trails.png")
	print("SHOT ", out)
	quit()
