extends SceneTree
## Paints the ice's markings once, into textures/ice/ (run headless; the game only reads the PNGs).
## Every texture is in the ice's map of the whole planet (Planet.ice_uv, an octahedral map), and
## everything is placed and sized in metres on the sphere, then drawn into the map (each pixel's
## direction from Planet.uv_dir, noise read in 3D), so nothing breaks at the map's folds.
##
##   ice_marks.png (2048):
##     R  cracks: long pressure cracks across the ice and starbursts with branching arms
##     G  bubbles: strings and clusters of trapped air
##     B  frost: by the snow islands' edges, fading out over a metre or two, and ragged patches
##     A  powder: a dusting of snow blown over the ice in soft patches
##   ice_fog.png (1024): how milky the ice is (0 clear, 1 the cloudiest; the shader keeps even that
##     translucent): big soft patches, wisps, a little cloudier near the islands.
##   noise.png: soft tiling noise for the snow and for breaking up the ice.
##
##   godot --headless --path . --audio-driver Dummy -s res://tools/make_ice_textures.gd

const SIZE := 2048
const FOG_SIZE := 1024
const EDGE_GRID := 512
const R := Planet.R_ICE
var rng := RandomNumberGenerator.new()
var cracks := PackedFloat32Array()
var bubbles := PackedFloat32Array()
var _edge := PackedFloat32Array()     # Planet.inside_pond on a coarse grid of the map


func _initialize() -> void:
	rng.seed = 7
	var t0 := Time.get_ticks_msec()
	cracks.resize(SIZE * SIZE)
	bubbles.resize(SIZE * SIZE)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://textures/ice"))
	_edge.resize(EDGE_GRID * EDGE_GRID)
	for y in EDGE_GRID:
		for x in EDGE_GRID:
			var d := Planet.uv_dir(Vector2((x + 0.5) / EDGE_GRID, (y + 0.5) / EDGE_GRID))
			_edge[y * EDGE_GRID + x] = Planet.inside_pond(d * R)
	_paint_cracks()
	_paint_bubbles()
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = 0.3            # per metre
	noise.fractal_octaves = 4
	var dust_n := FastNoiseLite.new()
	dust_n.seed = 12
	dust_n.frequency = 0.18
	dust_n.fractal_octaves = 4
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var uv := Vector2((x + 0.5) / SIZE, (y + 0.5) / SIZE)
			var p := Planet.uv_dir(uv) * R
			var edge := _edge_at(uv)
			var n := noise.get_noise_3dv(p) * 0.5 + 0.5
			var frost := clampf(1.0 - edge / (0.8 + 1.4 * n), 0.0, 1.0) if edge > -0.5 else 0.0
			frost = maxf(frost, smoothstep(0.68, 0.82, n) * 0.4)
			var dust := smoothstep(0.58, 0.8, dust_n.get_noise_3dv(p) * 0.5 + 0.5) * 0.55
			var i := y * SIZE + x
			img.set_pixel(x, y, Color(clampf(cracks[i], 0.0, 1.0), clampf(bubbles[i], 0.0, 1.0), frost, dust))
	img.save_png("res://textures/ice/ice_marks.png")
	var tile := Image.create(512, 512, false, Image.FORMAT_L8)
	var tn := FastNoiseLite.new()
	tn.seed = 3
	tn.frequency = 0.02
	tn.fractal_octaves = 3
	var nimg := tn.get_seamless_image(512, 512, false, false, 0.1)
	nimg.convert(Image.FORMAT_L8)
	nimg.save_png("res://textures/ice/noise.png")
	_paint_fog()
	print("ICE TEXTURES DONE in %.0f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	quit()


func _paint_fog() -> void:
	var big := FastNoiseLite.new()
	big.seed = 23
	big.frequency = 0.075
	big.fractal_octaves = 3
	var wisp := FastNoiseLite.new()
	wisp.seed = 41
	wisp.frequency = 0.27
	wisp.fractal_octaves = 4
	var img := Image.create(FOG_SIZE, FOG_SIZE, false, Image.FORMAT_L8)
	for y in FOG_SIZE:
		for x in FOG_SIZE:
			var uv := Vector2((x + 0.5) / FOG_SIZE, (y + 0.5) / FOG_SIZE)
			var p := Planet.uv_dir(uv) * R
			var edge := _edge_at(uv)
			var n := big.get_noise_3dv(p) * 0.5 + 0.5
			var milky := smoothstep(0.5, 0.74, n)
			milky = maxf(milky, smoothstep(0.64, 0.86, wisp.get_noise_3dv(p) * 0.5 + 0.5) * 0.35)
			milky = maxf(milky, clampf(1.0 - edge / 3.0, 0.0, 1.0) * 0.4)
			img.set_pixel(x, y, Color(milky, milky, milky))
	img.save_png("res://textures/ice/ice_fog.png")


func _edge_at(uv: Vector2) -> float:
	var g := uv * EDGE_GRID - Vector2(0.5, 0.5)
	var x0 := clampi(int(floor(g.x)), 0, EDGE_GRID - 2)
	var y0 := clampi(int(floor(g.y)), 0, EDGE_GRID - 2)
	var fx := clampf(g.x - x0, 0.0, 1.0)
	var fy := clampf(g.y - y0, 0.0, 1.0)
	var a := lerpf(_edge[y0 * EDGE_GRID + x0], _edge[y0 * EDGE_GRID + x0 + 1], fx)
	var b := lerpf(_edge[(y0 + 1) * EDGE_GRID + x0], _edge[(y0 + 1) * EDGE_GRID + x0 + 1], fx)
	return lerpf(a, b, fy)


## A soft round mark `radius_m` metres across at the direction d.
func _stamp(buf: PackedFloat32Array, d: Vector3, radius_m: float, value: float) -> void:
	var p := Planet.ice_uv(d) * SIZE
	var radius := radius_m * Planet.px_per_m(d, SIZE)
	var r := int(ceil(radius)) + 1
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var x := int(p.x) + dx
			var y := int(p.y) + dy
			if x < 0 or y < 0 or x >= SIZE or y >= SIZE:
				continue
			var dist := Vector2(x + 0.5, y + 0.5).distance_to(p)
			var k := clampf(1.0 - (dist - radius + 0.7) / 1.4, 0.0, 1.0)
			var i := y * SIZE + x
			buf[i] = maxf(buf[i], value * k)


## A direction `m` metres from d along the tangent direction t (unit, tangent at d).
func _walk(d: Vector3, t: Vector3, m: float) -> Vector3:
	var a := m / R
	return (d * cos(a) + t * sin(a)).normalized()


func _tangent(d: Vector3) -> Vector3:
	var v := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
	v -= d * v.dot(d)
	return v.normalized() if v.length() > 0.01 else d.cross(Vector3.RIGHT).normalized()


func _random_dir() -> Vector3:
	while true:
		var v := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
		if v.length() > 0.1 and v.length() <= 1.0:
			return v.normalized()
	return Vector3.UP


func _on_ice(d: Vector3) -> bool:
	return _edge_at(Planet.ice_uv(d)) > 0.3


func _line(buf: PackedFloat32Array, a: Vector3, b: Vector3, width_m: float, value: float) -> void:
	var steps := int(a.angle_to(b) * R / 0.025) + 1
	for s in steps + 1:
		_stamp(buf, a.slerp(b, float(s) / steps), width_m, value)


func _crack(d: Vector3, t: Vector3, length: float, width: float, value: float, depth: int) -> void:
	var walked := 0.0
	while walked < length:
		var step := rng.randf_range(0.16, 0.36)
		t = t.rotated(d, rng.randf_range(-0.45, 0.45))
		var q := _walk(d, t, step)
		# carry the heading over to q
		t = (t - q * t.dot(q)).normalized()
		if _on_ice(q):
			_line(cracks, d, q, width * (1.0 - walked / length * 0.7), value)
		if depth > 0 and rng.randf() < 0.05:
			var side := t.rotated(q, rng.randf_range(0.6, 1.3) * (1 if rng.randf() < 0.5 else -1))
			_crack(q, side, length * 0.35, width * 0.7, value * 0.85, depth - 1)
		d = q
		walked += step


func _paint_cracks() -> void:
	for i in 22:          # long pressure cracks across the ice
		var d := _random_dir()
		_crack(d, _tangent(d), rng.randf_range(14.0, 28.0), 0.055, 0.9, 2)
	for i in 30:          # starbursts where something hit
		var c := _random_dir()
		if not _on_ice(c):
			continue
		var arms := rng.randi_range(5, 8)
		var t0 := _tangent(c)
		for k in arms:
			_crack(c, t0.rotated(c, TAU * k / arms + rng.randf_range(-0.2, 0.2)), rng.randf_range(1.0, 2.8), 0.045, 0.75, 1)
		_stamp(cracks, c, 0.1, 0.9)


func _paint_bubbles() -> void:
	for i in 520:         # strings of bubbles that rose and froze
		var d := _random_dir()
		if not _on_ice(d):
			continue
		var t := _tangent(d)
		var n := rng.randi_range(3, 12)
		var r := rng.randf_range(0.05, 0.13)
		for k in n:
			_stamp(bubbles, d, r, rng.randf_range(0.6, 1.0))
			var q := _walk(d, t, r * 2.0 + rng.randf_range(0.04, 0.2))
			t = (t - q * t.dot(q)).normalized().rotated(q, rng.randf_range(-0.4, 0.4))
			d = q
			r = maxf(0.03, r * rng.randf_range(0.75, 1.1))
	for i in 8000:        # loose specks
		var d := _random_dir()
		if _on_ice(d):
			_stamp(bubbles, d, rng.randf_range(0.02, 0.064), rng.randf_range(0.35, 0.8))
