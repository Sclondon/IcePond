class_name Judges
extends Node3D
## Panels of judges: penguins standing on snow by the ice who turn to watch the player and, when it
## lands a trick near enough and in view, each hold up a score card (a number 1-10, nothing else).
## The card is a Blender model (tools/build_props.py), a big square panel held overhead in both
## flippers; raising it is the Blender clip `card_show`. Higher for triples, clean landings and tricks in quick succession,
## low for falls. Local to each game: online, every player's own judges react to that player.

signal card(score: int)             # a judge held up a card for the player

const CARD := preload("res://models/props/score_card.glb")
const NUMBERS := preload("res://textures/props/card_numbers.png")
const CARD_GRIP := 0.08             # how far up the panel's sides the flipper tips hold it (m)
## Where the panels are: [body, which snow island (Planet.ISLANDS, or the body's own), which way
## round from the island's middle the panel stands (radians)].
const PANELS := [[0, 8, 0.4], [0, 10, 2.2], [0, 13, 4.1], [0, 11, 5.3], [3, 1, 0.5], [3, 3, 2.0]]
const PER_PANEL := 2
## How far the player can be for a panel to watch it and score its tricks (m).
const RANGE := 15.0
const BASE := {"axel": 5, "axel2": 7, "axel3": 9, "spin_attack": 6, "slalom": 8}

var player: Skater
## Penguins bump off the judges (added here as soft obstacles).
var obstacles: Array = []

var _judges: Array = []              # {skater, card, material, panel, wait, score}
var _recent: Array = []              # times of the player's last tricks (for quick succession)
var _clock := 0.0


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	for pi in PANELS.size():
		var b: int = PANELS[pi][0]
		var list: Array = Planet.ISLANDS if b == 0 else Worlds.BODIES[b]["islands"]
		var isl: Array = list[PANELS[pi][1]]
		var rb := Worlds.radius(b)
		var c := Planet.dir_of(isl[0], isl[1])
		var side := c.cross(Vector3(0.3, 1.0, 0.2)).normalized().rotated(c, PANELS[pi][2])
		var reach := (float(isl[2]) - 1.0) / rb
		var spot := (c * cos(reach) + side * sin(reach)).normalized()
		var across := spot.cross(side).normalized()
		for j in PER_PANEL:
			var s := Skater.new()
			s.name = "Judge%d_%d" % [pi, j]
			s.look = Skater.random_look(rng.randi())
			s.cloth_number = 200 + pi * 4 + j
			add_child(s)
			var at := Worlds.centre(b) + (spot + across * (j - (PER_PANEL - 1) * 0.5) * 0.8 / rb).normalized() * rb
			s.place(at, side, b)
			obstacles.append({"at": s.global_position, "radius": 0.3, "soft": true})
			var card: Node3D = CARD.instantiate()
			s.add_child(card)
			card.top_level = true          # placed each frame: overhead, its lower edge between the flipper tips
			card.visible = false
			var mat := StandardMaterial3D.new()
			mat.albedo_texture = NUMBERS
			mat.vertex_color_use_as_albedo = true
			mat.roughness = 0.7
			for mi in card.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).material_override = mat
			_judges.append({"skater": s, "card": card, "material": mat, "panel": pi, "wait": -1.0, "score": 0, "rng": rng.randi()})


## Hooked to the player's `trick` signal.
func on_trick(name: String, clean: bool) -> void:
	if player == null:
		return
	_recent = _recent.filter(func(t): return _clock - t < 4.0)
	var quick := _recent.size()
	_recent.append(_clock)
	var base := 0
	if name == "fall":
		base = 2
	elif BASE.has(name):
		base = BASE[name] + (1 if clean else -1) + mini(quick, 2)
	else:
		return
	for j in _judges:
		var s: Skater = j["skater"]
		if not _sees(s):
			continue
		var r := randi_range(-1, 1) if name != "fall" else randi_range(-1, 0)
		j["score"] = clampi(base + r, 1, 10)
		j["wait"] = randf_range(0.35, 0.8)     # each takes its own moment to make up its mind


## In range and in front of it (it turns to watch, so mostly yes once the player is near).
func _sees(s: Skater) -> bool:
	var d := player.global_position - s.global_position
	if d.length() > RANGE or d.dot(s.up) < -3.0:
		return false
	var flat := (d - s.up * d.dot(s.up)).normalized()
	return flat.dot(s.fwd) > 0.2


func _physics_process(delta: float) -> void:
	_clock += delta
	var none := {}
	for j in _judges:
		var s: Skater = j["skater"]
		if player != null:
			var d := player.global_position - s.global_position
			if d.length() < RANGE * 1.3 and s.mode == Skater.Mode.SKATE:
				s.face_toward(d, delta)
		if j["wait"] >= 0.0:
			j["wait"] -= delta
			if j["wait"] < 0.0 and s.mode == Skater.Mode.SKATE:
				_set_number(j, j["score"])
				s.show_card()
				card.emit(j["score"])
		(j["card"] as Node3D).visible = s.mode == Skater.Mode.CARD
		s.drive(delta, Vector3.ZERO, none, none)
		_hold_card(j)


## Places the panel on the judge's pose of this tick (after it has been animated).
func _hold_card(j: Dictionary) -> void:
	var card: Node3D = j["card"]
	if card.visible:
		var s: Skater = j["skater"]
		# the panel overhead in both flippers (the user: "should just be square panels they hold over
		# their head with both hands"): its lower edge between the two flipper tips, which grip it a
		# little up its sides, upright, its face out the way the judge faces
		var tips: Array = s.flipper_tips()
		var mid: Vector3 = (tips[0] + tips[1]) * 0.5
		var face := (s.fwd - s.up * s.fwd.dot(s.up)).normalized()
		var foot := mid - s.up * CARD_GRIP
		# held up in front of the head, never through it: its plane clear of the head's front
		var r := s.head_radius()
		var head := s.head_top() - s.up * r
		var ahead := (head - foot).dot(face) + r + 0.04
		if ahead > 0.0:
			foot += face * ahead
		card.global_transform = Transform3D(Basis(s.up.cross(face), s.up, face), foot)


## Shows number n (1-10) on the card: its face's UVs moved to that cell of the numbers texture.
func _set_number(j: Dictionary, n: int) -> void:
	var cell := clampi(n, 1, 10) - 1
	(j["material"] as StandardMaterial3D).uv1_offset = Vector3((cell % 4) / 4.0, (cell / 4) / 3.0, 0.0)
