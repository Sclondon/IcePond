extends SceneTree
## Paints the ice's markings once, into textures/ice/ (run headless; the game only reads the PNGs):
##
##   ice_marks.png, in the pond's own map (Planet.ice_uv: 0.5 + 0.5 * theta * (cos phi, sin phi)):
##     R  cracks: long pressure cracks across the pond and starbursts with branching arms
##     G  bubbles: strings and clusters of trapped air
##     B  frost: thick at the edge, fading in over a few metres, with ragged patches
##     A  powder: a dusting of snow blown over the ice in soft patches
##   noise.png: soft tiling noise for the snow and for breaking up the ice.
##
##   godot --headless --path . -s res://tools/make_ice_textures.gd

const SIZE := 1024
const R_ICE := 22.0
var rng := RandomNumberGenerator.new()
var cracks := PackedFloat32Array()
var bubbles := PackedFloat32Array()


func _initialize() -> void:
	rng.seed = 7
	cracks.resize(SIZE * SIZE)
	bubbles.resize(SIZE * SIZE)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://textures/ice"))
	_paint_cracks()
	_paint_bubbles()
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var uv := Vector2((x + 0.5) / SIZE, (y + 0.5) / SIZE)
			var d := uv - Vector2(0.5, 0.5)
			var theta := d.length() * 2.0
			var phi := atan2(d.y, d.x)
			var edge := (_pond_angle(phi) - theta) * R_ICE          # metres in from the edge
			var n := noise.get_noise_2d(x, y) * 0.5 + 0.5
			var frost := clampf(1.0 - edge / (1.0 + 1.6 * n), 0.0, 1.0)
			frost = maxf(frost, smoothstep(0.66, 0.8, n) * 0.55)
			var dust := smoothstep(0.55, 0.78, noise.get_noise_2d(x * 0.6 + 300.0, y * 0.6) * 0.5 + 0.5) * 0.7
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
	print("ICE TEXTURES DONE")
	quit()


## ice_fog.png, same map: how milky the ice is (0 black-clear, see right down; 1 cloudy white).
## Big soft patches of each, with wisps of cloud and a cloudier band near the edge.
func _paint_fog() -> void:
	var fs := 512
	var big := FastNoiseLite.new()
	big.seed = 23
	big.frequency = 0.006
	big.fractal_octaves = 3
	var wisp := FastNoiseLite.new()
	wisp.seed = 41
	wisp.frequency = 0.022
	wisp.fractal_octaves = 4
	var img := Image.create(fs, fs, false, Image.FORMAT_L8)
	for y in fs:
		for x in fs:
			var d := Vector2((x + 0.5) / fs, (y + 0.5) / fs) - Vector2(0.5, 0.5)
			var theta := d.length() * 2.0
			var edge := (_pond_angle(atan2(d.y, d.x)) - theta) * R_ICE
			var n := big.get_noise_2d(x, y) * 0.5 + 0.5
			var milky := smoothstep(0.42, 0.68, n)
			milky = maxf(milky, smoothstep(0.6, 0.85, wisp.get_noise_2d(x, y) * 0.5 + 0.5) * 0.45)
			milky = maxf(milky, clampf(1.0 - edge / 4.0, 0.0, 1.0) * 0.5)
			img.set_pixel(x, y, Color(milky, milky, milky))
	img.save_png("res://textures/ice/ice_fog.png")


func _pond_angle(phi: float) -> float:
	var e := 1.0 / sqrt(pow(cos(phi) / 0.85, 2.0) + pow(sin(phi) / 0.65, 2.0))
	return e * (1.0 + 0.06 * sin(3.0 * phi + 0.7) + 0.04 * sin(5.0 * phi + 2.1))


func _stamp(buf: PackedFloat32Array, p: Vector2, radius: float, value: float) -> void:
	var r := int(ceil(radius)) + 1
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var x := int(p.x) + dx
			var y := int(p.y) + dy
			if x < 0 or y < 0 or x >= SIZE or y >= SIZE:
				continue
			var d := Vector2(x + 0.5, y + 0.5).distance_to(p)
			var k := clampf(1.0 - (d - radius + 0.7) / 1.4, 0.0, 1.0)
			var i := y * SIZE + x
			buf[i] = maxf(buf[i], value * k)


func _line(buf: PackedFloat32Array, a: Vector2, b: Vector2, width: float, value: float) -> void:
	var n := int(a.distance_to(b) * 1.5) + 1
	for s in n + 1:
		_stamp(buf, a.lerp(b, float(s) / n), width, value)


func _crack(start: Vector2, dir: float, length: float, width: float, value: float, depth: int) -> void:
	var p := start
	var a := dir
	var walked := 0.0
	while walked < length:
		var step := rng.randf_range(4.0, 9.0)
		a += rng.randf_range(-0.45, 0.45)
		var q := p + Vector2(cos(a), sin(a)) * step
		var w := width * (1.0 - walked / length * 0.7)
		_line(cracks, p, q, w, value)
		if depth > 0 and rng.randf() < 0.05:
			_crack(q, a + rng.randf_range(0.6, 1.3) * (1 if rng.randf() < 0.5 else -1), length * 0.35, w * 0.7, value * 0.85, depth - 1)
		p = q
		walked += step


func _paint_cracks() -> void:
	# long pressure cracks across the pond
	for i in 4:
		var a := rng.randf() * TAU
		var start := Vector2(SIZE * 0.5, SIZE * 0.5) + Vector2(cos(a), sin(a)) * SIZE * 0.38
		_crack(start, a + PI + rng.randf_range(-0.5, 0.5), SIZE * 0.7, 1.4, 0.9, 2)
	# starbursts where something hit
	for i in 6:
		var c := Vector2(SIZE * 0.5, SIZE * 0.5) + Vector2(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.25, 0.25)) * SIZE
		var arms := rng.randi_range(5, 8)
		for k in arms:
			_crack(c, TAU * k / arms + rng.randf_range(-0.2, 0.2), rng.randf_range(25.0, 70.0), 1.1, 0.75, 1)
		_stamp(cracks, c, 2.5, 0.9)


func _paint_bubbles() -> void:
	for i in 90:       # strings of bubbles that rose and froze
		var p := Vector2(rng.randf_range(0.12, 0.88), rng.randf_range(0.18, 0.82)) * SIZE
		var a := rng.randf() * TAU
		var n := rng.randi_range(3, 12)
		var r := rng.randf_range(1.2, 3.2)
		for k in n:
			_stamp(bubbles, p, r, rng.randf_range(0.6, 1.0))
			p += Vector2(cos(a), sin(a)) * (r * 2.0 + rng.randf_range(1.0, 5.0))
			a += rng.randf_range(-0.4, 0.4)
			r = maxf(0.8, r * rng.randf_range(0.75, 1.1))
	for i in 1400:     # loose specks
		var p := Vector2(rng.randf_range(0.08, 0.92), rng.randf_range(0.12, 0.88)) * SIZE
		_stamp(bubbles, p, rng.randf_range(0.5, 1.6), rng.randf_range(0.35, 0.8))
