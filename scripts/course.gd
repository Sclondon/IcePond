class_name Course
extends Node3D
## Slalom gates and floating rings (Blender models: tools/build_props.py course.glb), placed the
## same in every game (seeded), standing along each planetoid's surface normal.
##
## Gates: pairs of poles with little pennants rippling in the vertex shader (shaders/flag.gdshader),
## set out in winding lines of six. Passing between a gate's poles lights its pennants gold with a
## chime that climbs along the line; a gate skipped stays unlit. Every gate of a line in order is a
## clean run: a burst of sparkles over the line, a run of chimes and the judges near by react.
## No timer. A line starts over a few seconds after its last gate (or 10 s with no next gate).
##
## Rings: hoops floating at jump height in lines and arcs (low ones a single axel clears, high ones
## need the double or triple; more over the ridges' ramps and where launch stars land). Any
## penguin going through pops one (puppets too, so everyone sees it); the player's pops chime,
## rising as it chains them (within 2.5 s of each other). Each comes back after 20 s.

signal scored(kind: String)

const COURSE := preload("res://models/props/course.glb")
const FLAG := preload("res://shaders/flag.gdshader")
const GATE_WIDTH := 2.4
const GATE_GAP := 5.5              # metres between gates along a line
const RING_R := 0.78               # through the hole: this near the ring's middle
const RING_BACK := 20.0
## Slalom lines: [body, theta, phi, heading]. Rings: [body, theta, phi, heading, count, spacing, level
## (0 low: single axel; 1 high: double; 2 higher: triple), arc (radians of turn along the line)].
const LINES := [[0, 0.30, 1.2, 0.3], [0, 0.95, -2.6, 2.0], [0, 1.6, 0.2, 4.2], [1, 1.57, 0.0, 1.57]]
const RINGS := [[0, 0.22, -0.9, 1.0, 4, 3.6, 0, 0.0], [0, 0.55, 2.0, 3.0, 5, 3.2, 0, 0.6],
	[0, 1.15, -0.2, 5.0, 3, 4.0, 1, 0.0], [0, 2.1, 2.6, 0.5, 4, 3.5, 0, -0.5], [1, 0.8, 2.0, 0.0, 6, 3.0, 0, 0.0],
	[1, 2.3, -1.0, 2.0, 3, 3.5, 2, 0.0], [2, 1.57, 0.8, 1.0, 4, 3.5, 1, 0.4], [3, 1.0, -2.0, 0.0, 4, 3.5, 0, 0.5]]

var player: Skater
var skaters: Array = []
var obstacles: Array = []
## Where CPU penguins might go to try them: [{at, body}] (a gate's middle, the ground under a ring).
var spots: Array = []

var _pole: Mesh
var _flag: Mesh
var _hoop: Mesh
var _course_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D
var _lines: Array = []             # {gates: [{at, along, side, mats, lit}], next, clean, quiet}
var _rings: Array = []             # {node, at, along, up, wait, last: {skater: side}}
var _chain := 0
var _chain_time := 0.0
var _chime: Array[AudioStreamPlayer] = []
var _chime_next := 0
var _prev := {}                    # skater -> last body point


func _ready() -> void:
	var src := COURSE.instantiate()
	_pole = (src.find_child("gate_pole", true, false) as MeshInstance3D).mesh
	_flag = (src.find_child("gate_flag", true, false) as MeshInstance3D).mesh
	_hoop = (src.find_child("hoop", true, false) as MeshInstance3D).mesh
	src.free()
	_course_mat = StandardMaterial3D.new()
	_course_mat.vertex_color_use_as_albedo = true
	_course_mat.roughness = 0.5
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.vertex_color_use_as_albedo = true
	_ring_mat.metallic = 0.5
	_ring_mat.roughness = 0.3
	_ring_mat.emission_enabled = true
	_ring_mat.emission = Color(1.0, 0.8, 0.35)
	_ring_mat.emission_energy_multiplier = 0.35
	for l in LINES:
		_make_line(l[0], l[1], l[2], l[3])
	var apex := _apexes()
	for r in RINGS:
		_make_rings(r, apex)
	# one over the far side of each of the ridges' ramps, for the flight off its lip
	for rp in Worlds.RAMPS:
		_make_rings([2, rp[0], rp[1], rp[2], 1, 1.0, 0, 0.0], [2.0, 2.0, 2.0], 3.0)
	var stream := _bell()
	for i in 6:
		var a := AudioStreamPlayer.new()
		a.stream = stream
		a.volume_db = -8.0
		add_child(a)
		_chime.append(a)


## How high the middle of the body gets in a single, double and triple axel (from the clips).
func _apexes() -> Array:
	var out := []
	for j in ["axel", "axel2", "axel3"]:
		var air := SkaterAnim.length(player.model, j + "_air") if player != null else 0.6
		var top := player.jump_apex(air) if player != null else 1.0
		out.append(top * 0.85 + 0.45)
	return out


## A point and its frame on a body, from where a line starts: walked `metres` along a great circle
## that leaves (theta, phi) heading `heading` (radians from east toward north), bending by `bend`
## radians over each metre.
func _walk(b: int, theta: float, phi: float, heading: float, metres: float, bend := 0.0) -> Array:
	var r := Worlds.radius(b)
	var d := Planet.dir_of(theta, phi)
	var east := Vector3.UP.cross(d)
	if east.length() < 0.001:
		east = Vector3.RIGHT
	east = east.normalized()
	var north := d.cross(east)
	var t := (east * cos(heading) + north * sin(heading)).normalized()
	var step := 0.25
	var walked := 0.0
	while walked < metres:
		var s := minf(step, metres - walked)
		var nd := (d * cos(s / r) + t * sin(s / r)).normalized()
		t = (t - nd * t.dot(nd)).normalized()
		t = t.rotated(nd, bend * s)
		d = nd
		walked += s
	return [d, t]


func _ground(b: int, d: Vector3) -> float:
	var c := Worlds.centre(b)
	var r := Worlds.radius(b)
	var q := PhysicsRayQueryParameters3D.create(c + d * (r + 6.0), c + d * (r - 3.0))
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return ((hit["position"] as Vector3) - c).length() if not hit.is_empty() else r


func _clear(b: int, p: Vector3, room: float) -> bool:
	if Worlds.edge(b, p) < room:
		return false
	for o in obstacles:
		if (o["at"] as Vector3).distance_to(p) < 2.2:
			return false
	return true


func _make_line(b: int, theta: float, phi: float, heading: float) -> void:
	var gates := []
	var c := Worlds.centre(b)
	for i in 6:
		var w := _walk(b, theta, phi, heading, i * GATE_GAP)
		var d: Vector3 = w[0]
		var t: Vector3 = w[1]
		var side := t.cross(d).normalized()
		# weave: each gate a little to one side, then the other
		var off := (1.6 if i % 2 == 0 else -1.6) / Worlds.radius(b)
		d = (d + side * off).normalized()
		var at := c + d * _ground(b, d)
		if not _clear(b, at, 1.6):
			continue
		var mats := []
		for k: int in [-1, 1]:
			var foot_d := (d + side * (k * GATE_WIDTH * 0.5 / Worlds.radius(b))).normalized()
			var foot := c + foot_d * _ground(b, foot_d)
			var basis := Basis(side, d, side.cross(d)).orthonormalized()
			var pole := MeshInstance3D.new()
			pole.mesh = _pole
			pole.material_override = _course_mat
			pole.visibility_range_end = 32.0
			add_child(pole)
			pole.global_transform = Transform3D(basis, foot)
			var flag := MeshInstance3D.new()
			flag.mesh = _flag
			var m := ShaderMaterial.new()
			m.shader = FLAG
			m.set_shader_parameter(&"colour", Color(0.86, 0.16, 0.18) if i % 2 == 0 else Color(0.2, 0.45, 0.92))
			flag.material_override = m
			flag.visibility_range_end = 32.0
			flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(flag)
			# the pennant streams out away from the gate's middle, near the pole's top
			var fb := Basis(side * k, d, (side * k).cross(d)).orthonormalized()
			flag.global_transform = Transform3D(fb, foot + d * 1.18 + side * k * 0.03)
			mats.append(m)
		gates.append({"at": at, "along": t, "side": side, "up": d, "mats": mats, "lit": false, "body": b})
		spots.append({"at": at, "body": b})
	if gates.size() >= 3:
		_lines.append({"gates": gates, "next": 0, "clean": true, "quiet": 0.0})


func _make_rings(r: Array, apex: Array, ahead := 0.0) -> void:
	var b: int = r[0]
	var c := Worlds.centre(b)
	for i in int(r[4]):
		var w := _walk(b, r[1], r[2], r[3], ahead + i * float(r[5]), float(r[7]) / maxf(float(r[5]) * float(r[4]), 1.0))
		var d: Vector3 = w[0]
		var t: Vector3 = w[1]
		var foot := c + d * _ground(b, d)
		if not _clear(b, foot, 1.0):
			continue
		var h: float = apex[clampi(int(r[6]), 0, 2)]
		var at := foot + d * h
		var mi := MeshInstance3D.new()
		mi.mesh = _hoop
		mi.material_override = _ring_mat
		mi.visibility_range_end = 36.0
		add_child(mi)
		var x := d.cross(t).normalized()
		mi.global_transform = Transform3D(Basis(x, d, -t).orthonormalized(), at)
		_rings.append({"node": mi, "at": at, "along": t, "up": d, "wait": 0.0, "body": b})
		if i == 0:
			spots.append({"at": foot, "body": b})


func _physics_process(delta: float) -> void:
	_chain_time -= delta
	if _chain_time <= 0.0:
		_chain = 0
	for s in skaters:
		var sk := s as Skater
		if sk == null or not sk.visible or sk.mode == Skater.Mode.LAUNCH:
			_prev.erase(s)
			continue
		var q := sk.global_position + sk.up * 0.5
		var was: Variant = _prev.get(sk)
		_prev[sk] = q
		if was == null:
			continue
		var p0: Vector3 = was
		if p0.distance_to(q) > 2.0:
			continue
		for ring in _rings:
			if ring["wait"] > 0.0 or ring["body"] != sk.body:
				continue
			var at: Vector3 = ring["at"]
			if at.distance_to(q) > 2.0:
				continue
			var t: Vector3 = ring["along"]
			var a := (p0 - at).dot(t)
			var bb := (q - at).dot(t)
			if (a < 0.0) == (bb < 0.0):
				continue
			var cross := p0.lerp(q, a / (a - bb))
			if cross.distance_to(at) < RING_R:
				_pop(ring, sk)
		if sk == player:
			_gates(p0, q, sk)
	for ring in _rings:
		if ring["wait"] > 0.0:
			ring["wait"] -= delta
			var mi: MeshInstance3D = ring["node"]
			if ring["wait"] <= 0.0:
				mi.visible = true
				mi.scale = Vector3.ONE * 0.05
		else:
			var mi: MeshInstance3D = ring["node"]
			if mi.scale.x < 1.0:
				mi.scale = Vector3.ONE * minf(mi.scale.x + delta * 2.5, 1.0)
	for line in _lines:
		if line["next"] > 0:
			line["quiet"] += delta
			var done: bool = line["next"] >= (line["gates"] as Array).size()
			if line["quiet"] > (4.0 if done else 10.0):
				_reset(line)


func _pop(ring: Dictionary, by: Skater) -> void:
	ring["wait"] = RING_BACK
	(ring["node"] as MeshInstance3D).visible = false
	SpinFx.sparkles(self, ring["at"], ring["up"])
	if by == player:
		_chain += 1
		_chain_time = 2.5
		_ding(minf(_chain - 1, 9) * 2.0)
		scored.emit("ring")


func _gates(p0: Vector3, q: Vector3, sk: Skater) -> void:
	for line in _lines:
		var gates: Array = line["gates"]
		for i in gates.size():
			var g: Dictionary = gates[i]
			if g["lit"] or g["body"] != sk.body:
				continue
			var at: Vector3 = g["at"]
			if at.distance_to(q) > 3.0:
				continue
			var t: Vector3 = g["along"]
			var a := (p0 - at).dot(t)
			var b := (q - at).dot(t)
			if (a < 0.0) == (b < 0.0):
				continue
			var cross := p0.lerp(q, a / (a - b))
			if absf((cross - at).dot(g["side"])) > GATE_WIDTH * 0.5:
				continue
			# through: earlier gates not passed are missed and stay dark
			if i != line["next"]:
				line["clean"] = false
			g["lit"] = true
			for m in g["mats"]:
				(m as ShaderMaterial).set_shader_parameter(&"lit", 1.0)
			line["next"] = i + 1
			line["quiet"] = 0.0
			_ding(i * 2.0)
			scored.emit("gate")
			if i == gates.size() - 1 and line["clean"]:
				_celebrate(line)


func _celebrate(line: Dictionary) -> void:
	for g in line["gates"]:
		SpinFx.sparkles(self, (g["at"] as Vector3) + (g["up"] as Vector3) * 1.2, g["up"])
	for k in 4:
		get_tree().create_timer(0.12 * k).timeout.connect(_ding.bind(12.0 + [0.0, 4.0, 7.0, 12.0][k]))
	scored.emit("slalom")


func _reset(line: Dictionary) -> void:
	line["next"] = 0
	line["clean"] = true
	line["quiet"] = 0.0
	for g in line["gates"]:
		g["lit"] = false
		for m in g["mats"]:
			(m as ShaderMaterial).set_shader_parameter(&"lit", 0.0)


## A chime `semis` semitones over the base note.
func _ding(semis: float) -> void:
	var a := _chime[_chime_next]
	_chime_next = (_chime_next + 1) % _chime.size()
	a.pitch_scale = pow(2.0, semis / 12.0)
	a.play()


## A small bell, made once: a few partials of a struck bell dying away (no sound files needed).
static func _bell() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.7)
	var data := PackedByteArray()
	data.resize(n * 2)
	var f := 880.0
	for i in n:
		var t := float(i) / rate
		var v := sin(TAU * f * t) * exp(-t * 5.0) + 0.45 * sin(TAU * f * 2.76 * t) * exp(-t * 9.0) \
			+ 0.25 * sin(TAU * f * 5.4 * t) * exp(-t * 14.0)
		v *= minf(t / 0.003, 1.0) * 0.45
		data.encode_s16(i * 2, clampi(int(v * 32767.0), -32767, 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w
