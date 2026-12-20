extends SceneTree
## Paints the three moons ONCE into textures/sky/moons.png: three rows, each a whole moon's surface
## (longitude across, latitude down, 512 x 256). The sky shader only lights and turns them.
##   row 0: a big pale grey moon: dark seas, many craters, bright rays round two young ones
##   row 1: a rust-orange moon: banded dusty plains, fewer worn craters
##   row 2: a small icy blue-green moon: criss-crossed brown cracks, a few fresh craters
## Run: "$G" --headless --path . -s res://tools/make_moon_textures.gd

const W := 512
const H := 256


func _init() -> void:
	var img := Image.create(W, H * 3, false, Image.FORMAT_RGB8)
	_paint(img, 0)
	_paint(img, 1)
	_paint(img, 2)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://textures/sky"))
	var err := img.save_png("res://textures/sky/moons.png")
	print("moons.png ", err)
	quit()


func _dir(x: int, y: int) -> Vector3:
	var lon := (float(x) + 0.5) / W * TAU - PI
	var lat := (0.5 - (float(y) + 0.5) / H) * PI
	return Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))


func _paint(img: Image, row: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242 + row * 97
	var n1 := FastNoiseLite.new()
	n1.seed = 11 + row
	n1.frequency = 1.3
	n1.fractal_octaves = 5
	var n2 := FastNoiseLite.new()
	n2.seed = 37 + row
	n2.frequency = 4.0
	n2.fractal_octaves = 4
	var n3 := FastNoiseLite.new()
	n3.seed = 71 + row
	n3.noise_type = FastNoiseLite.TYPE_CELLULAR
	n3.frequency = 3.0
	n3.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	# Base colours: a lightness field per pixel first, craters change it after.
	var light := PackedFloat32Array()
	light.resize(W * H)
	var tint := []
	tint.resize(W * H)
	for y in H:
		for x in W:
			var p := _dir(x, y)
			var a := n1.get_noise_3dv(p)
			var b := n2.get_noise_3dv(p * 1.7)
			var c := Color()
			var l := 0.0
			match row:
				0:
					var sea := smoothstep(-0.02, 0.3, a)
					l = 0.80 - 0.26 * sea + 0.08 * b
					c = Color(0.86, 0.85, 0.83).lerp(Color(0.62, 0.64, 0.70), sea)
				1:
					var band := sin(p.y * 9.0 + a * 3.0) * 0.5 + 0.5
					l = 0.62 + 0.18 * band + 0.10 * b
					c = Color(0.93, 0.55, 0.32).lerp(Color(0.80, 0.42, 0.28), band * 0.7 + a * 0.3)
				2:
					var crack := 1.0 - smoothstep(0.0, 0.06, absf(n3.get_noise_3dv(p)))
					var crack2 := 1.0 - smoothstep(0.0, 0.05, absf(n2.get_noise_3dv(p * 0.6)))
					var dark := maxf(crack * 0.8, crack2 * 0.6)
					l = 0.88 + 0.06 * b - 0.35 * dark
					c = Color(0.80, 0.94, 0.95).lerp(Color(0.62, 0.42, 0.34), dark)
			light[y * W + x] = l
			tint[y * W + x] = c
	# Craters: each a dark floor, a bright rim, a faint ring of throw-out; some with rays.
	var count: int = [170, 70, 26][row]
	for i in count:
		var cdir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		var rad: float = 0.02 + pow(rng.randf(), 3.0) * [0.22, 0.20, 0.12][row]
		var fresh: bool = rng.randf() < [0.18, 0.05, 0.6][row]
		var worn: float = [1.0, 0.5, 1.0][row]
		var rays: bool = fresh and rad > 0.06 and row == 0 and i < 40
		var reach: float = rad * (4.0 if rays else 1.8)
		_crater(light, cdir, rad, reach, worn, fresh, rays, rng.randi())
	for y in H:
		for x in W:
			var c: Color = tint[y * W + x]
			var l := clampf(light[y * W + x], 0.05, 1.0)
			img.set_pixel(x, row * H + y, Color(c.r * l, c.g * l, c.b * l))


func _crater(light: PackedFloat32Array, cdir: Vector3, rad: float, reach: float, worn: float,
		fresh: bool, rays: bool, seed_i: int) -> void:
	var clat := asin(cdir.y)
	var lat0 := clatf(clat - reach)
	var lat1 := clatf(clat + reach)
	var y0 := int(floor((0.5 - lat1 / PI) * H))
	var y1 := int(ceil((0.5 - lat0 / PI) * H))
	var cosr := cos(reach)
	for y in range(maxi(y0, 0), mini(y1 + 1, H)):
		for x in W:
			var p := _dir(x, y)
			var cd := p.dot(cdir)
			if cd < cosr:
				continue
			var ang := acos(clampf(cd, -1.0, 1.0))
			var t := ang / rad
			var dl := 0.0
			if t < 1.0:
				# Bowl: darker toward the middle, a small bright peak in big ones.
				dl -= 0.16 * worn * (1.0 - t * t) * (0.6 if fresh else 1.0)
				if rad > 0.08:
					dl += 0.12 * exp(-t * t * 60.0)
			# Rim, brighter on fresh craters.
			dl += (0.13 if fresh else 0.06) * worn * exp(-pow((t - 1.0) / 0.12, 2.0))
			# Throw-out blanket.
			if t > 1.0:
				dl += (0.10 if fresh else 0.03) * exp(-(t - 1.0) * 2.5)
			if rays and t > 1.0:
				var tang := p - cdir * cd
				var e1 := cdir.cross(Vector3.UP if absf(cdir.y) < 0.9 else Vector3.RIGHT).normalized()
				var e2 := cdir.cross(e1)
				var a := atan2(tang.dot(e2), tang.dot(e1))
				var ray := pow(maxf(sin(a * 7.0 + seed_i % 13) * sin(a * 11.0 + seed_i % 7), 0.0), 3.0)
				dl += 0.22 * ray * exp(-(t - 1.0) / 1.2)
			light[y * W + x] += dl


func clatf(v: float) -> float:
	return clampf(v, -PI * 0.5, PI * 0.5)
