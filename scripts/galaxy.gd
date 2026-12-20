class_name Galaxy
extends Node3D
## The planetoids round the home planet (Worlds.BODIES 1..), each drawn and given collision from the
## Blender build (tools/build_planetoids.py), plus the launch stars that fly penguins between them
## (see CLAUDE.md, "Decision: the galaxy").
##
## Each planetoid's ice is the home planet's ice shader (one program) with its own material: its
## centre, and its own trails target (IceTrails, smaller). Far off, each is drawn from its low
## twin (`visibility_range`), its props not at all.
##
## Launch stars: every planetoid has one back home and one on to the next; home has one to each.
## A star sits on the side of its planet facing where it goes. Skating onto one (any penguin this
## game runs: the player or its CPU penguins) launches it; puppets fly by their states.

const PLANETOIDS := preload("res://models/planets/planetoids.glb")
const COURSE := preload("res://models/props/course.glb")
## Near this (m, camera to planetoid centre + its radius) the full model; beyond, its low twin.
const NEAR := 40.0
## [from body, to body] for every launch star.
const LINKS := [[0, 1], [0, 2], [0, 3], [1, 0], [1, 2], [2, 0], [2, 3], [3, 0], [3, 1]]
const PAD_REACH := 1.0                # skate this near a star's middle and off you go

## Set by the scene before it's added.
var ice_material: ShaderMaterial
var snow_material: ShaderMaterial
var skaters: Array = []
## Which skaters this game moves (it launches only those): the player and its CPU penguins.
var local: Callable
var obstacles: Array = []

## Every launch star: {at (world), body, to, to_body, land (world), node}.
var pads: Array = []
var _pad_mat: StandardMaterial3D
var _t := 0.0


func _ready() -> void:
	var src := PLANETOIDS.instantiate()
	var meshes := {}
	for c in src.find_children("*", "MeshInstance3D", true, false):
		meshes[String(c.name)] = (c as MeshInstance3D).mesh
	src.free()
	var bed := StandardMaterial3D.new()
	bed.vertex_color_use_as_albedo = true
	bed.roughness = 0.9
	for b in range(1, Worlds.BODIES.size()):
		var name: String = Worlds.BODIES[b]["name"]
		var r := Worlds.radius(b)
		var root := Node3D.new()
		root.name = name.capitalize()
		root.position = Worlds.centre(b)
		add_child(root)
		var trails := IceTrails.new()
		trails.size_px = 512 if Worlds.low_mem else 1024
		trails.centre = Worlds.centre(b)
		trails.radius = r
		add_child(trails)
		while Worlds.trails.size() <= b:
			Worlds.trails.append(null)
		Worlds.trails[b] = trails
		var ice: ShaderMaterial = ice_material.duplicate()
		ice.set_shader_parameter(&"centre", Worlds.centre(b))
		ice.set_shader_parameter(&"scratches", trails.get_texture())
		for part in ["ice", "bed", "snow"]:
			if not meshes.has(name + "_" + part):
				continue
			var mat: Material = ice if part == "ice" else (bed if part == "bed" else snow_material)
			for low in [false, true]:
				var mi := MeshInstance3D.new()
				mi.mesh = meshes[name + "_" + part + ("_low" if low else "")]
				mi.material_override = mat
				if low:
					mi.visibility_range_begin = NEAR + r
				else:
					mi.visibility_range_end = NEAR + r
				if part == "ice":
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(mi)
			if part != "bed":
				var body := StaticBody3D.new()
				var shape := CollisionShape3D.new()
				shape.shape = (meshes[name + "_" + part] as Mesh).create_trimesh_shape()
				body.add_child(shape)
				root.add_child(body)
	_make_pads()


func _make_pads() -> void:
	var src := COURSE.instantiate()
	var star: Mesh = (src.find_child("star_pad", true, false) as MeshInstance3D).mesh
	src.free()
	_pad_mat = StandardMaterial3D.new()
	_pad_mat.vertex_color_use_as_albedo = true
	_pad_mat.emission_enabled = true
	_pad_mat.emission = Color(1.0, 0.75, 0.25)
	_pad_mat.emission_energy_multiplier = 0.5
	_pad_mat.roughness = 0.35
	_pad_mat.metallic = 0.4
	for l in LINKS:
		var from: int = l[0]
		var to: int = l[1]
		var at := _pad_spot(from, to, 0)
		# lands a few metres along from the star back the other way (not straight onto it)
		var land := _pad_spot(to, from, 1)
		var mi := MeshInstance3D.new()
		mi.mesh = star
		mi.material_override = _pad_mat
		mi.visibility_range_end = 45.0
		add_child(mi)
		var up := (at - Worlds.centre(from)).normalized()
		var side := up.cross(Vector3(0.3, 0.2, 1.0)).normalized()
		mi.global_transform = Transform3D(Basis(side, up, side.cross(up)).orthonormalized(), at + up * 0.02)
		pads.append({"at": at, "body": from, "to": land, "to_body": to, "node": mi, "up": up})


## Where on body `from` the star toward body `to` sits (on the side facing it), nudged off snow and
## away from trees; `landing` 1: a spot 4 m to one side of it, where a flight from `to` comes down.
func _pad_spot(from: int, to: int, landing: int) -> Vector3:
	var c := Worlds.centre(from)
	var r := Worlds.radius(from)
	var d := (Worlds.centre(to) - c).normalized()
	var side := d.cross(Vector3(0.1, 1.0, 0.2)).normalized()
	if landing == 1:
		d = (d + side * (4.0 / r)).normalized()
	# the home planet: off the snow and clear of trees
	for _try in 40:
		var p := c + d * r
		var clear := Worlds.edge(from, p) > 1.5
		for o in obstacles:
			if (o["at"] as Vector3).distance_to(p) < 2.5:
				clear = false
		if clear:
			break
		d = (d + side * (1.2 / r)).normalized()
	return c + d * _ground(from, d)


func _ground(b: int, d: Vector3) -> float:
	var c := Worlds.centre(b)
	var r := Worlds.radius(b)
	var q := PhysicsRayQueryParameters3D.create(c + d * (r + 6.0), c + d * (r - 3.0))
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return ((hit["position"] as Vector3) - c).length() if not hit.is_empty() else r


func _physics_process(delta: float) -> void:
	_t += delta
	# the stars turn slowly and glow in and out
	_pad_mat.emission_energy_multiplier = 0.45 + 0.25 * sin(_t * 3.0)
	for p in pads:
		var mi: MeshInstance3D = p["node"]
		mi.global_basis = Basis(p["up"], delta * 0.8) * mi.global_basis
	for s in skaters:
		var sk := s as Skater
		if sk == null or sk.puppet or sk.mode == Skater.Mode.LAUNCH or not sk.grounded() or not sk.wants_launch:
			continue
		if local.is_valid() and not local.call(sk):
			continue
		for p in pads:
			if p["body"] != sk.body:
				continue
			var d := sk.global_position - (p["at"] as Vector3)
			if d.length() < PAD_REACH + 0.3:
				sk.launch(p["at"], p["to"], p["to_body"])
				break


## The star nearest a skater on its own body (for the CPU penguins), or {}.
func pad_near(s: Skater, within: float) -> Dictionary:
	var best := {}
	var gap := within
	for p in pads:
		if p["body"] != s.body:
			continue
		var d := s.global_position.distance_to(p["at"])
		if d < gap:
			gap = d
			best = p
	return best
