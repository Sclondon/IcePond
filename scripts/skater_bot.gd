class_name SkaterBot
extends RefCounted
## A CPU penguin's head: picks somewhere to go (mostly about the pond, now and then out across the
## snow and back), steers round trees and other penguins, and now and then does a move: an axel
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
var _pace := 1.0


func _init(s: Skater, seed_value: int) -> void:
	skater = s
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
	var to_t := _target.normalized() - up * _target.normalized().dot(up)
	if to_t.length() < 2.5 / Planet.R_ICE or _target_time <= 0.0:
		_pick_target()
		to_t = _target.normalized() - up * _target.normalized().dot(up)
	var want := to_t.normalized() if to_t.length() > 0.0001 else s.travel()
	want = (want + _avoid() * 1.6).normalized() * _pace
	if s.walking:
		want *= 0.8

	# moves, only on the ice and only skating along
	_move_wait -= delta
	if _hold != "":
		held[_hold] = true
		_hold_time -= delta
		if _hold_time <= 0.0:
			_hold = ""
	if _back_time > 0.0:
		_back_time -= delta
		if _back_time <= 0.0 and s.mode == Skater.Mode.SKATE and s.backward and not s.walking:
			pressed["turn"] = true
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
			var c := _rng.randf()
			_chain_goal = 2 if c < 0.2 else (1 if c < 0.5 else 0)
		elif roll < 0.6 and not s.backward and spd > 2.0:
			pressed["turn"] = true
			_back_time = _rng.randf_range(2.0, 5.0)
		elif roll < 0.8 and spd < 4.0:
			pressed["spin"] = true
			_hold = "spin"
			_hold_time = _rng.randf_range(1.2, 3.0)
		elif spd > 3.0:
			pressed["stop"] = true
	return [want, pressed, held]


## Somewhere new: mostly a spot on the pond, sometimes just out on the snow.
func _pick_target() -> void:
	var phi := _rng.randf_range(-PI, PI)
	var edge := Planet.pond_angle(phi)
	var theta: float
	if _rng.randf() < 0.2:
		theta = edge + _rng.randf_range(2.0, 6.0) / Planet.R_ICE
		_target_time = 14.0
	else:
		theta = _rng.randf() * (edge - 4.0 / Planet.R_ICE)       # more towards the middle
		_target_time = _rng.randf_range(6.0, 12.0)
	_target = Vector3(sin(theta) * cos(phi), cos(theta), sin(theta) * sin(phi)) * Planet.R_ICE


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
	return Planet.inside_pond(p) > 1.5 and _avoid().length() < 0.2
