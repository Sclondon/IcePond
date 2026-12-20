class_name DecoratedTree
extends Node3D
## A snowy spruce for the clearing, dressed for Christmas (the user, 2026-12-19: "The decoration need to be
## properly on the trees should look better not just simple low poly ... (we have a tree generator)").
##
## - Needles: GameCommon's `PineTree` (scripts/pine_tree.gd): tiers of drooping needle fronds, cut-out cards,
##   one shared needle shader.
## - Snow: thick rounded caps lying on each tier and drooping over the boughs, and a round mound at the foot,
##   modelled in Blender (tools/build_trees.py -> models/trees/snow_<a|b|c>.glb) to fit this tree's own fronds:
##   tools/export_tree_fronds.gd writes the fronds of every variant to models/trees/pine_fronds.json, which the
##   Blender script reads. Change a setting in `pine_for` -> run both again. Drawn with the ground's snow shader.
## - Dressing: GameCommon's Christmas lights in swags from bough tip to bough tip round each tier, ornaments
##   hanging from the tips of the boughs (the fronds' own points), a star on the leader.
##
## Origin at the trunk's foot; the mound and trunk go 0.3 m into the snow below it, so the parent can stand it on
## uneven snow. Builds itself when it enters the tree; call rebuild() after changing a setting.

const KEYS := ["a", "b", "c"]
const NOISE := preload("res://textures/ice/noise.png")
const SNOW_SHADER := preload("res://shaders/snow.gdshader")
## Height (m), whorls (tiers) and branches to a tier of each variant.
const SHAPES := [
	{"height": 4.5, "whorls": 6, "branches": 9},
	{"height": 6.0, "whorls": 7, "branches": 10},
	{"height": 7.5, "whorls": 8, "branches": 11},
]
## The round of snow at the foot that a skater bumps into, per variant (metres; main.gd's obstacles).
const MOUND_RADIUS := [0.9, 1.15, 1.4]

## Which tree: 0 small (4.5 m, six tiers), 1 middle (6 m, seven), 2 tall (7.5 m, eight).
@export_range(0, 2) var variant := 0
## Turns the tree about its trunk and deals its ornaments and bulbs: the same seed, the same tree.
@export var tree_seed := 1
## The cheaper twin (fewer cards to a bough, plainer caps and mound, low ornaments and bulbs, fewer of them): for
## far trees and phones.
@export var low := false
## Lights, ornaments and star. Off: a plain snowy tree.
@export var decorated := true
## How big ornaments are against real ones (a glass ball is 6 cm at 1). 4 makes 24 cm baubles, which read from the
## skating camera 8 to 15 m away. 1 to 6 is sensible.
@export_range(0.5, 10.0, 0.1, "or_greater") var ornament_size := 4.0
## How big the light string is against a real one (bulbs and gaps grow with it). 2.2 gives 11 cm bulbs.
@export_range(0.5, 10.0, 0.1, "or_greater") var bulb_size := 2.2
## How many ornaments at most.
@export_range(0, 60) var ornament_count := 22
## Full-detail bulbs and ornaments, for close-ups only. Off (the default) they use their low models.
@export var fine_decorations := false
## The usual gap between bulbs, in real metres before bulb_size (0.45 at size 2.2: about 1 m).
@export_range(0.05, 2.0, 0.01, "or_greater") var bulb_gap := 0.45

static var _needles: ShaderMaterial
static var _snow: ShaderMaterial

var model: Node3D


## The PineTree for a variant (the low twin: the same tiers, fewer and plainer cards). Shared by
## tools/export_tree_fronds.gd, so the snow caps fit.
static func pine_for(which: int, cheap: bool) -> PineTree:
	var s: Dictionary = SHAPES[clampi(which, 0, 2)]
	var p := PineTree.new()
	p.height = s["height"]
	p.whorls = s["whorls"]
	p.branches = s["branches"] if not cheap else s["branches"] - 2
	p.trunk_radius = 0.1 + 0.025 * which
	p.crown_base = 0.12
	p.spread = 0.58
	p.droop = 0.55
	p.lift = 0.12
	p.taper = 1.0
	p.fullness = 0.7
	p.sprigs = 3 if not cheap else 1
	p.wildness = 0.22
	p.lean = 0.0
	p.inner = 0.85
	p.needles_inner = Color(0.10, 0.27, 0.16)
	p.needles_outer = Color(0.18, 0.45, 0.24)
	p.tips = Color(0.40, 0.62, 0.32)
	p.bark = Color(0.40, 0.25, 0.15)
	p.snow = 0.25
	p.snow_colour = Color(0.92, 0.95, 1.0)
	p.needle_scale = 1.8                                   # chunky stylised needles that read from the camera
	p.seed = 11 + which * 17
	p.material = _needle_material()
	if cheap:
		p._steps = 3
	return p


static func _needle_material() -> ShaderMaterial:
	if _needles == null:
		_needles = PineTree.needle_material()
		_needles.set_shader_parameter(&"sway", 0.01)    # the caps don't move: the boughs under them barely do
	return _needles


static func _snow_material() -> ShaderMaterial:
	if _snow == null:
		_snow = ShaderMaterial.new()
		_snow.shader = SNOW_SHADER                        # the ground's own program: nothing new to compile
		_snow.set_shader_parameter(&"noise_tex", NOISE)
		_snow.set_shader_parameter(&"noise_scale", 0.09)
	return _snow


func _ready() -> void:
	rebuild()


## The tree's height in metres (trunk foot to the tip, star not counted).
func height() -> float:
	return float(SHAPES[clampi(variant, 0, 2)]["height"])


func rebuild() -> void:
	for child in get_children():
		child.free()
	var which := clampi(variant, 0, 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(tree_seed)
	model = Node3D.new()
	model.name = "Tree"
	model.rotation.y = rng.randf() * TAU
	add_child(model)
	var pine := pine_for(which, low)
	var needles := pine.instance()
	needles.name = "Needles"
	model.add_child(needles)
	var snow := (load("res://models/trees/snow_%s.glb" % KEYS[which]) as PackedScene).instantiate()
	snow.name = "Snow"
	model.add_child(snow)
	for mesh in snow.find_children("*", "MeshInstance3D", true, false):
		var m := mesh as MeshInstance3D
		m.visible = String(m.name).contains("_low") == low     # (Blender numbers the names: caps_low_001)
		m.material_override = _snow_material()
	if decorated:
		_decorate(pine.fronds(), rng)


func _decorate(fronds: Array[Dictionary], rng: RandomNumberGenerator) -> void:
	# the fronds by tier, lowest first, each tier's in order round the trunk
	var tiers := {}
	var leader_tip := Vector3.ZERO
	for f in fronds:
		if f["leader"]:
			leader_tip = f["tip"]
			continue
		var key := snappedf(f["up_tree"], 0.001)
		if not tiers.has(key):
			tiers[key] = []
		tiers[key].append(f)
	var keys := tiers.keys()
	keys.sort()
	for k in keys:
		(tiers[k] as Array).sort_custom(func(a, b): return _azimuth(a) < _azimuth(b))

	# --- the lights: a swag from bough tip to bough tip round each tier, top first, then down to the next
	var hooks := PackedVector3Array()
	var last_angle := rng.randf() * TAU
	for i in range(keys.size() - 1, -1, -1):
		var row: Array = tiers[keys[i]]
		var start := 0
		var best := INF
		for k in row.size():
			var d := absf(wrapf(_azimuth(row[k]) - (last_angle + 0.6), -PI, PI))
			if d < best:
				best = d
				start = k
		var step := 3 if low else 2
		for k in range(0, row.size(), step):
			var f: Dictionary = row[(start + k) % row.size()]
			hooks.append(_along(f, 0.97) + Vector3(0, 0.04, 0))     # on the green tips, past the snow
		last_angle = _azimuth(row[(start + row.size() - 1) % row.size()])
	var lights := ChristmasLights.new()
	lights.name = "Lights"
	lights.kind = ChristmasLights.Kind.C9
	lights.low_detail = low or not fine_decorations
	lights.size = bulb_size
	lights.spacing = bulb_gap
	lights.bulb_size = 1.7
	lights.wire_thickness = 0.0          # (the wire is a pixel wide from the skating camera and costs ~6k triangles)
	lights.wire_twist = 4.0
	lights.palette = ChristmasLights.Palette.CLASSIC
	lights.seed = tree_seed
	lights.set("lights", 0)              # no real OmniLights: the glowing bulbs and halos are enough
	lights.pattern = ChristmasLights.Pattern.TWINKLE
	model.add_child(lights)
	lights.hang(ChristmasLights.swags(hooks, 0.12, 6))

	# --- ornaments, hanging from just under the bough tips (the boughs' own points), not on the top tier
	var places: Array = []
	for i in keys.size() - 1:
		for f: Dictionary in tiers[keys[i]]:
			var out: Vector3 = f["out"]
			out = Vector3(out.x, 0, out.z).normalized()
			places.append({"position": _along(f, 0.86) - Vector3(0, 0.06, 0), "out": out})
	_shuffle(places, rng)
	var want := mini(ornament_count if not low else ornament_count / 2, int(places.size() * 0.6))
	places.resize(want)
	var set := OrnamentSet.new()
	set.name = "Ornaments"
	set.size = ornament_size
	set.low_detail = low or not fine_decorations
	set.sway = 2.0
	model.add_child(set)
	set.decorate(places, {"palette": OrnamentSet.Palette.CLASSIC, "seed": tree_seed, "scale": Vector2(0.9, 1.25),
		"thread": Vector2(0.01, 0.025)})
	set.top(OrnamentSet.Kind.STAR_TOPPER, leader_tip + Vector3(0, 0.02, 0), {"scale": 1.5})


## A point `s` of the way along a frond (0 at the trunk, 1 its tip).
static func _along(f: Dictionary, s: float) -> Vector3:
	var line: Array = f["line"]
	var x := s * (line.size() - 1)
	var k := mini(int(x), line.size() - 2)
	return (line[k] as Vector3).lerp(line[k + 1], x - k)


static func _azimuth(f: Dictionary) -> float:
	var out: Vector3 = f["out"]
	return atan2(out.z, out.x)


static func _shuffle(list: Array, rng: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = list[i]
		list[i] = list[j]
		list[j] = tmp
