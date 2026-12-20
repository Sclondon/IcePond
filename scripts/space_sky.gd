class_name SpaceSky
extends Node
## The sky round the planet: builds the Sky (one shader, shaders/space_sky.gdshader) and keeps it
## moving: the moons drift and turn, now and then a comet crosses. The constellations' stars and
## lines are sent to the shader once. CLAUDE.md, "Decision: the sky".
##
## main.gd: `var space := SpaceSky.new(); add_child(space); env.sky = space.sky`

const SHADER := preload("res://shaders/space_sky.gdshader")
const MOONS := preload("res://textures/sky/moons.png")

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

## The moons: radius (radians), orbit axis tilt (degrees), orbit start (degrees), a full orbit
## (seconds), its own turn (seconds).
const MOON_ORBITS := [
	[0.085, 18.0, 40.0, 900.0, 240.0],
	[0.048, -24.0, 160.0, 620.0, 150.0],
	[0.030, 35.0, 280.0, 420.0, 90.0],
]

var sky: Sky
var material: ShaderMaterial

var _t := 0.0
var _comet_wait := 0.0
var _comet_age := -1.0
var _comet_life := 50.0
var _comet_start := Vector3.UP
var _comet_axis := Vector3.RIGHT
var _comet_rate := 0.01
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()
	material = ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"moon_tex", MOONS)
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		material.set_shader_parameter(&"aurora_layers", 2)
	_send_constellations()
	sky = Sky.new()
	sky.sky_material = material
	# Nothing lights from the sky (ambient is a colour, reflections off): its light map stays tiny.
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	_comet_wait = _rng.randf_range(8.0, 16.0)
	_place_moons()


func _process(delta: float) -> void:
	_t += delta
	_place_moons()
	_comet_step(delta)


## Shows a comet now, in view (pictures and tests).
func comet_now(age := 18.0) -> void:
	_start_comet()
	_comet_age = age
	_comet_step(0.0)


func _place_moons() -> void:
	var dirs := []
	var bx := PackedVector3Array()
	var by := PackedVector3Array()
	var bz := PackedVector3Array()
	for m in MOON_ORBITS:
		var axis := Vector3.UP.rotated(Vector3.RIGHT, deg_to_rad(m[1])).rotated(Vector3.UP, deg_to_rad(m[2] * 0.7))
		var start := axis.cross(Vector3.FORWARD).normalized()
		var ang: float = deg_to_rad(m[2]) + _t / m[3] * TAU
		var d := start.rotated(axis, ang)
		dirs.append(Vector4(d.x, d.y, d.z, m[0]))
		var spin := Basis(axis, _t / m[4] * TAU)
		bx.append(spin.x)
		by.append(spin.y)
		bz.append(spin.z)
	material.set_shader_parameter(&"moon", dirs)
	material.set_shader_parameter(&"moon_bx", bx)
	material.set_shader_parameter(&"moon_by", by)
	material.set_shader_parameter(&"moon_bz", bz)


func _comet_step(delta: float) -> void:
	if _comet_age < 0.0:
		_comet_wait -= delta
		if _comet_wait <= 0.0:
			_start_comet()
		else:
			material.set_shader_parameter(&"comet_fade", 0.0)
			return
	_comet_age += delta
	if _comet_age > _comet_life:
		_comet_age = -1.0
		_comet_wait = _rng.randf_range(25.0, 60.0)
		material.set_shader_parameter(&"comet_fade", 0.0)
		return
	var head := _comet_start.rotated(_comet_axis, _comet_age * _comet_rate)
	var vel := _comet_axis.cross(head).normalized()
	var fade := smoothstep(0.0, 7.0, _comet_age) * (1.0 - smoothstep(_comet_life - 9.0, _comet_life, _comet_age))
	material.set_shader_parameter(&"comet_head", head)
	material.set_shader_parameter(&"comet_vel", vel)
	material.set_shader_parameter(&"comet_fade", fade)


## A comet starts somewhere the camera looks (a little above its middle) and crosses slowly
## sideways along a great circle, about 0.6 degrees a second.
func _start_comet() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var fwd := Vector3(0, 0.3, -1).normalized()
	var up := Vector3.UP
	if cam:
		fwd = -cam.global_transform.basis.z
		up = cam.global_transform.basis.y
	var right := fwd.cross(up).normalized()
	var side := 1.0 if _rng.randf() < 0.5 else -1.0
	var start := fwd.rotated(right, deg_to_rad(_rng.randf_range(14.0, 24.0)))
	start = start.rotated(up, deg_to_rad(side * _rng.randf_range(12.0, 22.0))).normalized()
	var drift := (-right * side).rotated(fwd, deg_to_rad(_rng.randf_range(-25.0, 25.0)))
	_comet_axis = start.cross(drift).normalized()
	_comet_start = start
	_comet_rate = deg_to_rad(_rng.randf_range(0.45, 0.75))
	_comet_life = _rng.randf_range(45.0, 60.0)
	_comet_age = 0.0


func _send_constellations() -> void:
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
					stars.append(Vector3(p.x, p.y, _rng.randf_range(0.75, 1.15)))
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
