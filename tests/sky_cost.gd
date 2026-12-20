extends SceneTree
## What the sky costs to draw: only the sky (SpaceSky, nothing else) rendered into a big offscreen
## view, 2400x2400 (more than a phone screen), vsync off; prints the average frame time over 400
## frames and the GPU time the engine measures, looking at the horizon, at a great comet's side, and straight up.
##   godot --path . --audio-driver Dummy --position 400,1500 --resolution 320x240 -s res://tests/sky_cost.gd

const SIZE := 2400
const VIEWS := [["horizon", Vector3(0, 0.15, -1)], ["side", Vector3(-0.5, 0.15, 0.85)], ["up", Vector3(0.05, 1, 0.1)]]

var vp: SubViewport
var cam: Camera3D
var f := 0
var view := 0
var t0 := 0
var gpu := 0.0


func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var space := SpaceSky.new()
	root.add_child(space)
	vp = SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	root.add_child(vp)
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = space.sky
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	vp.add_child(sun)
	sun.look_at_from_position(Vector3(30, 22, 18), Vector3.ZERO, Vector3.UP)
	cam = Camera3D.new()
	cam.fov = 75.0
	vp.add_child(cam)
	cam.current = true
	_aim()


func _aim() -> void:
	var dir: Vector3 = VIEWS[view][1]
	cam.look_at_from_position(Vector3.ZERO, dir.normalized(), Vector3.UP if absf(dir.normalized().y) < 0.9 else Vector3.FORWARD)


func _process(_d: float) -> bool:
	f += 1
	if f > 60:
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
	if f == 60:
		gpu = 0.0
		t0 = Time.get_ticks_usec()
	if f == 460:
		var ms := float(Time.get_ticks_usec() - t0) / 400.0 / 1000.0
		print("SKY %s %.2f ms a frame, GPU %.2f ms, at %dx%d" % [VIEWS[view][0], ms, gpu / 399.0, SIZE, SIZE])
		view += 1
		if view >= VIEWS.size():
			quit()
			return false
		f = 0
		_aim()
	return false
