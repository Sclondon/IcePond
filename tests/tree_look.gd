extends SceneTree
## The three decorated trees from four sides (and the low twins), in one picture, and the
## winding check on every tree mesh (each triangle's own facing against its normals).
##
##   godot --path . --audio-driver Dummy --position 400,1500 --resolution 1600x900 -s res://tests/tree_look.gd -- --out=<png>
##   godot --headless --path . --audio-driver Dummy -s res://tests/tree_look.gd -- --check     (winding only)

var out_path := "user://tree_look.png"
var check_only := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_path = a.substr(6)
		elif a == "--check":
			check_only = true
	_run.call_deferred()


func _run() -> void:
	var bad := _winding()
	if check_only:
		quit(1 if bad > 0 else 0)
		return
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.78)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.62, 0.68, 0.85)
	env.environment.ambient_light_energy = 0.7
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.82, 0.6)
	sun.light_energy = 1.1
	sun.rotation = Vector3(deg_to_rad(-25), deg_to_rad(40), 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.92, 0.94, 1.0)
	ground.material_override = gm
	world.add_child(ground)
	var Tree3 := load("res://scripts/decorated_tree.gd")
	var trees: Array[Node3D] = []
	for i in 3:
		for lo in 2:
			var t: Node3D = Tree3.new()
			t.variant = i
			t.tree_seed = 5 + i
			t.low = lo == 1
			t.position = Vector3((i - 1) * 5.5, -0.0, -9.0 * lo)
			world.add_child(t)
			trees.append(t)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.fov = 50
	var shots: Array[Image] = []
	for side in 4:
		var turn := side * PI / 2
		for t in trees:
			t.rotation.y = turn
		cam.look_at_from_position(Vector3(0, 3.6, 13.5), Vector3(0, 3.3, 0))
		for _f in 8:
			await process_frame
		shots.append(root.get_texture().get_image())
	# low twins (behind) from closer, and the middle tree close up
	for t in trees:
		t.rotation.y = 0
	cam.look_at_from_position(Vector3(0, 4.5, 6.0), Vector3(0, 3.0, -9.0))
	for _f in 8:
		await process_frame
	shots.append(root.get_texture().get_image())
	cam.look_at_from_position(Vector3(1.0, 3.0, 4.2), Vector3(0, 2.4, 0))
	for _f in 8:
		await process_frame
	shots.append(root.get_texture().get_image())
	var w := shots[0].get_width() / 2
	var h := shots[0].get_height() / 2
	var sheet := Image.create(w * 2, h * 3, false, Image.FORMAT_RGBA8)
	for k in shots.size():
		var s := shots[k]
		s.convert(Image.FORMAT_RGBA8)
		s.resize(w, h)
		sheet.blit_rect(s, Rect2i(0, 0, w, h), Vector2i((k % 2) * w, (k / 2) * h))
	sheet.save_png(out_path)
	print("SAVED ", out_path)
	for t in trees:
		var lights := t.find_child("Lights", true, false)
		var orn := t.find_child("Ornaments", true, false)
		print("TREE variant=%d low=%s bulbs=%d light_tris=%d ornaments=%d orn_tris=%d" % [t.variant, t.low,
			lights.bulb_count() if lights else 0, lights.triangle_count() if lights else 0,
			orn.count() if orn else 0, orn.triangle_count() if orn else 0])
		var needles := t.find_child("Needles", true, false) as MeshInstance3D
		var snow_tris := 0
		for m in t.find_child("Snow", true, false).find_children("*", "MeshInstance3D", true, false):
			if (m as MeshInstance3D).visible:
				snow_tris += (m as MeshInstance3D).mesh.get_faces().size() / 3
		print("  needles %d, snow %d triangles" % [needles.mesh.get_faces().size() / 3, snow_tris])
	quit()


func _winding() -> int:
	var total_bad := 0
	for key in ["a", "b", "c"]:
		var scene: Node = (load("res://models/trees/snow_%s.glb" % key) as PackedScene).instantiate()
		for mi in scene.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = (mi as MeshInstance3D).mesh
			var bad := 0
			var tris := 0
			for s in mesh.get_surface_count():
				var arr := mesh.surface_get_arrays(s)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
				for t in range(0, idx.size(), 3):
					var a := idx[t]
					var b := idx[t + 1]
					var c := idx[t + 2]
					var geo := (v[c] - v[a]).cross(v[b] - v[a])
					if geo.length_squared() < 1e-14:
						continue
					tris += 1
					if geo.dot(n[a] + n[b] + n[c]) < 0.0:
						bad += 1
			print("WINDING %s/%s: %d of %d triangles against their normals" % [key, mi.name, bad, tris])
			total_bad += bad
		scene.free()
	return total_bad
