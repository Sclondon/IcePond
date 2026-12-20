extends SceneTree
## Looks pond.glb over: checks every mesh for inside-out faces (winding against its normals), that
## the open sheets face away from the planet.s centre, that the ice.s UVs are
## 0.5 + 0.5 * theta * (cos phi, sin phi), and that the painted
## parts carry vertex colours, the pond fish too; then renders four views into one picture (ice hidden):
##
##     godot --path . --audio-driver Dummy --position 400,1500 --resolution 1600x900 -s res://tools/pond_look.gd -- --out=<png>
##
## Add --headless (and leave out --out) for the checks only. Prints POND CHECK OK / BAD.

const VIEWS := [
	# camera position, look-at point
	[Vector3(0, 46, 9), Vector3(0, 22, 0)],                  # above the pond
	[Vector3(0, 12, 72), Vector3(0, 0, 0)],                  # the whole planet from the side
	[Vector3(22, -62, 18), Vector3(0, 0, 0)],                # the far side
	[Vector3(3.9, 23.2, 3.7), Vector3(2.75, 21.55, 2.65)],  # close over the perch, frozen in (PondFish)
]

var bad := 0


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.get_slice("=", 1)
	return fallback


func _initialize() -> void:
	_run()


func _run() -> void:
	var scene: Node3D = (load("res://models/pond/pond.glb") as PackedScene).instantiate()
	root.add_child(scene)
	PondFish.populate(scene)
	await process_frame
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		_check(mi)
	print("POND CHECK OK" if bad == 0 else "POND CHECK BAD (%d)" % bad)
	var out := _arg("out", "")
	if out == "" or DisplayServer.get_name() == "headless":
		quit(0 if bad == 0 else 1)
		return
	scene.get_node("ice_surface").visible = false
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.70, 0.86)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.6, 0.75)
	env.environment.ambient_light_energy = 0.7
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 40, 0)
	sun.light_color = Color(1.0, 0.86, 0.68)
	sun.shadow_enabled = true
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 60
	cam.far = 400
	root.add_child(cam)
	var size := root.get_visible_rect().size
	var sheet := Image.create(int(size.x), int(size.y), false, Image.FORMAT_RGB8)
	var half := Vector2i(int(size.x) / 2, int(size.y) / 2)
	for k in VIEWS.size():
		cam.look_at_from_position(VIEWS[k][0], VIEWS[k][1])
		cam.current = true
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		shot.convert(Image.FORMAT_RGB8)
		shot.resize(half.x, half.y)
		sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, half), Vector2i((k % 2) * half.x, (k / 2) * half.y))
	sheet.save_png(out)
	print("SAVED ", out)
	quit(0 if bad == 0 else 1)


func _check(mi: MeshInstance3D) -> void:
	var mesh := mi.mesh
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var pts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var count := idx.size() / 3
		var wrong := 0
		var down := 0
		for t in count:
			var a := pts[idx[t * 3]]
			var b := pts[idx[t * 3 + 1]]
			var c := pts[idx[t * 3 + 2]]
			var face := (c - a).cross(b - a)        # Godot's front: clockwise as seen
			var n := nrm[idx[t * 3]] + nrm[idx[t * 3 + 1]] + nrm[idx[t * 3 + 2]]
			if face.dot(n) < 0.0:
				wrong += 1
			if face.dot(a + b + c) < 0.0:
				down += 1
		var line := "%-16s tris %5d  inside-out %d" % [mi.name, count, wrong]
		if wrong > count / 50:
			bad += 1
			line += "  BAD"
		if mi.name in ["ice_surface", "pond_bed", "ground", "snowbanks"]:
			line += "  facing in %d" % down
			if down > 0:
				bad += 1
		if mi.name == "ice_surface":
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var worst := 0.0
			for i in pts.size():
				var th := acos(clampf(pts[i].y / pts[i].length(), -1.0, 1.0))
				var ph := atan2(pts[i].z, pts[i].x)
				var want := Vector2(0.5 + 0.5 * th * cos(ph), 0.5 + 0.5 * th * sin(ph))
				worst = maxf(worst, want.distance_to(uv[i]))
			line += "  uv error %.4f" % worst
			if worst > 0.001:
				bad += 1
		elif mi.name.begins_with("frozen_") or mi.name in ["pond_bed", "rim_rocks"]:
			var col = arrays[Mesh.ARRAY_COLOR]
			var lo := 3.0
			if col != null:
				for c: Color in col:
					lo = minf(lo, c.r + c.g + c.b)
			line += "  darkest colour sum %.2f" % lo
			if col == null or lo > 2.9:
				bad += 1
				line += "  NO COLOURS"
		print(line)
