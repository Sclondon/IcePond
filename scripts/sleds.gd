class_name Sleds
extends Node3D
## Big wooden sleds (see CLAUDE.md, "Decision: sleds"). Each seats three penguins one behind the
## other; jump onto one to sit (the Blender clip `sled_sit`). The first one on drives (seat 0, at
## the front): the stick pushes along and steers, jump hops the sled, spin spins it round, belly
## bails out (Skater._sled_drive). Passengers ride on their seats; jump or belly bails out.
## An empty sled waits a while, then drifts back to its spot.
##
## Online: each game owns its own penguins, so a sled is wherever its driver is. Here, a sled with
## a driver (this game's penguin or a puppet) is placed under it; this game's passengers are put
## on their seats; puppet passengers come where their own game put them. A rider's sled and seat
## travel in its state (Skater.net_state).

const SLED := preload("res://models/props/sled.glb")
## Seats along the sled from its middle (m, forward +): the driver at the front.
const SEATS := [0.55, -0.1, -0.75]
const BOARD_RANGE := 1.0              # how near a seat a penguin must land to sit on it (m)
const WAIT := 5.0                     # an empty sled waits this long, then drifts home
const HOME_SPEED := 1.2
## Where the sleds stand: [body, direction from its centre, facing hint].
const SPOTS := [
	[0, Vector3(0.22, 1.0, 0.12), Vector3(0, 0, -1)],
	[0, Vector3(-0.35, 0.85, 0.5), Vector3(1, 0, 0)],
	[0, Vector3(0.8, 0.2, -0.6), Vector3(0, 1, 0)],
	[1, Vector3(0, 1, 0.4), Vector3(1, 0, 0)],
	[2, Vector3(0.3, 1, -0.2), Vector3(0, 0, 1)],
]

var skaters: Array = []               # every penguin (arena.skaters)
var _sleds: Array = []                # {node, body, at, up, fwd, vel, home, home_fwd, idle, riders}


func _ready() -> void:
	Skater.sleds = self
	for spot: Array in SPOTS:
		var b: int = spot[0]
		var d: Vector3 = (spot[1] as Vector3).normalized()
		var at := _ground(b, d)
		var up := d
		var hint: Vector3 = spot[2]
		var f := (hint - up * hint.dot(up)).normalized()
		var n: Node3D = SLED.instantiate()
		add_child(n)
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).visibility_range_end = 45.0
		var s := {"node": n, "body": b, "at": at, "up": up, "fwd": f, "vel": Vector3.ZERO, "home": at,
			"home_fwd": f, "idle": 0.0, "riders": [null, null, null], "free_t": 0.0}
		_sleds.append(s)
		_place(s, 0.0)


func _exit_tree() -> void:
	if Skater.sleds == self:
		Skater.sleds = null


## A penguin just landed, or pressed jump right by a sled: if a free seat is in reach, it sits
## there. The first on drives.
func try_board(s: Skater, reach := BOARD_RANGE) -> bool:
	if s.sled >= 0 or s.off_sled > 0.0:
		return false
	for i in _sleds.size():
		var sl: Dictionary = _sleds[i]
		if sl["body"] != s.body:
			continue
		var riders: Array = sl["riders"]
		var best := -1
		var gap := reach
		for k in SEATS.size():
			if riders[k] != null:
				continue
			var d := (s.position - _seat_at(sl, k)).length()
			if d < gap:
				gap = d
				best = k
		if best < 0:
			continue
		if riders[0] == null:
			best = 0                       # nobody drives yet: the first on does
		if best == 0:
			s.fwd = sl["fwd"]
			s.vel = sl["vel"]
			s.position = _seat_at(sl, 0) + (sl["up"] as Vector3) * Skater.SEAT_LIFT
		s.board(i, best)
		riders[best] = s
		return true
	return false


## Where a seat is on the ground (the deck's lift not in it).
func _seat_at(sl: Dictionary, k: int) -> Vector3:
	return (sl["at"] as Vector3) + (sl["fwd"] as Vector3) * float(SEATS[k])


## One step, after every penguin's.
func step(delta: float) -> void:
	for i in _sleds.size():
		var sl: Dictionary = _sleds[i]
		var riders: Array = [null, null, null]
		for sk: Skater in skaters:
			if sk.mode == Skater.Mode.SLED and sk.sled == i and sk.seat >= 0 and sk.seat < 3 and riders[sk.seat] == null:
				riders[sk.seat] = sk
		# nobody driving for a moment: this game's front passenger moves up and drives
		if riders[0] == null:
			sl["free_t"] += delta
			if sl["free_t"] > 0.4:
				for k in [1, 2]:
					var p: Skater = riders[k]
					if p != null and not p.puppet:
						p.seat = 0
						riders[k] = null
						riders[0] = p
						break
		else:
			sl["free_t"] = 0.0
		sl["riders"] = riders
		var d: Skater = riders[0]
		var angle := 0.0
		if d != null:
			# under its driver
			angle = d.sled_angle
			var f := d.fwd.rotated(d.up, angle)
			sl["body"] = d.body
			sl["up"] = d.up
			sl["fwd"] = d.fwd
			sl["vel"] = d.vel
			sl["at"] = d.position - d.up * Skater.SEAT_LIFT - f * float(SEATS[0])
			sl["idle"] = 0.0
		else:
			_coast(sl, delta, riders.any(func(r): return r != null))
		_place(sl, angle)
		var up: Vector3 = sl["up"]
		var spun := (sl["fwd"] as Vector3).rotated(up, angle)
		for k in [1, 2]:
			var p: Skater = riders[k]
			if p != null and not p.puppet:
				p.sit_at((sl["at"] as Vector3) + spun * float(SEATS[k]) + up * Skater.SEAT_LIFT, sl["fwd"], up, sl["vel"], angle, sl["body"])


## No driver: it slides on and slows; empty, it waits, then drifts back to its spot.
func _coast(sl: Dictionary, delta: float, ridden: bool) -> void:
	var b: int = sl["body"]
	var up: Vector3 = sl["up"]
	var v: Vector3 = sl["vel"]
	v = v.move_toward(Vector3.ZERO, 1.0 * delta)
	if not ridden:
		sl["idle"] += delta
		var to: Vector3 = (sl["home"] as Vector3) - (sl["at"] as Vector3)
		if sl["idle"] > WAIT and b == Worlds.nearest(sl["home"]):
			to -= up * to.dot(up)
			if to.length() > 0.3:
				v = v.move_toward(to.normalized() * HOME_SPEED, 2.0 * delta)
				var f: Vector3 = sl["fwd"]
				sl["fwd"] = f.slerp(to.normalized(), 1.0 - exp(-1.5 * delta)).normalized()
			else:
				v = Vector3.ZERO
				var f: Vector3 = sl["fwd"]
				sl["fwd"] = f.slerp(sl["home_fwd"], 1.0 - exp(-1.0 * delta)).normalized()
	var p: Vector3 = (sl["at"] as Vector3) + v * delta
	var c := Worlds.centre(b)
	var new_up := (p - c).normalized()
	var carry := Quaternion(up, new_up) if up.dot(new_up) < 0.9999999 else Quaternion.IDENTITY
	var f2: Vector3 = carry * (sl["fwd"] as Vector3)
	v = carry * v
	sl["up"] = new_up
	sl["fwd"] = (f2 - new_up * f2.dot(new_up)).normalized()
	sl["vel"] = v - new_up * v.dot(new_up)
	sl["at"] = _ground(b, new_up)


func _place(sl: Dictionary, angle: float) -> void:
	var up: Vector3 = sl["up"]
	var f := (sl["fwd"] as Vector3).rotated(up, angle)
	var r := f.cross(up).normalized()
	(sl["node"] as Node3D).global_transform = Transform3D(Basis(r, up, -f), sl["at"])


## The ground under a direction from a body's centre (a ray toward the centre, as the penguins do).
func _ground(b: int, d: Vector3) -> Vector3:
	var c := Worlds.centre(b)
	var r := Worlds.radius(b)
	if is_inside_tree():
		var q := PhysicsRayQueryParameters3D.create(c + d * (r + 6.0), c + d * (r - 3.0))
		q.collision_mask = 1
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			return hit["position"]
	return c + d * r


## A free seat's spot on the nearest sled with one on a penguin's body within `within` m, or INF.
func free_seat_near(s: Skater, within: float) -> Vector3:
	var best := Vector3.INF
	var gap := within
	for sl: Dictionary in _sleds:
		if sl["body"] != s.body:
			continue
		var riders: Array = sl["riders"]
		for k in SEATS.size():
			if riders[k] == null:
				var at := _seat_at(sl, k)
				var d := at.distance_to(s.position)
				if d < gap:
					gap = d
					best = at
	return best
