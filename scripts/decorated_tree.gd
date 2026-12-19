class_name DecoratedTree
extends Node3D
## A snowy evergreen for the clearing, dressed for Christmas: a Blender-built tree
## (tools/build_trees.py -> models/trees/tree_<a|b|c>.glb) with GameCommon's Christmas lights
## draped from bough tip to bough tip, GameCommon ornaments hanging under the tips, a star on
## top and a red ribbon swagged under two tiers. Origin at the trunk's foot; the trunk goes 0.3 m
## into the snow below it, so the parent can stand it on uneven snow.
##
## Builds itself when it enters the tree; call rebuild() after changing a setting.

const KEYS := ["a", "b", "c"]
const DATA_PATH := "res://models/trees/trees.json"

## Which tree: 0 small (4.5 m, five tiers), 1 middle (6 m, six tiers), 2 tall (7.5 m, seven tiers).
@export_range(0, 2) var variant := 0
## Turns the tree about its trunk and deals its ornaments and bulbs: the same seed, the same tree.
@export var tree_seed := 1
## The low twin (about a third of the triangles), low ornaments and bulbs, and no ribbon: for far
## trees and phones.
@export var low := false
## Lights, ornaments, star and ribbon. Off: a plain snowy tree.
@export var decorated := true
## How big ornaments are against real ones (a glass ball is 6 cm at 1). 4 makes 24 cm baubles,
## which read from the skating camera 8 to 15 m away. 1 to 6 is sensible.
@export_range(0.5, 10.0, 0.1, "or_greater") var ornament_size := 4.0
## How big the light string is against a real one (bulbs, wire and gaps all grow with it). 2.2
## gives 11 cm bulbs about 65 cm apart.
@export_range(0.5, 10.0, 0.1, "or_greater") var bulb_size := 2.2
## How many ornaments at most (a share of the bough tips is used, never more than this).
@export_range(0, 60) var ornament_count := 22
## Full-detail bulbs, twisted wire and ornaments, for close-ups only. Off (the default) they use
## their low models (plainly angular only from a metre or two), which cuts a tree's decorations
## from about 30,000 triangles to about 4,000.
@export var fine_decorations := false
## The usual gap between bulbs, in real metres before bulb_size (0.45 at size 2.2: about 1 m).
@export_range(0.05, 2.0, 0.01, "or_greater") var bulb_gap := 0.45
## The wire between the bulbs. It costs about 6,000 triangles on the tall tree (GameCommon lays a wire
## point every 3 real cm) and is about a pixel wide from the skating camera, so it is off: the bulbs
## sit on the bough tips.
@export var light_wire := false

static var _data: Dictionary

var model: Node3D


func _ready() -> void:
	rebuild()


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	return _data


## The tree's height in metres (trunk foot to the tip, star not counted).
func height() -> float:
	return float(data()[KEYS[clampi(variant, 0, 2)]]["height"])


func rebuild() -> void:
	for child in get_children():
		child.free()
	var key: String = KEYS[clampi(variant, 0, 2)]
	model = (load("res://models/trees/tree_%s.glb" % key) as PackedScene).instantiate()
	model.name = "Tree"
	add_child(model)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(tree_seed)
	model.rotation.y = rng.randf() * TAU
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		var m := mesh as MeshInstance3D
		var n := String(m.name)
		if n.begins_with("ribbon"):
			m.visible = decorated and not low
		elif n.ends_with("_low"):
			m.visible = low
		else:
			m.visible = not low
	if decorated:
		_decorate(data()[key], rng)


func _decorate(info: Dictionary, rng: RandomNumberGenerator) -> void:
	var tiers: Array = info["tiers"]
	# --- the lights: a swag from tip to tip, round each tier and down to the next, top first
	var hooks := PackedVector3Array()
	var last_angle := rng.randf() * TAU
	for i in range(tiers.size() - 1, -1, -1):
		var tips: Array = tiers[i]["tips"]
		var points: Array[Vector3] = []
		for t: Array in tips:
			points.append(Vector3(t[0], t[1], t[2]))
		# start at the tip nearest where the last tier ended, a little further round
		var start := 0
		var best := INF
		for k in points.size():
			var a := atan2(points[k].z, points[k].x)
			var d := absf(wrapf(a - (last_angle + 0.6), -PI, PI))
			if d < best:
				best = d
				start = k
		var step := 3 if low else 2          # every other bough tip: fewer, longer swags
		for k in range(0, points.size(), step):
			hooks.append(points[(start + k) % points.size()] + Vector3(0, 0.02, 0))
		var end := points[(start + points.size() - 1) % points.size()]
		last_angle = atan2(end.z, end.x)
	var lights := ChristmasLights.new()
	lights.name = "Lights"
	lights.kind = ChristmasLights.Kind.C9
	lights.low_detail = low or not fine_decorations
	lights.size = bulb_size
	lights.spacing = bulb_gap
	lights.bulb_size = 1.7
	lights.wire_thickness = 0.0035 if light_wire else 0.0
	lights.wire_twist = 4.0
	lights.palette = ChristmasLights.Palette.CLASSIC
	lights.seed = tree_seed
	lights.set("lights", 0)          # no real OmniLights: the glowing bulbs and halos are enough
	lights.pattern = ChristmasLights.Pattern.TWINKLE
	model.add_child(lights)
	lights.hang(ChristmasLights.swags(hooks, 0.12, 6))

	# --- ornaments, hanging just under the bough tips (the light wire rests on the tips)
	var places: Array = []
	for i in tiers.size():
		if i == tiers.size() - 1:
			continue                    # the top tier is too small: the star has it
		for t: Array in tiers[i]["tips"]:
			var p := Vector3(t[0], t[1], t[2])
			var out := Vector3(p.x, 0, p.z).normalized()
			places.append({"position": p - out * 0.10 - Vector3(0, 0.08, 0), "out": out})
	_shuffle(places, rng)
	var want := mini(ornament_count if not low else ornament_count / 2, int(places.size() * 0.75))
	places.resize(want)
	var set := OrnamentSet.new()
	set.name = "Ornaments"
	set.size = ornament_size
	set.low_detail = low or not fine_decorations
	set.sway = 2.0
	model.add_child(set)
	set.decorate(places, {"palette": OrnamentSet.Palette.CLASSIC, "seed": tree_seed, "scale": Vector2(0.9, 1.25),
		"thread": Vector2(0.01, 0.025)})
	var top: Array = info["top"]
	set.top(OrnamentSet.Kind.STAR_TOPPER, Vector3(top[0], top[1], top[2]), {"scale": 1.5})


static func _shuffle(list: Array, rng: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = list[i]
		list[i] = list[j]
		list[j] = tmp
