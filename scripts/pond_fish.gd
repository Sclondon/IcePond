class_name PondFish
## Real pond fish frozen into the ice (the user, 2026-12-19: "Same with the fish we have assets for that"):
## yellow perch, cutthroat trout, a northern pike, a walleye, a common carp and two koi, each GameCommon's own
## creature as Gulp baked it (godot/<kind>/files/creatures/<kind>/baked: its game model and its painted picture),
## copied into models/fish/ (see models/fish/SOURCES.txt). They are frozen still, so none of the creatures' swimming
## shaders is used: the baked mesh's picture coordinates (CUSTOM0) are moved to its UVs once at load, and every fish
## is drawn with Godot's standard material reading its picture (one shader program for all of them).
##
## PondFish.populate(parent): call once; adds a "Fish" node under parent (the planet's centre is the origin).

const DIR := "res://models/fish/"
## The fish, each: kind (mesh), picture, where on the pond's flat map (metres of arc from the pole: x, z), how far
## under the ice's top (m), heading (radians), nose up/down and roll (radians, frozen as they were), size.
const FISH := [
	["yellow_perch", "yellow_perch", 2.6, 2.2, 0.32, 0.4, 0.05, 0.10, 1.6],
	["yellow_perch", "yellow_perch", 3.1, 2.8, 0.38, 0.5, -0.04, -0.08, 1.6],
	["yellow_perch", "yellow_perch", 2.2, 3.1, 0.35, 0.3, 0.02, 0.15, 1.6],
	["yellow_perch", "yellow_perch", -7.5, -3.0, 0.45, 2.6, 0.08, -0.2, 1.6],
	["cutthroat_trout", "cutthroat_trout", -3.0, 5.5, 0.40, -0.6, 0.06, 0.12, 1.6],
	["cutthroat_trout", "cutthroat_trout", 7.5, -4.5, 0.50, 2.2, -0.05, -0.1, 1.6],
	["northern_pike", "northern_pike", -6.0, 1.5, 0.65, 1.1, 0.0, 0.05, 1.25],
	["walleye", "walleye", 5.0, 6.0, 0.60, -2.4, 0.04, -0.12, 1.4],
	["carp", "carp_common", 9.0, 1.0, 0.70, 0.9, -0.06, 0.2, 1.4],
	["carp", "carp_kohaku", -2.0, -7.0, 0.45, -1.3, 0.05, -0.15, 1.4],
	["carp", "carp_gold", 0.5, -2.5, 0.40, 2.9, 0.03, 0.1, 1.4],
]

static var _meshes := {}
static var _materials := {}


static func populate(parent: Node3D) -> void:
	var group := Node3D.new()
	group.name = "Fish"
	parent.add_child(group)
	for f: Array in FISH:
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d" % [f[1], group.get_child_count()]
		mi.mesh = _mesh(f[0])
		mi.material_override = _material(f[1])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.transform = _place(f[2], f[3], f[4], f[5], f[6], f[7], f[8])
		group.add_child(mi)


## Where a fish sits: the flat-map point (x, z) wrapped onto the planet `depth` under the ice, its long axis
## along `heading` in the ice's plane there, tipped by `pitch` and `roll`.
static func _place(x: float, z: float, depth: float, heading: float, pitch: float, roll: float, size: float) -> Transform3D:
	var theta := Vector2(x, z).length() / Planet.R_ICE
	var phi := atan2(z, x)
	var up := Vector3(sin(theta) * cos(phi), cos(theta), sin(theta) * sin(phi))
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
