class_name IceCrystals
extends Node3D
## Clusters of ice crystals standing about the planet, on the ice and on the snow (Blender-built:
## tools/build_props.py). A penguin's spin attack (or a spin) right by one shatters it: the cluster
## goes, its shards fly out and fall back toward the planet's centre, bouncing and sliding on the
## ground, sparkles burst, and if it was the player's a hit-pause. It grows back after a while.
## Penguins bump off a standing cluster (never knocked over by one). Every game places them the
## same (seeded), and smashes them by what every penguin it sees does (puppets too).

signal smashed(at: Vector3, by: Skater)

const MODEL := preload("res://models/props/crystals.glb")
## How many on each body: the home planet, and the snowy planetoid's gardens of them.
const PER_BODY := {0: 26, 3: 14}
const RADIUS := [0.45, 0.32, 0.5]       # crystal_a, b, c: how far round its foot it stands (m)
const REACH := 0.95                     # a spinning penguin's middle this near a cluster's edge breaks it
const REGROW := 25.0                    # seconds until it grows back
const SHARDS := 14

## Every penguin that can break them (the arena's list).
var skaters: Array = []
## The player's: only its smashes pause the game.
var player: Skater
## The obstacle list penguins bump against: each cluster adds itself, switched off while broken.
var obstacles: Array = []

var _meshes := {}                       # name -> Mesh
var _material: StandardMaterial3D
var _crystals: Array = []               # {node, at, up, radius, obstacle, wait}
var _shards: Array = []                 # {node, vel, spin, life}
var _pause := 0.0


func _ready() -> void:
	var scene := MODEL.instantiate()
	for c in scene.find_children("*", "MeshInstance3D", true, false):
		_meshes[String(c.name)] = (c as MeshInstance3D).mesh
	scene.free()
	# the ice's look, opaque (the user: "the crystals dont properly sort": see-through ones drew in the
	# wrong order against each other and the ice): the colour in the vertex colours, deep at the foot
	# to pale at the tips, a bright rim at glancing angles and a glow from inside fake the translucency,
	# and being opaque they sort exactly and cost less on phones
	_material = StandardMaterial3D.new()
	_material.vertex_color_use_as_albedo = true
	_material.roughness = 0.08
	_material.metallic_specular = 0.9
	_material.rim_enabled = true
	_material.rim = 1.0
	_material.rim_tint = 0.1
	_material.emission_enabled = true
	_material.emission = Color(0.18, 0.42, 0.7)
	_material.emission_energy_multiplier = 0.55
	_place()


## Seeded spots round the whole planet, on ice and snow alike, clear of trees and the start.
func _place() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var start := Vector3(0.1, 1.0, 0.25).normalized()
	for b in PER_BODY:
		var want: int = PER_BODY[b]
		var made := 0
		var tries := 0
		var r := Worlds.radius(b)
		var c0 := Worlds.centre(b)
		while made < want and tries < 2000:
			tries += 1
			var d := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
			if b == 0 and d.dot(start) > cos(4.0 / r):
				continue
			# the snowy planetoid: mostly on and round its snow islands
			if b == 3 and Worlds.edge(b, c0 + d * r) > 2.0 and rng.randf() < 0.7:
				continue
			var p := c0 + d * r
			var clear := true
			for o in obstacles:
				if (o["at"] as Vector3).distance_to(p) < 2.6:
					clear = false
					break
			for c in _crystals:
				if (c["at"] as Vector3).distance_to(p) < 3.5:
					clear = false
					break
			if not clear:
				continue
			var v := _crystals.size() % 3
			_add(b, d, v, rng.randf() * TAU, rng.randf_range(1.2, 1.7))
			made += 1


func _add(b: int, d: Vector3, v: int, turn: float, size: float) -> void:
	var r := _ground(b, d)
	var at := Worlds.centre(b) + d * (r - 0.04)
	var mi := MeshInstance3D.new()
	mi.mesh = _meshes["crystal_" + "abc"[v]]
	mi.material_override = _material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 30.0
	add_child(mi)
	var side := d.cross(Vector3(0.2, 0.9, 0.3)).normalized().rotated(d, turn)
	mi.global_transform = Transform3D(Basis(side, d, side.cross(d)).orthonormalized().scaled(Vector3.ONE * size), at)
	var ob := {"at": at, "radius": RADIUS[v] * size, "soft": true, "off": false}
	obstacles.append(ob)
	_crystals.append({"node": mi, "at": at, "up": d, "body": b, "radius": RADIUS[v] * size, "obstacle": ob, "wait": 0.0, "size": size})


## The ground's distance from body b's centre in direction d (snow islands stand above the ice).
func _ground(b: int, d: Vector3) -> float:
	var c := Worlds.centre(b)
	var r := Worlds.radius(b)
	var q := PhysicsRayQueryParameters3D.create(c + d * (r + 6.0), c + d * (r - 3.0))
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return ((hit["position"] as Vector3) - c).length() if not hit.is_empty() else r


func _physics_process(delta: float) -> void:
	for c in _crystals:
		if c["wait"] > 0.0:
			c["wait"] -= delta
			var mi: MeshInstance3D = c["node"]
			if c["wait"] <= 0.0:
				c["wait"] = 0.0
				(c["obstacle"] as Dictionary)["off"] = false
				mi.visible = true
				mi.scale = Vector3.ONE * 0.05
			continue
		var mi: MeshInstance3D = c["node"]
		if mi.scale.x < c["size"]:
			# growing back over half a second
			mi.scale = Vector3.ONE * minf(mi.scale.x + delta * 2.0 * c["size"], c["size"])
		for s in skaters:
			var sk := s as Skater
			if sk == null or not sk.visible or not _spinning(sk):
				continue
			var d := sk.global_position - (c["at"] as Vector3)
			if absf(d.dot(c["up"])) > 2.0:
				continue
			d -= (c["up"] as Vector3) * d.dot(c["up"])
			if d.length() < c["radius"] + REACH:
				_smash(c, sk)
				break
	_fly(delta)


func _spinning(s: Skater) -> bool:
	return s.mode == Skater.Mode.SPIN_ATTACK or s.mode == Skater.Mode.SPIN


func _smash(c: Dictionary, by: Skater) -> void:
	var mi: MeshInstance3D = c["node"]
	mi.visible = false
	c["wait"] = REGROW
	(c["obstacle"] as Dictionary)["off"] = true
	var at: Vector3 = c["at"]
	var up: Vector3 = c["up"]
	var away := (at - by.global_position)
	away = (away - up * away.dot(up)).normalized() if away.length() > 0.01 else Vector3.ZERO
	for i in SHARDS:
		var sh := MeshInstance3D.new()
		sh.mesh = _meshes["shard_%d" % (i % 3)]
		sh.material_override = _material
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sh)
		var p: Vector3 = at + up * randf_range(0.15, 0.8) * c["size"]
		sh.global_transform = Transform3D(Basis(Quaternion(Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5).normalized(), randf() * TAU)), p)
		var out := Vector3(randfn(0, 1), 0, randfn(0, 1))
		out = (out - up * out.dot(up)).normalized()
		var v := out * randf_range(1.5, 4.0) + away * 2.0 + up * randf_range(2.0, 5.0) + by.vel * 0.4
		var spin := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * 12.0
		_shards.append({"node": sh, "body": c["body"], "vel": v, "spin": spin, "life": randf_range(1.6, 2.4)})
	SpinFx.sparkles(self, at + up * 0.5, up)
	smashed.emit(at, by)



## Shards fly, fall toward the planet's centre, bounce and slide on the ground, then shrink away.
func _fly(delta: float) -> void:
	for i in range(_shards.size() - 1, -1, -1):
		var s: Dictionary = _shards[i]
		var n: MeshInstance3D = s["node"]
		var p := n.global_position
		var b: int = s["body"]
		var c := Worlds.centre(b)
		var up := (p - c).normalized()
		var v: Vector3 = s["vel"]
		v -= up * Planet.GRAVITY * delta
		p += v * delta
		var r := Worlds.radius(b) + 0.02
		if Worlds.edge(b, p) < 0.0:
			r += 0.3
		if (p - c).length() < r:
			p = c + (p - c).normalized() * r
			var into := v.dot(up)
			if into < 0.0:
				v -= up * into * 1.35                # bounce a little
			v = v.move_toward(Vector3.ZERO, 6.0 * delta)
			s["spin"] = (s["spin"] as Vector3) * 0.9
		s["vel"] = v
		s["life"] -= delta
		var bas := n.global_basis
		var w: Vector3 = s["spin"]
		if w.length() > 0.01:
			bas = Basis(w.normalized(), w.length() * delta) * bas
		var shrink := clampf(s["life"] / 0.4, 0.0, 1.0)
		n.global_transform = Transform3D(bas.orthonormalized().scaled(Vector3.ONE * maxf(shrink, 0.01)), p)
		if s["life"] <= 0.0:
			n.queue_free()
			_shards.remove_at(i)
