extends SceneTree
## Memory after the game has run a few seconds: static (CPU) memory, video memory, and an itemised
## list of every texture the scene uses (found through its materials, the sky and its viewports),
## with sizes worked out from each texture's width, height, format and mipmaps, biggest first.
## For finding what a phone runs out of.
##   godot --path . --audio-driver Dummy --position 400,1500 --resolution 450x800 -s res://tests/mem_probe.gd -- --offline [--lowmem]
## Other projects: -- --scene=res://<main>.tscn

var main: Node
var f := 0
var seen := {}
var rows := []


func _initialize() -> void:
	var scene: String = ProjectSettings.get_setting("application/run/main_scene")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scene="):
			scene = a.trim_prefix("--scene=")
	main = (load(scene) as PackedScene).instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	f += 1
	if f == 300:
		var mb := 1.0 / (1024.0 * 1024.0)
		print("MEM static %.1f MB  video %.1f MB  textures %.1f MB  buffers %.1f MB  objects %d  nodes %d  window %s" % [
			Performance.get_monitor(Performance.MEMORY_STATIC) * mb,
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) * mb,
			Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) * mb,
			Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) * mb,
			Performance.get_monitor(Performance.OBJECT_COUNT),
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			DisplayServer.window_get_size()])
		_walk(root)
		for we in root.find_children("*", "WorldEnvironment", true, false):
			var env := (we as WorldEnvironment).environment
			if env and env.sky and env.sky.sky_material:
				_material(env.sky.sky_material, "sky")
		rows.sort_custom(func(a, b): return a[0] > b[0])
		var total := 0.0
		for r in rows:
			total += r[0]
		print("TEXTURES found: %d, %.1f MB in all" % [rows.size(), total * mb])
		for r in rows.slice(0, 30):
			print("TEX %6.2f MB  %s" % [r[0] * mb, r[1]])
		quit()
	return false


func _walk(n: Node) -> void:
	if n is SubViewport:
		var v := n as SubViewport
		var b := float(v.size.x * v.size.y) * (8.0 if v.use_hdr_2d else 4.0)
		rows.append([b, "SubViewport %s %dx%d%s" % [v.name, v.size.x, v.size.y, " hdr" if v.use_hdr_2d else ""]])
	if n is GeometryInstance3D:
		var g := n as GeometryInstance3D
		if g.material_override:
			_material(g.material_override, str(n.name))
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh:
				for s in mi.mesh.get_surface_count():
					var m := mi.get_surface_override_material(s)
					_material(m if m else mi.mesh.surface_get_material(s), str(n.name))
		if n is CPUParticles3D and (n as CPUParticles3D).mesh:
			var pm := (n as CPUParticles3D).mesh
			for s in pm.get_surface_count():
				_material(pm.surface_get_material(s), str(n.name))
	if n is CanvasItem and (n as CanvasItem).material:
		_material((n as CanvasItem).material, str(n.name))
	for c in n.get_children():
		_walk(c)


func _material(m: Material, who: String) -> void:
	if m == null:
		return
	if m is ShaderMaterial:
		var sm := m as ShaderMaterial
		if sm.shader:
			for u in sm.shader.get_shader_uniform_list():
				var v = sm.get_shader_parameter(u["name"])
				if v is Texture2D:
					_tex(v, who + " " + str(u["name"]))
	elif m is BaseMaterial3D:
		for p in ["albedo_texture", "emission_texture", "normal_texture", "roughness_texture"]:
			var t = m.get(p)
			if t is Texture2D:
				_tex(t, who + " " + p)


func _tex(t: Texture2D, who: String) -> void:
	if seen.has(t):
		return
	seen[t] = true
	if t is ViewportTexture:
		return                      # counted as its SubViewport
	var w := t.get_width()
	var h := t.get_height()
	var bpp := 4.0
	var mips := false
	var img: Image = null
	if t is CompressedTexture2D or t is ImageTexture:
		img = t.get_image()
	if img:
		mips = img.has_mipmaps()
	var b := float(img.get_data_size()) if img else float(w * h) * bpp
	var label: String = t.resource_path.get_file() if t.resource_path != "" else t.get_class()
	rows.append([b, "%dx%d%s %s (%s)" % [w, h, " mips" if mips else "", label, who]])
