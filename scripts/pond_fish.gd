class_name PondFish
## Real pond fish frozen into the ice (the user, 2026-12-19: "Same with the fish we have assets for that"):
## yellow perch, cutthroat trout, a northern pike, a walleye, a common carp and two koi, each GameCommon's own
## creature as Gulp baked it (godot/<kind>/files/creatures/<kind>/baked: its game model and its painted picture),
## copied into models/fish/ (see models/fish/SOURCES.txt). They are frozen still, so none of the creatures' swimming
## shaders is used: the baked mesh's picture coordinates (CUSTOM0) are moved to its UVs once at load, and every fish
## is drawn with Godot's standard material reading its picture (one shader program for all of them).
##
## PondFish.populate(parent): call once; adds a "Fish" node under parent (the planet's centre is the origin).
## Since the planet became ice all over (2026-12-19) they are scattered across it in small groups, seeded so
## every game has them in the same places, each in the open ice (4.5 m or more from an island, where the bed
## is deepest) and not drawn beyond `draw_range` metres from the camera.

const DIR := "res://models/fish/"
## The kinds: mesh, picture, size, how many groups of them, how many in a group (at most).
const KINDS := [
	["yellow_perch", "yellow_perch", 1.6, 5, 4],
	["cutthroat_trout", "cutthroat_trout", 1.6, 4, 2],
	["northern_pike", "northern_pike", 1.25, 3, 1],
	["walleye", "walleye", 1.4, 3, 2],
	["carp", "carp_common", 1.4, 2, 2],
	["carp", "carp_kohaku", 1.4, 2, 1],
	["carp", "carp_gold", 1.4, 2, 1],
]

static var _meshes := {}
static var _materials := {}


static func populate(parent: Node3D, draw_range := 20.0) -> void:
	var group := Node3D.new()
	group.name = "Fish"
	parent.add_child(group)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var start := Vector3(0.1, 1.0, 0.25).normalized()
	for k: Array in KINDS:
		for g in k[3]:
			var c := Vector3.ZERO
			for _try in 200:
				c = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
				if c.length() < 0.2 or c.length() > 1.0:
					continue
				c = c.normalized()
				# the first groups of each kind near the start, so there is something to see straight away
				if g == 0 and c.angle_to(start) * Planet.R_ICE > 12.0:
					continue
				if Planet.inside_pond(c * Planet.R_ICE) > 4.5:
					break
			var heading := rng.randf() * TAU
			for i in rng.randi_range(1, k[4]):
				var at := (c + _jitter(rng, c) * (0.9 / Planet.R_ICE) * i).normalized()
				var mi := MeshInstance3D.new()
				mi.name = "%s_%d" % [k[1], group.get_child_count()]
				mi.mesh = _mesh(k[0])
				mi.material_override = _material(k[1])
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_end = draw_range
				mi.transform = _place(at, rng.randf_range(0.3, 0.55), heading + rng.randf_range(-0.35, 0.35),
					rng.randf_range(-0.07, 0.07), rng.randf_range(-0.2, 0.2), k[2])
				group.add_child(mi)


static func _jitter(rng: RandomNumberGenerator, up: Vector3) -> Vector3:
	var v := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
	return (v - up * v.dot(up)).normalized()


## Where a fish sits: at the direction `up` from the centre, `depth` under the ice, its long axis along
## `heading` in the ice's plane there, tipped by `pitch` and `roll`.
static func _place(up: Vector3, depth: float, heading: float, pitch: float, roll: float, size: float) -> Transform3D:
	var any := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var east := any.cross(up).normalized()
	var north := up.cross(east)
	var ahead := (east * cos(heading) + north * sin(heading)).normalized()
	var side := up.cross(ahead)
	# the models lie along their own z, back up +y
	var basis := Basis(side, up, ahead)
	basis = basis * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)
	return Transform3D(basis.scaled_local(Vector3.ONE * size), up * (Planet.R_ICE - depth))


## The baked game model with its picture coordinates moved from CUSTOM0 to UV.
static func _mesh(kind: String) -> ArrayMesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var baked: Mesh = load(DIR + kind + ".res")
	var out := ArrayMesh.new()
	for s in baked.get_surface_count():
		var arrays := baked.surface_get_arrays(s)
		var c0: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var per := c0.size() / maxi(verts.size(), 1)
		var uv := PackedVector2Array()
		uv.resize(verts.size())
		for i in verts.size():
			uv[i] = Vector2(c0[i * per], c0[i * per + 1])
		arrays[Mesh.ARRAY_TEX_UV] = uv
		for c in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
			arrays[c] = null                 # (float customs need format flags; the motion labels aren't used)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_meshes[kind] = out
	return out


static func _material(paint: String) -> StandardMaterial3D:
	if _materials.has(paint):
		return _materials[paint]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(DIR + paint + "_paint.png")
	m.roughness = 0.45
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_materials[paint] = m
	return m
