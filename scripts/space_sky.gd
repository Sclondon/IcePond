class_name SpaceSky
extends Node
## The sky round the planet (CLAUDE.md, "Decision: the sky"). The still parts are painted ONCE into
## two panoramas by tools/make_sky_texture.gd (the violet night, clouds of colour and the two great
## comets in textures/sky/sky_color.png; the constellations as a grey mask in sky_stars.png). The
## sky shader reads them and adds only what moves: the fine star field and the constellations'
## twinkle, the comets' bright heads, the sun's glow and the aurora. The moons are not in the sky:
## three lit spheres out in space beyond the planetoids, orbiting and turning (made here).
##
## main.gd: `var space := SpaceSky.new(); add_child(space); env.sky = space.sky`

const SHADER := preload("res://shaders/space_sky.gdshader")
const MOONS := preload("res://textures/sky/moons.png")
const SKY_COLOR := "res://textures/sky/sky_color.png"
const SKY_COLOR_HALF := "res://textures/sky/sky_color_half.png"      # phones
const SKY_STARS := "res://textures/sky/sky_stars.png"
## Where the sun is (main.gd's sun stands at (30, 22, 18) looking at the centre). Repaint the sky if
## it moves: the comets' tails point away from it.
const SUN_DIR := Vector3(30.0, 22.0, 18.0)

## Christmas figures, each a list of strokes (points in -1..1, up is +y). Every stroke's points
## become stars, joined by lines; "dots" are extra stars with no lines.
const FIGURES := {
	"penguin": {
		"strokes": [
			[[0.0, 1.0], [0.36, 0.84], [0.12, 0.68], [0.34, 0.1], [0.24, -0.9], [-0.26, -0.9],
				[-0.38, -0.3], [-0.3, 0.4], [-0.2, 0.82], [0.0, 1.0]],
			[[-0.3, 0.4], [-0.62, -0.18], [-0.38, -0.3]],
		],
		"dots": [[0.06, 0.86]],
	},
	"bauble": {
		"strokes": [
			[[-0.27, 0.45], [-0.65, 0.12], [-0.65, -0.42], [-0.27, -0.8], [0.27, -0.8],
				[0.65, -0.42], [0.65, 0.12], [0.27, 0.45], [-0.27, 0.45]],
			[[-0.17, 0.45], [-0.17, 0.66], [0.17, 0.66], [0.17, 0.45]],
			[[-0.08, 0.66], [0.0, 0.92], [0.08, 0.66]],
		],
		"dots": [[-0.3, -0.05], [0.25, -0.3]],
	},
	"tree": {
		"strokes": [
			[[0.0, 0.9], [-0.32, 0.45], [-0.14, 0.45], [-0.52, -0.05], [-0.24, -0.05],
				[-0.72, -0.6], [-0.12, -0.6], [-0.12, -0.9], [0.12, -0.9], [0.12, -0.6],
				[0.72, -0.6], [0.24, -0.05], [0.52, -0.05], [0.14, 0.45], [0.32, 0.45], [0.0, 0.9]],
		],
		"dots": [[0.0, 1.06]],
	},
	"star": {
		"strokes": [],
		"star_points": 5,
	},
	"candy_cane": {
		"strokes": [
			[[0.2, -1.0], [0.2, -0.3], [0.2, 0.4], [0.1, 0.78], [-0.2, 0.95], [-0.52, 0.82],
				[-0.64, 0.5], [-0.56, 0.3]],
		],
		"dots": [],
	},
	"snowflake": {
		"strokes": [],
		"flake": true,
	},
	"present": {
		"strokes": [
			[[-0.7, -0.85], [0.7, -0.85], [0.7, 0.35], [-0.7, 0.35], [-0.7, -0.85]],
			[[0.0, -0.85], [0.0, 0.35]],
			[[0.0, 0.35], [-0.42, 0.78], [-0.55, 0.42], [0.0, 0.35]],
			[[0.0, 0.35], [0.42, 0.78], [0.55, 0.42], [0.0, 0.35]],
		],
		"dots": [],
	},
	"mitten": {
		"strokes": [
			[[-0.42, -0.62], [-0.42, -0.98], [0.38, -0.98], [0.38, -0.62], [-0.42, -0.62]],
			[[-0.42, -0.62], [-0.48, 0.2], [-0.34, 0.74], [0.0, 0.94], [0.3, 0.78],
				[0.42, 0.25], [0.4, -0.1]],
			[[0.4, -0.1], [0.74, 0.12], [0.7, 0.42], [0.44, 0.3]],
			[[0.4, -0.1], [0.38, -0.62]],
		],
		"dots": [],
	},
}

## Where each figure sits: azimuth round the sky's +Y and elevation, degrees; size is its
## half-height in radians. Four round the sky's equator (seen from the planet's sides), two over
## each pole (seen from the top and bottom), clear of the aurora's band (about 20 to 45 degrees).
const PLACES := [
	["penguin", 75.0, 4.0, 0.21],
	["tree", 165.0, -6.0, 0.22],
	["bauble", 255.0, 8.0, 0.17],
	["star", 345.0, -4.0, 0.15],
	["candy_cane", 10.0, 66.0, 0.17],
	["snowflake", 190.0, 70.0, 0.17],
	["present", 100.0, -66.0, 0.17],
	["mitten", 280.0, -70.0, 0.17],
]

## The two great comets, fixed in the sky on opposite sides (so one is up from anywhere on the
## planetoids): azimuth round the sky's +Y and elevation of the head (degrees), and how far and which
## way the dust tail bends. Heads sit about 90 degrees from the sun (clear of its glare), between the
## equator's constellations and below the aurora's band; tails point away from the sun.
const COMETS := [
	[118.0, 10.0, 1.0],
	[298.0, 4.0, -1.0],
]

## The moons: radius (radians, as seen from the middle), orbit axis tilt (degrees), orbit start
## (degrees), a full orbit (seconds), its own turn (seconds). They are spheres MOON_DISTANCE metres
## out, far past the planetoids (the farthest is ~90 m out) and the launch stars' flights.
const MOON_ORBITS := [
	[0.085, 18.0, 40.0, 900.0, 240.0],
	[0.048, -24.0, 160.0, 620.0, 150.0],
	[0.030, 35.0, 280.0, 420.0, 90.0],
]
const MOON_DISTANCE := 700.0

var sky: Sky
var material: ShaderMaterial
var moons: Array[MeshInstance3D] = []

var _t := 0.0


func _init() -> void:
	material = ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"sky_color", load(SKY_COLOR_HALF if Worlds.low_mem else SKY_COLOR))
	material.set_shader_parameter(&"sky_stars", load(SKY_STARS))
	material.set_shader_parameter(&"comet", comet_heads())
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		material.set_shader_parameter(&"aurora_layers", 2)
	sky = Sky.new()
	sky.sky_material = material
	# Nothing lights from the sky (ambient is a colour, reflections off): its light map stays tiny.
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	for i in MOON_ORBITS.size():
		var mi := MeshInstance3D.new()
		mi.name = "Moon%d" % i
		var sphere := SphereMesh.new()
		sphere.radius = 1.0
		sphere.height = 2.0
		sphere.radial_segments = 48
		sphere.rings = 24
		mi.mesh = sphere
		var m := StandardMaterial3D.new()
		# each moon is one row of moons.png (longitude across, latitude down)
		m.albedo_texture = MOONS
		m.uv1_scale = Vector3(1.0, 1.0 / 3.0, 1.0)
		m.uv1_offset = Vector3(0.0, float(i) / 3.0 + 0.002, 0.0)
		m.roughness = 1.0
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		m.disable_ambient_light = true      # the night side dark, as a moon's is (phases)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var r: float = MOON_DISTANCE * tan(MOON_ORBITS[i][0])
		mi.scale = Vector3.ONE * r
		moons.append(mi)
		add_child(mi)
	_place_moons()


func _process(delta: float) -> void:
	_t += delta
	_place_moons()


## Moon i's direction from the middle of the galaxy.
func moon_dir(i: int) -> Vector3:
	var m: Array = MOON_ORBITS[i]
	var axis := Vector3.UP.rotated(Vector3.RIGHT, deg_to_rad(m[1])).rotated(Vector3.UP, deg_to_rad(m[2] * 0.7))
	var start := axis.cross(Vector3.FORWARD).normalized()
	return start.rotated(axis, deg_to_rad(m[2]) + _t / m[3] * TAU)


func _place_moons() -> void:
	for i in moons.size():
		var m: Array = MOON_ORBITS[i]
		var axis := Vector3.UP.rotated(Vector3.RIGHT, deg_to_rad(m[1])).rotated(Vector3.UP, deg_to_rad(m[2] * 0.7))
		var r := moons[i].scale.x
		moons[i].transform = Transform3D(Basis(axis, _t / m[4] * TAU).scaled(Vector3.ONE * r), moon_dir(i) * MOON_DISTANCE)


## The comets' heads (xyz) and dust-tail bends (w), for the sky shader and the painter.
static func comet_heads() -> Array:
	var list := []
	for c in COMETS:
		var az := deg_to_rad(c[0])
		var el := deg_to_rad(c[1])
		list.append(Vector4(cos(el) * cos(az), sin(el), cos(el) * sin(az), c[2]))
	return list


## The constellations' stars and lines, into a material with the con_* uniforms (the painter's).
static func send_constellations(material: ShaderMaterial) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1225
	var centers := []
	var rights := PackedVector3Array()
	var ups := PackedVector3Array()
	var ranges := []
	var stars := PackedVector3Array()
	var segs := []
	for place in PLACES:
		var fig: Dictionary = FIGURES[place[0]]
		var size: float = place[3]
		var strokes: Array = fig["strokes"].duplicate()
		if fig.has("star_points"):
			var pts := []
			for i in 11:
				var a := PI * 0.5 + TAU * float(i) / 10.0
				var r := 1.0 if i % 2 == 0 else 0.42
				pts.append([cos(a) * r, sin(a) * r])
			strokes.append(pts)
		if fig.has("flake"):
			for i in 6:
				var a := PI * 0.5 + TAU * float(i) / 6.0
				var dir := Vector2(cos(a), sin(a))
				var mid := dir * 0.55
				strokes.append([[0.0, 0.0], [mid.x, mid.y], [dir.x, dir.y]])
				for s in [-1.0, 1.0]:
					var tick := mid + dir.rotated(s * 0.7) * 0.32
					strokes.append([[mid.x, mid.y], [tick.x, tick.y]])
		var s0 := stars.size()
		var g0 := segs.size()
		var seen := {}
		for stroke in strokes:
			for i in stroke.size():
				var p := Vector2(stroke[i][0], stroke[i][1]) * size
				var key := Vector2i(roundi(p.x * 10000.0), roundi(p.y * 10000.0))
				if not seen.has(key):
					seen[key] = true
					stars.append(Vector3(p.x, p.y, rng.randf_range(0.75, 1.15)))
				if i > 0:
					var q := Vector2(stroke[i - 1][0], stroke[i - 1][1]) * size
					segs.append(Vector4(q.x, q.y, p.x, p.y))
		for dot in fig.get("dots", []):
			stars.append(Vector3(dot[0] * size, dot[1] * size, 0.7))
		var az := deg_to_rad(place[1])
		var el := deg_to_rad(place[2])
		var c := Vector3(cos(el) * cos(az), sin(el), cos(el) * sin(az))
		# Up on a figure: +Y round the equator (the right way up from the start, on top of the
		# planet); over a pole, toward that pole (right way up seen from under it).
		var pole := Vector3.DOWN if el < -0.6 else Vector3.UP
		var up := (pole - c * c.dot(pole)).normalized()
		var right := c.cross(up).normalized()
		centers.append(Vector4(c.x, c.y, c.z, cos(size * 1.25)))
		rights.append(right)
		ups.append(up)
		ranges.append(Vector4(s0, stars.size(), g0, segs.size()))
	assert(stars.size() <= 128 and segs.size() <= 128)
	material.set_shader_parameter(&"con_count", PLACES.size())
	material.set_shader_parameter(&"con_center", centers)
	material.set_shader_parameter(&"con_right", rights)
	material.set_shader_parameter(&"con_up", ups)
	material.set_shader_parameter(&"con_range", ranges)
	material.set_shader_parameter(&"con_star", stars)
	material.set_shader_parameter(&"con_seg", segs)
