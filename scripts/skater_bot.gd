class_name SkaterBot
extends RefCounted
## A CPU penguin's head: picks somewhere to go (anywhere round the planet's ice, now and then up onto a
## snow island and back), steers round trees and other penguins, and now and then does a move: an axel
## (sometimes chained to a double or triple), a turn-around to skate backward a while, a spin, a
## stop. It works the same Skater as the player, through the same stick and buttons.

var skater: Skater
## Every skater on the planet (itself included; skipped).
var others: Array = []

var _rng := RandomNumberGenerator.new()
var _target := Vector3.ZERO
var _target_time := 0.0
var _move_wait := 3.0
var _hold := ""                    # a button held down for a while (the spin)
var _hold_time := 0.0
var _chain_goal := 0               # how many more axels to chain off the landings
var _back_time := 0.0              # seconds left skating backward
var _belly_time := 0.0             # seconds left on its belly
var _sled_goal := false            # heading for a sled seat: hops on when there
var _ride_time := 0.0
var _pace := 1.0
var _watch_next := false           # once it gets to its snow island, it stands and watches
var _watching := 0.0               # seconds left watching the skaters from the snow
var _shuffle := 0.0                # seconds until it shuffles a step or two while watching
var _shuffle_to := Vector3.ZERO
## The scene's launch stars and course (CPU penguins sometimes go for them).
static var galaxy: Galaxy
static var course: Course


func _init(s: Skater, seed_value: int) -> void:
	skater = s
	s.wants_launch = false      # only flies when it chose a star (not by skating over one)
	_rng.seed = seed_value
	_pace = _rng.randf_range(0.75, 1.0)
	_move_wait = _rng.randf_range(2.0, 6.0)
	_pick_target()


## One step: returns [want, pressed, held] for Skater.drive.
func think(delta: float) -> Array:
	var s := skater
	var pressed := {}
	var held := {}
	_target_time -= delta
	var up := s.up
	if _watching > 0.0 or (_watch_next and s.walking and (_target - s.position).length() < 1.6):
		return _watch(delta)
	var c := Worlds.centre(s.body)
	var to_t := (_target - c).normalized() - up * (_target - c).normalized().dot(up)
	if to_t.length() < (0.3 if s.wants_launch or _sled_goal else 2.5) / Worlds.radius(s.body) or _target_time <= 0.0 or Worlds.nearest(_target) != s.body:
		_pick_target()
		to_t = (_target - c).normalized() - up * (_target - c).normalized().dot(up)
	var want := to_t.normalized() if to_t.length() > 0.0001 else s.travel()
	want = (want + _avoid() * 1.6).normalized() * _pace
	if s.walking:
		want *= 0.8

	# going for a sled: hop on when right by the seat; riding: off again after a while
	if _sled_goal and s.mode == Skater.Mode.SKATE and (_target - s.position).length() < 1.1:
		pressed["jump"] = true
		_sled_goal = false
	if s.mode == Skater.Mode.SLED:
		if _ride_time <= 0.0:
			_ride_time = _rng.randf_range(8.0, 20.0)
		_ride_time -= delta
		if _ride_time <= 0.0:
			pressed["belly"] = true
		elif s.seat == 0 and _rng.randf() < delta * 0.15:
			pressed["jump" if _rng.randf() < 0.6 else "spin"] = true
		return [want, pressed, held]
	_ride_time = 0.0
	# moves, only on the ice and only skating along
	_move_wait -= delta
	if _hold != "":
		held[_hold] = true
		_hold_time -= delta
		if _hold_time <= 0.0:
			_hold = ""
	if _belly_time > 0.0:
		_belly_time -= delta
		if _belly_time <= 0.0 and s.mode == Skater.Mode.BELLY:
			pressed["belly"] = true
	if _back_time > 0.0:
		_back_time -= delta
		if _back_time <= 0.0 and s.mode == Skater.Mode.SKATE and s.backward and not s.walking:
			pressed["spin"] = true    # a tap: spin attack, coming out turned round
	# chain the axels: press right as it lands
	if s.mode == Skater.Mode.LAND and _chain_goal > 0 and s.chain < 2:
		pressed["jump"] = true
		_chain_goal -= 1
	if _move_wait <= 0.0 and s.mode == Skater.Mode.SKATE and not s.walking and s.on_ice:
		_move_wait = _rng.randf_range(2.5, 7.0)
		var spd := s.speed()
		var roll := _rng.randf()
		if roll < 0.4 and spd > 3.0 and _clear_ahead(6.0):
			pressed["jump"] = true
			var ch := _rng.randf()
			_chain_goal = 2 if ch < 0.2 else (1 if ch < 0.5 else 0)
		elif roll < 0.6 and not s.backward and spd > 2.0:
			pressed["spin"] = true    # a tap: spin attack, coming out turned round
			_back_time = _rng.randf_range(2.0, 5.0)
		elif roll < 0.8 and spd < 4.0:
			pressed["spin"] = true
			_hold = "spin"
			_hold_time = _rng.randf_range(1.2, 3.0)
		elif roll < 0.9 and spd > 3.0 and not s.backward:
			pressed["belly"] = true    # a belly slide, up again after a while
			_belly_time = _rng.randf_range(1.5, 4.0)
		elif spd > 3.0:
			pressed["stop"] = true
	return [want, pressed, held]


## Somewhere new, anywhere round its planetoid: mostly open ice 6-20 m on from where it is (so over a
## few minutes it goes all the way round), sometimes up onto a snow island to watch, now and then
## through a slalom line or a line of rings, or onto a launch star off to another planetoid.
func _pick_target() -> void:
	var s := skater
	var c := Worlds.centre(s.body)
	var r := Worlds.radius(s.body)
	_watch_next = false
	s.wants_launch = false
	_sled_goal = false
	var roll := _rng.randf()
	# a star now and then: rarely off home, more often back from the others, so most stay round the player
	if roll < (0.04 if s.body == 0 else 0.1) and galaxy != null:
		var pad := galaxy.pad_near(s, 90.0)
		if not pad.is_empty():
			_target = pad["at"]
			s.wants_launch = true
			_target_time = 25.0
			return
	elif roll < 0.3 and roll >= 0.2 and Skater.sleds != null:
		var seat_at: Vector3 = Skater.sleds.free_seat_near(s, 30.0)
		if seat_at != Vector3.INF:
			_target = seat_at
			_sled_goal = true
			_target_time = 15.0
			return
	elif roll < 0.2 and course != null:
		var near := []
		for sp in course.spots:
			if sp["body"] == s.body and (sp["at"] as Vector3).distance_to(s.position) < 25.0:
				near.append(sp)
		if not near.is_empty():
			_target = near[_rng.randi() % near.size()]["at"]
			_target_time = 15.0
			return
	var here := (s.position - c).normalized()
	var has_snow: bool = s.body == 0 or (Worlds.BODIES[s.body] as Dictionary).has("islands")
	var snow := has_snow and _rng.randf() < 0.3
	for _try in 60:
		var side := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1))
		side = side - here * side.dot(here)
		if side.length() < 0.05:
			continue
		var arc := _rng.randf_range(6.0, 20.0) / r
		var d := (here * cos(arc) + side.normalized() * sin(arc)).normalized()
		var edge := Worlds.edge(s.body, c + d * r)
		if (snow and edge < -1.0) or (not snow and edge > 2.0):
			_target = c + d * r
			_target_time = 25.0 if snow else _rng.randf_range(6.0, 12.0)
			_watch_next = snow
			return
	_target = c + here * r
	_target_time = 1.0


## A spectator on the snow (the user: "some CPU penguins spend time on snow patches"): stands
## turned to the nearest skater going by, now and then waddles a step or two, then after a while
## goes back to the ice.
func _watch(delta: float) -> Array:
	var s := skater
	if _watching <= 0.0:
		_watch_next = false
		_watching = _rng.randf_range(10.0, 28.0)
		_shuffle = _rng.randf_range(2.0, 5.0)
		_shuffle_to = Vector3.ZERO
	_watching -= delta
	if _watching <= 0.0:
		_pick_target()
		_watch_next = false
		return [Vector3.ZERO, {}, {}]
	var want := Vector3.ZERO
	_shuffle -= delta
	if _shuffle_to != Vector3.ZERO:
		var to := _shuffle_to - s.position
		to -= s.up * to.dot(s.up)
		if to.length() < 0.3 or _shuffle < -2.0 or Worlds.edge(s.body, _shuffle_to) > -0.6:
			_shuffle_to = Vector3.ZERO
			_shuffle = _rng.randf_range(3.0, 7.0)
		else:
			want = to.normalized() * 0.4
	elif _shuffle <= 0.0:
		var side := s.fwd.rotated(s.up, _rng.randf_range(-PI, PI))
		_shuffle_to = s.position + side * _rng.randf_range(0.6, 1.6)
	else:
		# watch whoever is skating nearest
		var best: Skater = null
		var best_d := 14.0
		for o in others:
			var other := o as Skater
			if other == s or other == null or other.walking:
				continue
			var d := other.position.distance_to(s.position)
			if d < best_d:
				best_d = d
				best = other
		if best != null:
			s.face_toward(best.position - s.position, delta)
	return [want, {}, {}]


## A push away from trees and other penguins near where it's heading.
func _avoid() -> Vector3:
	var s := skater
	var up := s.up
	var ahead := s.position + s.vel * 0.5
	var push := Vector3.ZERO
	for o in s.obstacles:
		push += _away(ahead, o["at"], o["radius"] + 0.6, 3.5, up)
	for other in others:
		if other != s:
			push += _away(ahead, (other as Skater).position, 0.9, 3.0, up) * 0.8
	return push


func _away(from: Vector3, at: Vector3, radius: float, reach: float, up: Vector3) -> Vector3:
	var d := from - at
	if absf(d.dot(up)) > 3.0:
		return Vector3.ZERO           # on the far side of the planet
	d -= up * d.dot(up)
	var dist := d.length()
	if dist < 0.001 or dist > radius + reach:
		return Vector3.ZERO
	var k := 1.0 - maxf(dist - radius, 0.0) / reach
	return d / dist * k * k


func _clear_ahead(dist: float) -> bool:
	var s := skater
	var p := s.position + s.vel.normalized() * dist
	return Worlds.edge(s.body, p) > 1.5 and _avoid().length() < 0.2
