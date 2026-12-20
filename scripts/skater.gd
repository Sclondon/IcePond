class_name Skater
extends Node3D
## The skating penguin on the planetoid (see CLAUDE.md, "Decision: skating on a planetoid").
##
## Up is always away from the planet's centre. The skater keeps its own facing (fwd) and
## velocity in the ground's tangent plane and carries both over the curve each step by the
## turn from the old up to the new one (parallel transport, no look_at). Its height comes
## from a ray to the ground's collision mesh, so banks and bumps lift it.
##
## On ice (bare feet, no skates): velocity is pulled towards the way the feet point (grip), so
## carving turns the speed instead of scrubbing it; pushes come in pulses with the stride clip;
## coasting loses a little. Turn-arounds, stops, jumps and spins play Blender clips whose root
## turns are read back as root motion. On snow it waddles: plain walking, no glide, and the
## jump is a hop. Jumps on ice are axels; jump again right on landing for a double, then a
## triple (the user's call, like Mario's triple jump).

signal fell

signal trick(name: String, clean: bool)

enum Mode { SKATE, TURN, STOP, TAKEOFF, AIR, LAND, SPIN_IN, SPIN, SPIN_OUT, FALL, SIT, GET_UP, SPIN_ATTACK, CARD, LAUNCH, BELLY_DIVE, BELLY, BELLY_UP, SLED }

@export_group("Speed")
## Top speed forward and backward on ice (m/s).
@export var top_forward := 9.0
@export var top_backward := 6.0
## How hard each push of the stride drives forward (m/s^2 at its peak).
@export var push := 5.5
## Losses while coasting on ice: steady (m/s^2) and with the square of speed.
@export var coast_drag := 0.22
@export var air_drag := 0.012
@export_group("Snow")
## Waddling speed on snow at half and full stick (m/s).
@export var walk_speed := 1.1
@export var run_speed := 2.0
## How fast it gets up to walking speed, and how fast speed from the ice dies on snow (m/s^2).
@export var walk_accel := 8.0
@export var snow_brake := 7.0
## How fast it turns to face where it walks (radians a second).
@export var walk_turn := 9.0
@export_group("Turning")
## How fast it turns at full stick, slow and at top speed (radians a second): wide carves fast.
@export var turn_slow := 2.6
@export var turn_fast := 1.25
## How quickly speed swings round to where the feet point on ice (per second).
@export var grip_ice := 9.0
## Share of speed a full carve costs each second at top speed.
@export var carve_cost := 0.05
## How far the body rolls into a carve, on top of the clip's own lean (degrees).
@export var extra_lean := 10.0
## Sideways pull of a turn (turn rate x speed, m/s^2) that gives the full carve lean.
@export var lean_pull := 7.0
## Speed (m/s) where it starts to tuck down while coasting; fully tucked near top speed.
@export var tuck_from := 5.0
## The stride, as Liquid Metal's (mercury_model.gd PUMP_RATE / HOLD_SLOW / HOLD_FAST): the clip's
## pump between pushes plays at `pump_slow` x its own speed when slow, up to `pump_fast` x at
## speed; each push's end (the leg out, gliding on the other) is held `hold_slow` s when slow, up
## to `hold_fast` s at speed. So: short quick shuffles getting going, a snap of a push and a long
## glide on one foot at speed. Turning hard it holds the push into the turn till it straightens.
@export var pump_slow := 1.0
@export var pump_fast := 2.2
@export var hold_slow := 0.04
@export var hold_fast := 0.8
## The run-up (Liquid Metal's effort): from a standstill the stride plays up to 1 + `dig_rate` times
## quicker, its holds shortened, each push `dig_push` stronger, and the clip blends to the run-up
## digs (stride_dig / back_dig); all fading out by `effort_until` of top speed.
@export var dig_rate := 2.0
@export var dig_push := 0.6
@export var effort_until := 0.7
## Cruising: above this share of top speed it stops pushing and glides (tucks), till it drops
## under `push_again`.
@export var cruise := 0.9
@export var push_again := 0.78
@export_group("Moves")
## Hockey stop deceleration (m/s^2) and the least speed it needs.
@export var stop_decel := 15.0
@export var stop_min_speed := 1.2
## A spin keeps going while the button is held, at least and at most this long (seconds).
@export var spin_min := 0.25
@export var spin_max := 6.0
## Hitting a tree faster than this (m/s, straight at it) knocks the skater over.
@export var fall_speed := 3.5
## Speed of a hop on snow off the ground (m/s): 4 is about a third of a metre high.
@export var hop_rise := 4.0
## On a sled: pushing along with the stick, gliding, steering, hopping (driver only).
@export var sled_push := 3.0
@export var sled_speed := 9.0
@export var sled_drag_ice := 0.3
@export var sled_drag_snow := 1.4
@export var sled_turn := 1.6
@export var sled_hop := 3.6
## The jump's arc (the user: "more natural and fluid with an apex"): rising, gravity x `rise_grav`; near
## the top (rise speed within `hang_speed`) x `hang_grav`, a slight hang; falling x `fall_grav`.
@export var rise_grav := 1.0
@export var hang_grav := 0.5
@export var hang_speed := 2.0
@export var fall_grav := 1.45
## Seconds around touching down in which a jump press chains the next axel (before and after).
@export var chain_early := 0.15
@export var chain_late := 0.22
## Steering in the air (m/s^2): how hard the stick bends the path of a jump on the ice. Weaker
## than skating, so it curves and nudges the landing but can't turn round on the spot.
@export var air_accel := 4.0
## The fastest the stick can push a jump along (m/s); a jump already going faster keeps its speed.
@export var air_speed := 4.5
## Steering during a turn-around (m/s^2): enough to carve out of it.
@export var turn_accel := 9.0
## Steering during spins and hockey stops (m/s^2): a drift of where it slides.
@export var spin_accel := 4.0
## How fast a turn-around plays against its clip (1.6: the 0.67 s clip takes about 0.4 s).
@export var turn_rate := 1.6
## The spin attack (holding spin): the little hop it makes (m/s up), how long before another (s).
@export var attack_hop := 2.8
@export var attack_cool := 0.6
## A held spin brakes to a stop this hard (m/s^2): quick but smooth.
@export var spin_brake := 7.0
## The belly slide (dive with the belly button; press it again or jump to pop up): a burst on the
## dive, then very little friction on ice, a little more on snow (tobogganing), steered slowly.
@export var belly_drag_ice := 0.22
@export var belly_drag_snow := 0.8
@export var belly_turn := 1.3
@export var belly_min := 0.35

const MODEL_LIFT := 0.700         # the feet's lowest point is this far below the model's origin
## Axel clip sets for single, double and triple.
const AXELS := ["axel", "axel2", "axel3"]
const STATE_OF := {Mode.SKATE: "", Mode.TURN: "", Mode.STOP: "", Mode.TAKEOFF: "", Mode.AIR: "",
	Mode.LAND: "", Mode.SPIN_IN: "spin_in", Mode.SPIN: "spin", Mode.SPIN_OUT: "spin_out",
	Mode.FALL: "fall", Mode.SIT: "fall", Mode.GET_UP: "get_up", Mode.SPIN_ATTACK: "spin_attack", Mode.CARD: "card_show",
	Mode.BELLY_DIVE: "belly_dive", Mode.BELLY: "belly", Mode.BELLY_UP: "belly_up", Mode.SLED: "sled"}

var up := Vector3.UP
var fwd := Vector3.FORWARD
var vel := Vector3.ZERO
var height := 0.0                  # above the ground
var rise := 0.0                    # speed away from the ground
var backward := false
var mode := Mode.SKATE
var steer := 0.0                   # -1..1, + to the left of travel
var stride := 0.0                  # 0..1, how much it's pushing
var on_ice := true
## Walking on snow (waddling) rather than sliding on ice.
var walking := false
## 0, 1, 2: the single, double or triple axel in a chain.
var chain := 0
## Feet indices for scratches are this plus 0 or 1 (each skater its own pair).
var scratch_id := 0
## Trees and anything else round to bump into: [{at: Vector3, radius: float}].
var obstacles: Array = []
## Set by the scene: called with (blade world position, strength) for scratches on the ice.
var scratch: Callable

var model: Node3D
var visual: Node3D
var tree: AnimationTree
var _skeleton: Skeleton3D
var _feet: Array[int] = []
var _clip := ""
var _jump := ""
var _mode_time := 0.0
var _mode_len := 0.0
var _mode_time_clip := 0.0          # time into the clip as played (the air clip runs at its own pace)
var _phase := 0.0
var _rate := 1.0                   # the stride clip's playback rate now (stride_rate)
var _cruising := false
const HOLD_WINDOW := Vector2(-0.03, 0.06)   # round each push's end: the stretch that is held
var _moving := 0.0
var _lean := 0.0
var _roll := 0.0
var _tuck := 0.0                   # 0 upright .. 1 tucked, by speed
var _long := 0.0                   # 0 short quick strides .. 1 long deep ones, by speed
var _turning := 0.0                # sideways pull of the turn (m/s^2: turn rate x speed), smoothed
var _last_trav := Vector3.ZERO
var _turn_goal := Vector3.ZERO
var _sprays: Array[CPUParticles3D] = []
var _spray_next := 0
var _stop_spray := 0.0
var _foot_rest := 0.137            # the foot bones' height over the ice at rest (measured in _ready)
var _down := [false, false]        # each foot on the ice now
var _was_on_ground := true
var _jump_buffer := 0.0            # seconds left on a jump pressed just before touching down
var _jump_back := false            # it took off skating backward
var _dive_queued := false         # belly pressed in the air: lands straight into a slide
var _dig := 0.0                    # the run-up digs blended in (eased effort)
var _belly_lean := 0.0
var _air_rate := 1.0               # the air clip's speed, so its turns end as it lands
var _puppet_rising := false
var _pivot := 0.0                  # radians still to turn during a chained takeoff
var _pond_depth := 1.0             # metres inside the pond's edge (negative outside)
## Which planetoid it is on (Worlds.BODIES): down is toward that one's centre.
var body := 0
var _ground_r := 0.0              # the ground's distance from the centre last step
var _ground_rate := 0.0           # how fast the ground under it has been rising (m/s): ramps
## The launch star's flight: {from, to, c1, c2, body, time, pull_from, phase} (Launchers).
var _flight := {}
var _trail: CPUParticles3D
var _spin_vis := 0.0               # the whole body turned round its up (spinning through space)
## Riding a sled (`Sleds`): which, which seat (0 drives), and how high the seat lifts it.
var sled := -1
var seat := -1
var ride_lift := 0.0
var sled_angle := 0.0             # the sled spun round its driver (a spin on the sled)
var _sled_spin := 0.0
var off_sled := 0.0                # just bailed: no climbing straight back on (s)
static var sleds: Node              # the game's Sleds (null in tests without them)
var _attack_wait := 0.0           # seconds until another spin attack
var _attack_back := false          # skating backward when the spin attack started (it comes out the other way)
## The effects of its spin attack and jumps (SpinFx, made once and reused).
var fx: SpinFx
var _body_mat: ShaderMaterial
var _flash := 0.0
## Whether skating onto a launch star flies it (CPU penguins only when they chose that star).
var wants_launch := true
var _tips_kind := ""
var _tips_local := []
var _hopped := false

const CLOTHES := preload("res://models/penguin/penguin_clothes_albedo.png")
const CEL := preload("res://shaders/penguin_cel.gdshader")
const Cloth := preload("res://scripts/cloth.gd")
const ClothPieces := preload("res://scripts/cloth_pieces.gd")

## Every kind of penguin (the user: "we should have all penguin types"): Fish & Slips' nine, each
## its own model built with the same clips on its own body (tools/build_skater.py --kind=).
const KINDS := ["gentoo", "adelie", "chinstrap", "emperor", "king", "little_blue", "macaroni", "magellanic", "royal"]

## The player's own: its scarf and bobble are always worked out in full (others by distance).
var main_cloth := false
var cloth: SkeletonModifier3D
var _model_kind := ""
var cloth_number := 0


func _ready() -> void:
	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	_make_model()
	for i in 8:
		var e := _make_spray()
		add_child(e)
		_sprays.append(e)
	fx = SpinFx.new()
	fx.skater = self
	add_child(fx)
	_trail = _make_trail()
	add_child(_trail)


func kind() -> String:
	var k: String = look.get("kind", "gentoo")
	return k if KINDS.has(k) else "gentoo"


## Builds (or rebuilds, when the kind changes) the model, its AnimationTree and its cloth.
func _make_model() -> void:
	var k := kind()
	if model != null:
		model.queue_free()
		model = null
	_model_kind = k
	var path := "res://models/penguin/penguin_skater%s.glb" % ("" if k == "gentoo" else "_" + k)
	model = (load(path) as PackedScene).instantiate()
	model.position.y = MODEL_LIFT
	visual.add_child(model)
	tree = SkaterAnim.build(model)
	_skeleton = model.get_node("penguin_rig/Skeleton3D")
	_feet = [_skeleton.find_bone("foot_r"), _skeleton.find_bone("foot_l")]
	# scarf tails and the beanie's bobble: Fish & Slips' cloth (verlet chains on their bones)
	var pieces := ClothPieces.of(k)
	# livelier than Fish & Slips' (the user: "react and flap in the wind while skating"): the scarf
	# catches more air and springs back less; the bobble swings instead of standing stiff
	var table: Dictionary = pieces["table"]
	table["scarf"]["face"] = 3.2
	table["scarf"]["spring"] = 4.0
	table["scarf"]["flutter"] = 1.4
	table["hat"]["spring"] = 70.0
	table["hat"]["gravity"] = 0.6
	table["hat"]["face"] = 0.8
	table["hat"]["swing"] = 45.0
	cloth = Cloth.new()
	_skeleton.add_child(cloth)
	cloth.setup(pieces["table"], pieces["shapes"], pieces["feet"], main_cloth, cloth_number)
	_dress()
	# how high each foot bone sits over the ice in the rest pose (the soles flat on it)
	var rest := Transform3D(Basis(), Vector3(0, MODEL_LIFT, 0)) * _skeleton.transform * _skeleton.get_bone_global_rest(_feet[0])
	_foot_rest = rest.origin.y
	_clip = ""
	_set_state(_loco_state())


## What the cloth needs each step: the penguin's speed (the air it moves through is wind), and the
## ground (down is toward the planet's centre).
func _cloth_step() -> void:
	if cloth == null:
		return
	cloth.feed(vel + up * rise, Vector3.ZERO, 1.0, up, maxf(height, 0.0))


## Clothing pieces in the model, by mesh name. Earmuffs, beanies and scarves only: no sweaters or
## other body clothing (the user's call, 2026-12-19).
const PIECES := ["scarf", "beanie", "beanie_bobble", "earmuffs"]
const PALETTE := [Color(0.88, 0.26, 0.24), Color(0.98, 0.84, 0.28), Color(0.22, 0.52, 0.86),
	Color(0.30, 0.70, 0.42), Color(0.62, 0.36, 0.80), Color(0.96, 0.56, 0.22), Color(0.95, 0.95, 0.97),
	Color(0.20, 0.72, 0.74), Color(0.92, 0.48, 0.66)]

## What it wears: {piece name: [main colour, second colour]} for each piece it has on, and "kind": its
## species (one of KINDS).
var look := {"scarf": [PALETTE[0], PALETTE[1]], "beanie_bobble": [PALETTE[0], PALETTE[6]]}


## A random look: about a quarter wear nothing (the user: "some should be wearing nothing"),
## the rest at least one piece; colours from the palette.
static func random_look(seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out := {}
	var species: String = KINDS[rng.randi() % KINDS.size()]
	if rng.randf() < 0.25:
		return {"kind": species}
	while out.is_empty():
		if rng.randf() < 0.65:
			out["scarf"] = true
		var hat := rng.randf()
		if hat < 0.3:
			out["beanie"] = true
		elif hat < 0.6:
			out["beanie_bobble"] = true
		elif rng.randf() < 0.6:            # earmuffs only without a beanie (the user's call)
			out["earmuffs"] = true
	for k in out:
		var a: Color = PALETTE[rng.randi() % PALETTE.size()]
		var b: Color = PALETTE[rng.randi() % PALETTE.size()]
		out[k] = [a, b]
	out["kind"] = species
	return out


## A look as the arena sends it: [[piece index, colour index, colour index], ...]; the species rides
## along as [7, its number in KINDS, 0] (the server takes pieces 0-7, numbers 0-15).
static func look_to_net(l: Dictionary) -> Array:
	var out := []
	for k in l:
		if k == "kind":
			out.append([7, maxi(KINDS.find(l[k]), 0), 0])
			continue
		var cols: Array = l[k]
		out.append([PIECES.find(k), maxi(PALETTE.find(cols[0]), 0), maxi(PALETTE.find(cols[1]), 0)])
	return out


static func look_from_net(a: Variant) -> Dictionary:
	var out := {}
	if a is Array:
		for p in a:
			if p is Array and p.size() == 3:
				var piece := int(p[0])
				if piece == 7:
					out["kind"] = KINDS[int(p[1]) % KINDS.size()]
				if piece >= 0 and piece < PIECES.size():
					out[PIECES[piece]] = [PALETTE[int(p[1]) % PALETTE.size()], PALETTE[int(p[2]) % PALETTE.size()]]
	return out


## Puts these clothes on (and takes the rest off).
func dress(new_look: Dictionary) -> void:
	look = new_look
	if model:
		if kind() != _model_kind:
			_make_model()
		else:
			_dress()


func _dress() -> void:
	# earmuffs OR a beanie, never both (the user: "they shouldnt be able to wear ear muffs and
	# beanies at the same time"); every look comes through here, the network's too
	if look.has("earmuffs") and (look.has("beanie") or look.has("beanie_bobble")):
		look = look.duplicate()
		look.erase("earmuffs")
	var skel := model.get_node("penguin_rig/Skeleton3D")
	var body_mat := _cel(load("res://models/penguin/penguin_%s.png" % kind()), false)
	_body_mat = body_mat
	(skel.get_node("penguin") as MeshInstance3D).set_surface_override_material(0, body_mat)
	for piece in PIECES:
		var mi := skel.get_node_or_null(piece) as MeshInstance3D
		if mi == null:
			continue
		mi.visible = look.has(piece)
		if mi.visible:
			var cols: Array = look[piece]
			var m := _cel(CLOTHES, true, cols[0], cols[1])
			# solid colour for hats and earmuffs, a two-colour pattern for the scarf
			m.set_shader_parameter(&"pattern_kind", 2 if piece == "scarf" else 1)
			mi.set_surface_override_material(0, m)
	# crested kinds (macaroni, royal): the loose crest, or tucked under a beanie or earmuffs' band
	var head := "hat" if look.has("beanie") or look.has("beanie_bobble") else ("band" if look.has("earmuffs") else "")
	for c in [["crest", ""], ["crest_tucked_hat", "hat"], ["crest_tucked_band", "band"]]:
		var cm := skel.get_node_or_null(c[0]) as MeshInstance3D
		if cm != null:
			cm.visible = head == c[1]
			cm.set_surface_override_material(0, body_mat)
	# what of it moves: scarf tails, the bobble, a loose crest
	if cloth != null:
		var worn := []
		if look.has("scarf"):
			worn.append("scarf")
		if look.has("beanie_bobble"):
			worn.append("hat")
		if head == "" and skel.has_node("crest"):
			worn.append("crest")
		cloth.wear(worn)
		cloth.reset()


func _cel(tex: Texture2D, clothes: bool, main_col := Color(0.88, 0.26, 0.24), second_col := Color(0.98, 0.84, 0.28)) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = CEL
	m.set_shader_parameter(&"albedo_tex", tex)
	m.set_shader_parameter(&"pattern_kind", 0)
	m.set_shader_parameter(&"primary_col", main_col)
	m.set_shader_parameter(&"accent_col", second_col)
	m.set_shader_parameter(&"fuzz_amount", 0.04 if clothes else 0.065)
	m.set_shader_parameter(&"cel_mode", 1.0)
	m.set_shader_parameter(&"shade", Color(0.50, 0.52, 0.78))
	m.set_shader_parameter(&"rim_color", Color(1.0, 0.86, 0.66))
	m.set_shader_parameter(&"highlight", 0.03 if clothes else 0.08)
	m.set_shader_parameter(&"gloss", 20.0 if clothes else 28.0)
	m.set_shader_parameter(&"rim_gain", 0.14 if clothes else 0.24)
	m.set_shader_parameter(&"core_gain", 0.06 if clothes else 0.09)
	m.set_shader_parameter(&"outline", 0.18 if clothes else 0.32)
	return m


## One burst emitter of ice shavings: small soft flakes and powder, thrown once, falling and fading.
func _make_spray() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.85
	p.amount = 16
	p.lifetime = 0.55
	p.local_coords = false
	p.mesh = _flakes()
	p.direction = Vector3(0, 1, 0)
	p.spread = 35.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.5
	p.damping_min = 1.5
	p.damping_max = 3.0
	p.scale_amount_min = 0.35
	p.scale_amount_max = 1.5
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.35))
	p.scale_amount_curve = shrink
	var fade := Gradient.new()
	fade.set_color(0, Color(0.95, 0.98, 1.0, 0.95))
	fade.set_color(1, Color(0.85, 0.93, 1.0, 0.0))
	p.color_ramp = fade
	return p


## Puts the skater on the planet at a point, facing a way (both made tangent).
func place(point: Vector3, facing: Vector3, on_body := -1) -> void:
	body = on_body if on_body >= 0 else Worlds.nearest(point)
	up = (point - Worlds.centre(body)).normalized()
	_ground_r = 0.0
	_ground_rate = 0.0
	fwd = (facing - up * facing.dot(up)).normalized()
	vel = Vector3.ZERO
	height = 0.0
	rise = 0.0
	position = point
	_follow_ground()
	_apply_transform(0.0)


func speed() -> float:
	return vel.length()


func travel() -> Vector3:
	return -fwd if backward else fwd


func right() -> Vector3:
	return fwd.cross(up)


func grounded() -> bool:
	return mode != Mode.AIR and height <= 0.001


## Called each physics step with the wanted direction on the ground (world, tangent, length 0..1)
## and which buttons were just pressed / are held.
func drive(delta: float, want: Vector3, pressed: Dictionary, held: Dictionary) -> void:
	if mode == Mode.LAUNCH:
		_launch_step(delta)
		return
	if mode == Mode.SLED:
		_sled_drive(delta, want, pressed)
		return
	_mode_time += delta * (turn_rate if mode == Mode.TURN else 1.0)
	var spd := vel.length()
	var mag := minf(want.length(), 1.0)
	var trav := travel()
	# where the stick points against where it's going: + to the left
	var ang := 0.0
	if mag > 0.15:
		ang = atan2(trav.cross(want).dot(up), trav.dot(want))
	var steer_goal := clampf(ang / 0.9, -1.0, 1.0) * mag if mag > 0.15 else 0.0
	var can_steer := mode == Mode.SKATE or mode == Mode.AIR or mode == Mode.LAND
	steer = move_toward(steer, steer_goal if can_steer else 0.0, delta * 4.0)

	_jump_buffer = maxf(_jump_buffer - delta, 0.0)
	off_sled = maxf(off_sled - delta, 0.0)
	_attack_wait = maxf(_attack_wait - delta, 0.0)
	if pressed.get("jump", false) and mode == Mode.AIR:
		_jump_buffer = chain_early
	if pressed.get("belly", false) and mode in [Mode.AIR, Mode.TAKEOFF]:
		_dive_queued = true

	match mode:
		Mode.SKATE:
			if pressed.get("jump", false):
				if sleds == null or not sleds.try_board(self, 1.3):
					_start_jump(0)    # (right by a sled: jumps in)
			elif pressed.get("belly", false) and spd > 0.4:
				_dive()
			elif walking:
				pass                        # on snow: no spins, turn-arounds or stops
			elif pressed.get("spin", false):
				# a tap: the spin attack at once, and it comes out facing the other way (the user: "tap
				# is both spin attack and reverse direction"); still held, it keeps spinning, and the
				# spin-out turns it round. While it cools down, a plain spin (also turning it round)
				_attack_back = backward
				if _attack_wait <= 0.0:
					_spin_attack()
				else:
					_enter(Mode.SPIN_IN, "spin_in")
			elif pressed.get("stop", false) and spd > stop_min_speed:
				_enter(Mode.STOP, "stop_back" if backward else "stop")
		Mode.TURN:
			if _mode_time >= _mode_len:
				backward = not backward
				fwd = _turn_goal
				if spd > 0.5:
					var along := vel.normalized()
					fwd = -along if backward else along
				_skate()
		Mode.STOP:
			if _mode_time > 0.08:
				vel = vel.move_toward(Vector3.ZERO, stop_decel * delta)
			if _mode_time >= _mode_len:
				backward = false
				_skate()
		Mode.TAKEOFF:
			if absf(_pivot) > 0.0:
				# a chained axel swings round from the backward landing to take off forward
				var share := minf(delta / maxf(_mode_len - _mode_time + delta, delta), 1.0)
				var turn := _pivot * share
				fwd = fwd.rotated(up, turn).normalized()
				_pivot -= turn
			if _mode_time >= _mode_len:
				if _jump == "hop":
					rise = hop_rise
				else:
					# as long in the air as the clip (on flat ice); then the clip is kept in step
					rise = _rise_for(SkaterAnim.length(model, _jump + "_air"))
					rise += maxf(_ground_rate, 0.0) * 0.8    # off a ramp: higher
					fx.jump("air")
				height = 0.01
				_enter(Mode.AIR, _jump + "_air")
		Mode.AIR:
			pass
		Mode.LAND:
			var axel := _jump != "hop"
			if axel and chain < AXELS.size() - 1 and (_jump_buffer > 0.0 or (pressed.get("jump", false) and _mode_time <= chain_late)):
				_jump_buffer = 0.0
				_start_jump(chain + 1)
			elif _mode_time >= _mode_len:
				chain = 0
				if axel and not walking:    # (landed on snow: it walks on facing its way)
					# whole turns: it lands facing the way it took off (the user: "The jump reverses your
					# skate direction when you land")
					backward = _jump_back
					if spd > 0.5:
						fwd = -vel.normalized() if backward else vel.normalized()
				_skate()
		Mode.SPIN_IN:
			vel = vel.move_toward(Vector3.ZERO, spin_brake * delta)
			if _mode_time >= _mode_len:
				_enter(Mode.SPIN, "spin")
		Mode.SPIN:
			# held: a spin on the spot (the user: "Holding spin should stop your movement"): it
			# brakes to a stop, spraying ice, and the stick does not move it
			vel = vel.move_toward(Vector3.ZERO, spin_brake * delta)
			if (_mode_time >= spin_min and not held.get("spin", false)) or _mode_time >= spin_max \
					or (_mode_time > 0.15 and pressed.get("spin", false)):    # press again to come out early
				_enter(Mode.SPIN_OUT, "spin_out")
		Mode.SPIN_OUT:
			vel = vel.move_toward(Vector3.ZERO, 2.0 * delta)
			if _mode_time >= _mode_len:
				# out the other way round from how it went in: forward <-> backward, still going
				# the same way
				backward = not _attack_back
				if vel.length() > 0.5:
					fwd = -vel.normalized() if backward else vel.normalized()
				_skate()
		Mode.SPIN_ATTACK:
			# the crouch (0.12 s), then the whip and a little hop; it keeps its speed and steering
			if not _hopped and _mode_time >= 0.12:
				_hopped = true
				rise = attack_hop
				height = maxf(height, 0.01)
				trick.emit("spin_attack", true)
			if _mode_time >= _mode_len and height <= 0.0:
				if held.get("spin", false):
					_enter(Mode.SPIN, "spin")    # still held: keeps spinning
				else:
					_enter(Mode.SPIN_OUT, "spin_out")
		Mode.CARD:
			vel = vel.move_toward(Vector3.ZERO, snow_brake * delta)
			if _mode_time >= _mode_len:
				_skate()
		Mode.FALL:
			vel = vel.move_toward(Vector3.ZERO, 8.0 * delta)
			if _mode_time >= _mode_len:
				mode = Mode.SIT
				_mode_time = 0.0
				_mode_len = 0.6
		Mode.SIT:
			vel = vel.move_toward(Vector3.ZERO, 8.0 * delta)
			if _mode_time >= _mode_len:
				_enter(Mode.GET_UP, "get_up")
		Mode.GET_UP:
			if _mode_time >= _mode_len:
				backward = false
				_skate()
		Mode.BELLY_DIVE:
			if _mode_time >= _mode_len:
				mode = Mode.BELLY
				_mode_time = 0.0
				_set_state("belly")
		Mode.BELLY:
			if pressed.get("belly", false) or pressed.get("jump", false) or (spd < belly_min and _mode_time > 0.5):
				_enter(Mode.BELLY_UP, "belly_up")
		Mode.BELLY_UP:
			vel = vel.move_toward(Vector3.ZERO, 1.0 * delta)
			if _mode_time >= _mode_len:
				backward = false
				_skate()

	if mode == Mode.SKATE:
		if walking:
			_walk_step(delta, want, mag)
		else:
			_skate_step(delta, mag, ang)
		_set_state(_loco_state())
	elif walking and _jump == "hop" and (mode == Mode.AIR or mode == Mode.TAKEOFF or mode == Mode.LAND):
		_walk_step(delta, want, mag)        # a hop keeps walking pace and can be steered
	elif walking and mode == Mode.TURN:
		vel = vel.move_toward(Vector3.ZERO, snow_brake * 0.5 * delta)
	elif mode == Mode.AIR or mode == Mode.TAKEOFF or mode == Mode.LAND:
		vel = vel.move_toward(Vector3.ZERO, 0.1 * delta)
		_drift(want, mag, air_accel * delta, maxf(vel.length(), air_speed))
	elif mode == Mode.TURN:
		_drift(want, mag, turn_accel * delta, maxf(vel.length(), air_speed))
	elif mode == Mode.SPIN_ATTACK:
		vel = vel.move_toward(Vector3.ZERO, 0.3 * delta)
		_drift(want, mag, turn_accel * 0.7 * delta, maxf(vel.length(), air_speed))
	elif mode == Mode.SPIN_OUT:
		_drift(want, mag, spin_accel * delta, maxf(vel.length(), 1.5))
	elif mode == Mode.STOP:
		_drift(want, mag, spin_accel * delta, vel.length())     # steers the slide, never speeds it up
	elif mode == Mode.BELLY_DIVE or mode == Mode.BELLY or mode == Mode.BELLY_UP:
		_belly_step(delta, want, mag)
	elif mode == Mode.AIR or mode == Mode.TAKEOFF or mode == Mode.LAND or mode == Mode.TURN:
		vel = vel.move_toward(Vector3.ZERO, (0.1 if not walking else snow_brake * 0.5) * delta)

	_animate(delta)
	_air_rate = 1.0
	if mode == Mode.AIR and _jump != "hop":
		_air_rate = _air_clip_rate()
	tree.advance(delta * (turn_rate if mode == Mode.TURN else _air_rate))
	_mode_time_clip += delta * _air_rate
	_root_motion()
	if mode == Mode.SPIN_OUT and vel.length() > 0.5:
		# ease round to come out facing the new way (the snap at the end is then nothing)
		var goal := -vel.normalized() if not _attack_back else vel.normalized()
		var k := clampf(_mode_time / maxf(_mode_len, 0.01), 0.0, 1.0)
		var a := atan2(fwd.cross(goal).dot(up), fwd.dot(goal))
		fwd = fwd.rotated(up, a * k * k).normalized()
	_move(delta)
	_bump_obstacles()
	_apply_transform(delta)
	if mode != Mode.SLED:
		_feet_step(delta)
	_cloth_step()


## The spin attack: a quick crouch the other way, a whip of the flippers, a little hop, all in the
## Blender clip; the sparkle swirl and ring are the scene's (it listens for `trick`).
func _spin_attack() -> void:
	_hopped = false
	_attack_wait = attack_cool + SkaterAnim.length(model, "spin_attack")
	_enter(Mode.SPIN_ATTACK, "spin_attack")
	fx.play()


## Dives onto its belly (from skating or waddling), facing the way it goes. No burst: it only carries
## the speed it had (the user: "Belly sliding should not propel you"); from a standstill it is a flop.
func _dive() -> void:
	backward = false
	if vel.length() > 0.3:
		fwd = vel.normalized()
	_enter(Mode.BELLY_DIVE, "belly_dive")
	trick.emit("belly", true)


## On its belly: hardly slowing on ice, a little more on snow; the stick turns it slowly; it faces
## the way it slides and leans into the turn.
func _belly_step(delta: float, want: Vector3, mag: float) -> void:
	var drag := belly_drag_snow if walking else belly_drag_ice
	if mode == Mode.BELLY_UP:
		drag = 1.5
	vel = vel.move_toward(Vector3.ZERO, drag * delta)
	var turn := 0.0
	if mag > 0.15 and vel.length() > 0.2 and mode != Mode.BELLY_UP:
		var trav := vel.normalized()
		var a := atan2(trav.cross(want).dot(up), trav.dot(want))
		turn = clampf(a, -1.0, 1.0) * mag * belly_turn * delta
		vel = vel.rotated(up, turn)
	if vel.length() > 0.3:
		fwd = fwd.slerp(vel.normalized(), 1.0 - exp(-6.0 * delta)).normalized()
	_belly_lean = lerpf(_belly_lean, clampf(turn / maxf(delta, 0.001) / belly_turn, -1.0, 1.0), 1.0 - exp(-5.0 * delta))
	steer = _belly_lean                # (sent online: puppets lean the same)


## Sits on seat `s` of sled `i` (Sleds.try_board): the Blender clip `sled_sit`, lifted onto the deck.
func board(i: int, s: int) -> void:
	sled = i
	seat = s
	mode = Mode.SLED
	_mode_time = 0.0
	backward = false
	height = 0.0
	rise = 0.0
	chain = 0
	ride_lift = SEAT_LIFT
	sled_angle = 0.0
	_sled_spin = 0.0
	_set_state("sled")


## Off the sled with a hop to the side (it keeps the sled's speed).
func leave_sled() -> void:
	var side := fwd.cross(up).normalized() * (1.0 if seat % 2 == 0 else -1.0)
	sled = -1
	seat = -1
	ride_lift = 0.0
	sled_angle = 0.0
	_spin_vis = 0.0
	_jump = "hop"
	off_sled = 0.8
	rise = hop_rise
	height = SEAT_LIFT
	vel += side * 1.6
	_enter(Mode.AIR, "hop_air")


## On a sled. The driver (seat 0) moves it: the stick pushes along and steers, jump hops it,
## spin spins it round once, belly bails out. A passenger is put on its seat by Sleds after
## this; jump or belly bails out.
func _sled_drive(delta: float, want: Vector3, pressed: Dictionary) -> void:
	_mode_time += delta
	if puppet:
		return
	var bail: bool = pressed.get("belly", false) or (seat > 0 and pressed.get("jump", false))
	if bail and _mode_time > 0.3:
		leave_sled()
		return
	if seat == 0:
		var mag := minf(want.length(), 1.0)
		if pressed.get("jump", false) and height <= 0.0:
			rise = sled_hop
			height = 0.01
			trick.emit("sled_hop", true)
		if pressed.get("spin", false) and _sled_spin <= 0.0:
			_sled_spin = 0.7
			trick.emit("sled_spin", true)
		if _sled_spin > 0.0:
			_sled_spin = maxf(_sled_spin - delta, 0.0)
			sled_angle = TAU * smoothstep(0.0, 1.0, 1.0 - _sled_spin / 0.7)
			if _sled_spin <= 0.0:
				sled_angle = 0.0
		var spd := vel.length()
		var drag := sled_drag_snow if walking else sled_drag_ice
		vel = vel.move_toward(Vector3.ZERO, drag * delta)
		if mag > 0.15:
			var a := atan2(fwd.cross(want).dot(up), fwd.dot(want))
			var turn := clampf(a, -1.0, 1.0) * mag * sled_turn * delta
			fwd = fwd.rotated(up, turn).normalized()
			if height <= 0.0:
				var push := maxf(fwd.dot(want.normalized()), 0.0) * mag
				if spd < sled_speed:
					vel += fwd * push * sled_push * delta
		# the runners grip: its speed swings round to where it points
		if height <= 0.0 and vel.length() > 0.05:
			vel = vel.slerp(fwd * vel.length(), 1.0 - exp(-4.0 * delta)) if vel.dot(fwd) > -0.5 else vel
		_move(delta)
		_bump_obstacles()
		if mode != Mode.SLED:
			sled = -1                      # knocked off (a tree at speed)
			seat = -1
			ride_lift = 0.0
			sled_angle = 0.0
		_spin_vis = sled_angle
		_apply_transform(delta)
		# a wide line in the ice under the sled
		var mark_to := scratch
		if body > 0 and body < Worlds.trails.size() and Worlds.trails[body] != null:
			mark_to = (Worlds.trails[body] as IceTrails).mark
		if mark_to.is_valid():
			var on := on_ice and height <= 0.0 and mode == Mode.SLED
			mark_to.call(scratch_id + 2, position - fwd * 0.6, 0.3 if on else 0.0, 0.42)
	_animate(delta)
	tree.advance(delta)
	_cloth_step()


## A passenger put on its seat by the sled (after its own step).
func sit_at(at: Vector3, facing: Vector3, new_up: Vector3, v: Vector3, angle: float, on_body: int) -> void:
	body = on_body
	up = new_up
	fwd = (facing - up * facing.dot(up)).normalized()
	position = at
	vel = v
	_spin_vis = angle
	_apply_transform(0.0)


## Sliding on its belly (the combo's timer waits while it slides).
func sliding() -> bool:
	return mode == Mode.BELLY_DIVE or mode == Mode.BELLY

## Where the two flipper tips are in the world now (right, left): for the effects.
func flipper_tips() -> Array:
	if _tips_kind != _model_kind:
		# each kind's flipper tip, from its body shapes (cloth_pieces.gd), in the bone's own space
		_tips_kind = _model_kind
		_tips_local = []
		var shapes: Dictionary = ClothPieces.KINDS[kind()]["shapes"]
		for n in ["flipper_r", "flipper_l"]:
			var i := _skeleton.find_bone(n)
			var tip: Vector3 = shapes[n]["b"] if shapes.has(n) else (shapes["flipper_l"]["b"] as Vector3) * Vector3(-1, 1, 1)
			_tips_local.append(_skeleton.get_bone_global_rest(i).affine_inverse() * tip)
	var out := []
	for k in 2:
		var i := _skeleton.find_bone(["flipper_r", "flipper_l"][k])
		out.append(_skeleton.global_transform * _skeleton.get_bone_global_pose(i) * (_tips_local[k] as Vector3))
	return out


## The top of its head in the world now (from its body shapes in cloth_pieces.gd).
func head_top() -> Vector3:
	var sh: Dictionary = ClothPieces.KINDS[kind()]["shapes"]["nape"]
	var i := _skeleton.find_bone(sh["bone"])
	var local: Vector3 = _skeleton.get_bone_global_rest(i).affine_inverse() * (sh["b"] as Vector3)
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(i) * local + up * float(sh["rb"])


## The radius of its head (the body shape round the top of it).
func head_radius() -> float:
	return float(ClothPieces.KINDS[kind()]["shapes"]["nape"]["rb"])


## Brightens the body for a moment (0..1): the flash of a spin attack or a landing.
func flash(k: float) -> void:
	if _body_mat == null or absf(k - _flash) < 0.01:
		return
	_flash = k
	_body_mat.set_shader_parameter(&"tint", Color(1, 1, 1) * (1.0 + 0.7 * k))

## A judge holds up its card (the clip raises the flipper the card is in).
func show_card() -> void:
	if mode == Mode.SKATE:
		_enter(Mode.CARD, "card_show")


## Standing on snow, turns to face `dir` (a spectator watching a skater).
func face_toward(dir: Vector3, delta: float) -> void:
	var f := dir - up * dir.dot(up)
	if f.length() < 0.01 or vel.length() > 0.3:
		return
	f = f.normalized()
	var a := atan2(fwd.cross(f).dot(up), fwd.dot(f))
	fwd = fwd.rotated(up, clampf(a, -3.0 * delta, 3.0 * delta)).normalized()

## Off the lip of a ramp: up into the air as fast as the ground was rising (a hop's pose; jump on
## the way up for an axel as usual).
func _ramp_launch(rate: float) -> void:
	_jump = "hop"
	chain = 0
	rise = rate * 0.9 + 0.8
	height = 0.01
	_ground_rate = 0.0
	_enter(Mode.AIR, "hop_air")

func _skate() -> void:
	mode = Mode.SKATE
	_mode_time = 0.0
	if walking:
		backward = false
	_set_state(_loco_state())


func _enter(m: Mode, clip: String) -> void:
	mode = m
	_mode_time = 0.0
	_mode_time_clip = 0.0
	_mode_len = SkaterAnim.length(model, clip)
	_set_state(clip)


func _set_state(state: String) -> void:
	if state == _clip:
		return
	# stepping between snow and ice blends slower than a move does
	var slow := (state == "walk") != (_clip == "walk") and _clip in ["walk", "fwd", "back"] and state in ["walk", "fwd", "back"]
	(tree.tree_root as AnimationNodeBlendTree).get_node("state").xfade_time = 0.3 if slow else SkaterAnim.XFADE
	_clip = state
	tree.set("parameters/state/transition_request", state)
	if state == "fwd" or state == "back":
		_phase = 0.0                    # the stride clip starts over: its pushes and the code's stay in step


## No move takes the stick away (the user: "you cant control him in the air", "The spin trick and
## turnaround buttons similarly disable your controls"). In the air, landings, turn-arounds, spins
## and stops the stick pushes the velocity toward where it points (`push` m/s this step, speed capped
## at `top`), and the body (facing, which a clip's root-motion turn spins on top of) turns with the
## path, so the landing or the end of the move faces the new way.
func _drift(want: Vector3, mag: float, push: float, top: float) -> void:
	if mag < 0.15:
		return
	var before := vel
	var flat := (want - up * want.dot(up)).normalized()
	vel = (vel + flat * mag * push).limit_length(top)
	if before.length() > 0.3 and vel.length() > 0.3:
		var turn := atan2(before.cross(vel).dot(up), before.dot(vel))
		fwd = fwd.rotated(up, turn).normalized()
		_turn_goal = _turn_goal.rotated(up, turn).normalized()


## On snow a hop. On ice an axel: a single, or (chained off a landing) the double or triple. An axel
## takes off forward, so going backward it swings round during the takeoff.
func _start_jump(level: int) -> void:
	# it jumps from just where it faces, forward or backward (the user: "when you jump he faces the
	# same direction every time before spinning when he should just do it from where hes facing"; it
	# used to swing round to forward first)
	_pivot = 0.0
	_jump_back = backward
	_dive_queued = false
	if walking:
		_jump = "hop"
		chain = 0
	else:
		chain = level
		_jump = AXELS[level]
	_enter(Mode.TAKEOFF, _jump + "_takeoff")


## The looping state for getting about: waddling on snow, skating forward or backward on ice.
func _loco_state() -> String:
	if walking:
		return "walk"
	return "back" if backward else "fwd"


## On snow: plain walking at the stick's pace, no glide; speed brought in from the ice dies fast.
func _walk_step(delta: float, want: Vector3, mag: float) -> void:
	var pace := 0.0
	if mag > 0.15:
		pace = walk_speed * minf(mag / 0.6, 1.0) + (run_speed - walk_speed) * clampf((mag - 0.6) / 0.4, 0.0, 1.0)
	var goal := want.normalized() * pace if mag > 0.15 else Vector3.ZERO
	var rate := walk_accel if goal.length() >= vel.length() else snow_brake
	vel = vel.move_toward(goal, rate * delta)
	stride = 0.0
	var face := vel if vel.length() > 0.25 else (want if mag > 0.15 else Vector3.ZERO)
	if face.length() > 0.01:
		var f := face.normalized()
		var a := atan2(fwd.cross(f).dot(up), fwd.dot(f))
		fwd = fwd.rotated(up, clampf(a, -walk_turn * delta, walk_turn * delta)).normalized()


func _skate_step(delta: float, mag: float, ang: float) -> void:
	var spd := vel.length()
	var top := top_backward if backward else top_forward
	var k := clampf(spd / top_forward, 0.0, 1.0)
	# turn the blades, and the speed with them
	var rate := lerpf(turn_slow, turn_fast, k) * steer
	if spd < 1.0:
		rate = clampf(ang, -1.0, 1.0) * 3.0 * mag      # nearly still: just turn on the spot
	fwd = fwd.rotated(up, rate * delta).normalized()
	var trav := travel()
	vel = vel.lerp(trav * spd, 1.0 - exp(-grip_ice * delta))
	# pushing: strides when the stick is held roughly the way it's going
	if spd > top * cruise:
		_cruising = true
	elif spd < top * push_again:
		_cruising = false
	var pushing := mag > 0.3 and absf(ang) < 1.3 and not _cruising
	stride = move_toward(stride, 1.0 if pushing else 0.0, delta * (3.0 if pushing else 2.5))
	_rate = stride_rate()
	_phase = fmod(_phase + delta * _rate, 1.0)
	var half := fmod(_phase, 0.5)
	var pulse := sin(PI * half / 0.4) if half < 0.4 else 0.0
	# (a quicker pump is a harder push; from a standstill each dig drives hard too: the run-up)
	var gain := push * stride * pulse * (1.0 - clampf(spd / top, 0.0, 1.0) * 0.6) * minf(maxf(_rate, 1.0), 1.6) * (1.0 + effort() * dig_push)
	if spd < 0.2 and pushing:
		vel = trav * 0.2
	vel += trav * gain * delta
	# losses
	var loss := coast_drag + air_drag * spd * spd
	loss += carve_cost * absf(steer) * spd * k
	if spd > top:
		loss += (spd - top) * 1.5
	vel = vel.move_toward(Vector3.ZERO, loss * delta)


func _animate(delta: float) -> void:
	var spd := vel.length()
	_moving = move_toward(_moving, 1.0 if spd > 0.6 or stride > 0.2 else 0.0, delta * 2.5)
	# How the pose follows speed and turning (after Liquid Metal's skater; see CLAUDE.md, "Decision:
	# the skating pose follows speed and turns"). Every input is eased so nothing pops.
	var trav := travel()
	var yaw_rate := 0.0
	if delta > 0.0 and _last_trav.length() > 0.5 and spd > 0.3:
		yaw_rate = atan2(_last_trav.cross(trav).dot(up), _last_trav.dot(trav)) / delta
	_last_trav = trav
	_turning = lerpf(_turning, yaw_rate * spd, 1.0 - exp(-8.0 * delta))     # + pulling left
	var pull := clampf(_turning / lean_pull, -1.0, 1.0)
	var lean_goal := -pull if not backward else pull
	_lean = lerpf(_lean, lean_goal, 1.0 - exp(-6.0 * delta))
	_tuck = lerpf(_tuck, smoothstep(tuck_from, top_forward * 0.92, spd), 1.0 - exp(-2.5 * delta))
	_long = lerpf(_long, smoothstep(1.5, top_forward * 0.8, spd), 1.0 - exp(-3.0 * delta))
	tree.set("parameters/f_move/blend_amount", _moving)
	tree.set("parameters/f_push/blend_amount", stride)
	tree.set("parameters/b_push/blend_amount", stride)
	tree.set("parameters/f_lean/blend_position", Vector2(_lean, _tuck))
	tree.set("parameters/b_lean/blend_position", _lean)
	_dig = lerpf(_dig, effort(), 1.0 - exp(-6.0 * delta))
	tree.set("parameters/f_stride/blend_position", _long - _dig)
	var cross := signf(_lean) * smoothstep(0.3, 0.8, absf(_lean))     # (backward crossovers only into a real turn)
	tree.set("parameters/b_stride/blend_position", Vector2(cross, -_dig))
	if puppet:
		_rate = stride_rate()
		_phase = fmod(_phase + delta * _rate, 1.0)
	tree.set("parameters/f_rate/scale", _rate)
	tree.set("parameters/b_rate/scale", _rate)
	# waddling: idle, walk and run by speed, played so the standing foot keeps pace with the ground
	tree.set("parameters/w_speed/blend_position", spd)
	tree.set("parameters/w_rate/scale", waddle_rate(spd))
	if puppet and (mode == Mode.BELLY or mode == Mode.BELLY_DIVE):
		_belly_lean = steer
	tree.set("parameters/b_turn/blend_position", _belly_lean)
	var roll_goal := deg_to_rad(extra_lean) * pull if mode == Mode.SKATE and not walking else 0.0
	if backward:
		roll_goal = -roll_goal      # its travel's left is its own right
	_roll = lerpf(_roll, roll_goal, 1.0 - exp(-6.0 * delta))


## How fast the stride clip plays this instant (against its own speed), Liquid Metal's way: the pump
## between pushes quick (quicker the faster it goes), then each push's end crawled through so it is
## held a while: barely at all from a standstill, `hold_fast` s at speed. Pushes end at 0.4 and 0.9
## of the 1 s clip (right foot, then left: build_skater.py stride_foot). Into a hard turn it stops
## right there, on the push into the turn, till the turn ends.
## 1 from a standstill .. 0 once up to speed (Liquid Metal's effort = 1 - speed / run speed).
func effort() -> float:
	var top := top_backward if backward else top_forward
	return clampf(1.0 - vel.length() / (top * effort_until), 0.0, 1.0)


func stride_rate() -> float:
	var e := effort()
	var fast := smoothstep(1.0, top_forward * 0.85, vel.length()) * (1.0 - e * 0.5)
	var rate := lerpf(pump_slow, pump_fast, fast) * (1.0 + absf(steer) * 0.3 + e * dig_rate)
	var hold := lerpf(hold_slow, hold_fast, fast)
	if backward:
		hold *= 0.5                      # (C-cuts keep a steadier rhythm: shorter glides between)
	for end in [0.4, 0.9]:
		var d: float = _phase - end
		if d > HOLD_WINDOW.x and d < HOLD_WINDOW.y:
			rate = (HOLD_WINDOW.y - HOLD_WINDOW.x) / hold
			var inside: bool = end == (0.9 if steer > 0.0 else 0.4)
			if absf(steer) > 0.45 and inside and d > 0.0:
				rate = 0.0
	return rate


## The stride clip's playback rate now (tests read it).
func cadence() -> float:
	return _rate


## How fast the waddle plays so its standing foot moves back exactly as fast as the ground goes by.
func waddle_rate(spd: float) -> float:
	var own := SkaterAnim.WADDLE_SPEED
	var walk_at: float = SkaterAnim.WALK_POINTS["waddle"]
	var run_at: float = SkaterAnim.WALK_POINTS["waddle_run"]
	if spd > walk_at:
		own = lerpf(SkaterAnim.WADDLE_SPEED, SkaterAnim.WADDLE_RUN_SPEED, clampf((spd - walk_at) / (run_at - walk_at), 0.0, 1.0))
	return clampf(maxf(spd, 0.35) / own, 0.5, 2.6)


func _root_motion() -> void:
	var q := tree.get_root_motion_rotation()
	if q.w < 0.0:
		q = -q
	var yaw := 2.0 * atan2(q.y, q.w)
	if absf(yaw) > 0.00001:
		fwd = fwd.rotated(up, yaw).normalized()


func _move(delta: float) -> void:
	# up and down
	if mode == Mode.AIR or height > 0.0:
		height += rise * delta
		var was := rise
		rise -= _gravity(rise) * delta
		if was > 0.0 and rise <= 0.0 and mode == Mode.AIR and _jump != "hop":
			fx.jump("apex", chain + 1)
		if height <= 0.0:
			height = 0.0
			rise = 0.0
			if mode == Mode.AIR:
				if sleds != null and sleds.try_board(self):
					_dive_queued = false
				elif _dive_queued:
					# dived in the air: lands straight onto its belly, still sliding
					_dive_queued = false
					mode = Mode.BELLY
					_mode_time = 0.0
					_set_state("belly")
					backward = false
					if vel.length() > 0.3:
						fwd = vel.normalized()
					_landing_spray()
					if _jump != "hop":
						fx.jump("land", chain + 1)
						trick.emit(_jump, true)
					chain = 0
					trick.emit("belly", true)
				else:
					_enter(Mode.LAND, _jump + "_land")
					_landing_spray()
					if _jump != "hop":
						fx.jump("land", chain + 1)
						trick.emit(_jump, vel.length() > 1.5)    # clean: it lands still gliding
	# along the ground, carried over the curve
	var p := position + vel * delta
	var new_up := (p - Worlds.centre(body)).normalized()
	var carry := Quaternion(up, new_up) if up.dot(new_up) < 0.9999999 else Quaternion.IDENTITY
	fwd = (carry * fwd)
	vel = (carry * vel)
	_turn_goal = carry * _turn_goal
	up = new_up
	fwd = (fwd - up * fwd.dot(up)).normalized()
	vel -= up * vel.dot(up)
	position = p
	_follow_ground(delta)


func _follow_ground(delta := 0.0) -> void:
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	var c := Worlds.centre(body)
	var r := Worlds.radius(body)
	if space:
		var q := PhysicsRayQueryParameters3D.create(c + up * (r + 6.0), c + up * (r - 3.0))
		q.collision_mask = 1
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			r = ((hit["position"] as Vector3) - c).length()
	_pond_depth = Worlds.edge(body, c + up * r)
	# off the top of a ramp: the ground falls away faster than it can follow, so it flies
	if delta > 0.0 and grounded() and mode == Mode.SKATE and _ground_r > 0.0:
		var rate := (r - _ground_r) / delta
		if _ground_rate > 1.2 and rate < _ground_rate - 1.5 and not walking:
			_ramp_launch(_ground_rate)
		_ground_rate = lerpf(_ground_rate, rate, 0.5)
	_ground_r = r
	on_ice = _pond_depth > 0.25
	if grounded():
		# a little overlap either side of the edge so it doesn't flicker between the two
		if walking and _pond_depth > 0.3:
			walking = false              # onto the ice: start sliding the way it was going
			if vel.length() > 0.3:
				fwd = vel.normalized()
		elif not walking and _pond_depth < -0.05:
			walking = true
			if mode == Mode.SKATE:
				backward = false
	position = c + up * (r + height + ride_lift)


func _bump_obstacles() -> void:
	for o in obstacles:
		if o.get("off", false):
			continue                     # (a crystal broken and not yet grown back)
		var at: Vector3 = o["at"]
		var rad: float = o["radius"] + 0.35
		var d := position - at
		# only trees standing near us: flattening onto our ground plane alone would also catch the
		# trees on the far side of the planet, straight through it (a wall in mid-pond, shaking)
		if absf(d.dot(up)) > 3.0:
			continue
		d -= up * d.dot(up)
		var dist := d.length()
		if dist < rad and dist > 0.0001:
			var n := d / dist
			position += n * (rad - dist)
			var into := -vel.dot(n)
			if into > 0.0:
				if into > fall_speed and grounded() and mode == Mode.SKATE and not o.get("soft", false):
					vel = (vel + n * into * 1.3) * 0.35
					_enter(Mode.FALL, "fall")
					fell.emit()
					trick.emit("fall", false)
				else:
					vel += n * into


func _apply_transform(_delta: float) -> void:
	var r := fwd.cross(up).normalized()
	global_transform = Transform3D(Basis(r, up, -fwd), position)
	visual.transform = Transform3D(Basis(Vector3.UP, _spin_vis) * Basis(Vector3.BACK, _roll), Vector3.ZERO)


## Ice shavings: a burst of flakes from a point, thrown along dir (world) and fanned out.
func _burst(at: Vector3, dir: Vector3, amount: int, speed: float, fan: float = 35.0) -> void:
	var e: CPUParticles3D = _sprays[_spray_next]
	_spray_next = (_spray_next + 1) % _sprays.size()
	# flakes leave in world space (local_coords off): thrown along the blade plus some of the
	# penguin's own speed, falling toward the planet's centre from where they are thrown
	var throw := (dir.normalized() if dir.length() > 0.001 else up) * speed + vel * 0.35
	var d := throw.normalized()
	speed = throw.length()
	var side := d.cross(up)
	if side.length() < 0.01:
		side = fwd.cross(up)
	e.global_transform = Transform3D(Basis(side.normalized(), d, side.normalized().cross(d)), at + up * 0.03)
	e.gravity = -up * 9.0
	e.amount = amount
	e.spread = fan
	e.initial_velocity_min = speed * 0.5
	e.initial_velocity_max = speed
	e.restart()


## Where each foot is and how high its sole is off the ground, from the clip playing now.
func _foot(i: int) -> Array:
	var pose := _skeleton.global_transform * _skeleton.get_bone_global_pose(_feet[i])
	var foot := pose.origin
	var lift := (foot - position).dot(up) + height - _foot_rest
	return [foot - up * (foot - position).dot(up), lift]


## Each step: feet that come down throw shavings (pushes, stops, landings) and every foot on the
## ice draws its line in the trails, spins and C-cuts included.
func _feet_step(delta: float) -> void:
	if mode == Mode.LAUNCH:
		return
	var spd := vel.length()
	var on_ground := grounded()
	_stop_spray -= delta
	for i in _feet.size():
		var f := _foot(i)
		var at: Vector3 = f[0]
		var lift: float = f[1]
		var was_down: bool = _down[i]
		var down := on_ground and lift < (0.02 if was_down else 0.012)
		if not on_ground or lift > 0.045:
			down = false
		elif was_down:
			down = true
		_down[i] = down
		var out := at - position
		out -= up * out.dot(up)
		if down and not was_down and on_ground:
			if walking:
				if spd > 0.5:
					_burst(at, up * 0.6 + out.normalized() * 0.4, 5, 1.2, 50.0)
			elif spd > 1.0 and mode == Mode.SKATE:
				# the pushing foot bites in: shavings off its side and behind
				_burst(at, out.normalized() * 0.8 - travel() * 0.5 + up * 0.5, 10 + int(stride * 10.0), 1.5 + spd * 0.25)
		if down and (mode == Mode.STOP or mode == Mode.SPIN or mode == Mode.SPIN_IN) and spd > 0.6 and _stop_spray <= 0.0:
			_burst(at, vel.normalized() + out.normalized() * 0.4 + up * 0.45, 14, 2.0 + spd * 0.35, 25.0)
		var mark_to := scratch
		if body > 0 and body < Worlds.trails.size() and Worlds.trails[body] != null:
			mark_to = (Worlds.trails[body] as IceTrails).mark
		if mark_to.is_valid():
			var marks := on_ice and not walking and down
			var strength := 1.0 if mode == Mode.STOP else (0.8 if mode == Mode.SPIN or mode == Mode.LAND else 0.6)
			mark_to.call(scratch_id + i, at, strength if marks else 0.0)
	# on its belly: one wide line under it (a groove in the snow), and spray off the front
	var mark_belly := scratch
	if body > 0 and body < Worlds.trails.size() and Worlds.trails[body] != null:
		mark_belly = (Worlds.trails[body] as IceTrails).mark
	var on_belly := (mode == Mode.BELLY or mode == Mode.BELLY_DIVE and _mode_time > 0.2) and on_ground
	if mark_belly.is_valid():
		mark_belly.call(scratch_id + 2, position + fwd * 0.15, 0.3 if on_belly else 0.0, BELLY_WIDTH)
	if on_belly and spd > 1.0 and _stop_spray <= 0.0:
		var side := fwd.cross(up).normalized() * (1.0 if randf() < 0.5 else -1.0)
		if walking:
			_burst(position + fwd * 0.45, fwd * 0.6 + side * 0.5 + up * 0.7, 8, 1.0 + spd * 0.3, 50.0)
		else:
			_burst(position + fwd * 0.4, side * 0.7 + up * 0.35 + fwd * 0.2, 5, 0.8 + spd * 0.2, 25.0)
	if _stop_spray <= 0.0:
		_stop_spray = 0.07


## Gravity for a rise speed: the arc's quick rise, its hang at the top and its quicker fall.
func _gravity(r: float) -> float:
	if r > hang_speed:
		return Planet.GRAVITY * rise_grav
	if r > -hang_speed:
		return Planet.GRAVITY * hang_grav
	return Planet.GRAVITY * fall_grav


## How long it stays up from the ground with rise speed r (on level ice).
func _airtime(r: float, h := 0.0) -> float:
	var t := 0.0
	var dt := 1.0 / 120.0
	while t < 4.0:
		h += r * dt
		r -= _gravity(r) * dt
		t += dt
		if h <= 0.0:
			break
	return t


## The rise speed that keeps it up for t seconds.
func _rise_for(t: float) -> float:
	var lo := 0.5
	var hi := 30.0
	for _i in 18:
		var mid := (lo + hi) * 0.5
		if _airtime(mid) < t:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5


## How high a jump that stays up t seconds gets (on level ice).
func jump_apex(t: float) -> float:
	var r := _rise_for(t)
	var h := 0.0
	var dt := 1.0 / 240.0
	while r > 0.0:
		h += r * dt
		r -= _gravity(r) * dt
	return h


## The air clip's speed now, so it finishes its turns just as it lands, however high the jump
## (a ramp, a launcher): what is left of the clip over what is left of the flight.
func _air_clip_rate() -> float:
	var left_clip := maxf(_mode_len - _mode_time_clip, 0.0)
	var left_air := maxf(_airtime(rise, height) - 1.0 / 240.0, 0.02)
	return clampf(left_clip / left_air, 0.25, 3.0)

## Both feet land: a ring of shavings (on snow, a puff).
func _landing_spray() -> void:
	for i in _feet.size():
		var at: Vector3 = _foot(i)[0]
		if walking:
			_burst(at, up, 8, 1.3, 70.0)
		else:
			_burst(at, up * 0.4 + vel.normalized() * 0.6, 22, 2.6 + vel.length() * 0.2, 80.0)


static var _flake_mesh: QuadMesh


static func _flakes() -> QuadMesh:
	if _flake_mesh:
		return _flake_mesh
	var tex := GradientTexture2D.new()
	tex.width = 32
	tex.height = 32
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.75))
	tex.gradient = g
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = tex
	m.vertex_color_use_as_albedo = true
	_flake_mesh = QuadMesh.new()
	_flake_mesh.size = Vector2(0.06, 0.06)
	_flake_mesh.material = m
	return _flake_mesh


# --- launch stars (see CLAUDE.md, "Decision: the galaxy") ----------------------------------------

const LAUNCH_PULL := 0.3           # seconds being drawn into the star's middle
const LAUNCH_WIND := 0.45          # seconds winding up (spinning on the star)
const LAUNCH_SPEED := 26.0         # metres a second along the flight, roughly
const BELLY_WIDTH := 0.34         # the belly's line in the ice (m)
const SEAT_LIFT := 0.14           # a sled's deck over the ground (m)


## Into a launch star at `pad`: drawn in, a wind-up, then a flight along a smooth arc to `to` on
## body `to_body`, where gravity switches over. The stick does nothing until it lands.
func launch(pad: Vector3, to: Vector3, to_body: int) -> void:
	var from_up := (pad - Worlds.centre(body)).normalized()
	var to_up := (to - Worlds.centre(to_body)).normalized()
	var h := pad.distance_to(to) * 0.42
	_flight = {"pull_from": position, "pad": pad, "to": to, "body": to_body, "from_up": from_up,
		"to_up": to_up, "c1": pad + from_up * h, "c2": to + to_up * h, "t": 0.0,
		"fly": pad.distance_to(to) / LAUNCH_SPEED + 0.8}
	height = 0.0
	rise = 0.0
	_enter(Mode.LAUNCH, "spin")


## The way the flight goes overall (for the camera).
func flight_dir() -> Vector3:
	if _flight.is_empty():
		return travel()
	return ((_flight["to"] as Vector3) - (_flight["pad"] as Vector3)).normalized()


func _bez(e: float) -> Vector3:
	var a: Vector3 = _flight["pad"]
	var b: Vector3 = _flight["c1"]
	var c: Vector3 = _flight["c2"]
	var d: Vector3 = _flight["to"]
	var u := 1.0 - e
	return a * u * u * u + b * 3.0 * u * u * e + c * 3.0 * u * e * e + d * e * e * e


func _launch_step(delta: float) -> void:
	var f := _flight
	f["t"] = float(f["t"]) + delta
	var t: float = f["t"]
	var flying := t > LAUNCH_PULL + LAUNCH_WIND
	if t <= LAUNCH_PULL:
		position = (f["pull_from"] as Vector3).lerp(f["pad"], smoothstep(0.0, 1.0, t / LAUNCH_PULL))
		vel = Vector3.ZERO
		_spin_vis += delta * 6.0
	elif not flying:
		position = f["pad"]
		_spin_vis += delta * lerpf(6.0, 16.0, (t - LAUNCH_PULL) / LAUNCH_WIND)
	else:
		var u := clampf((t - LAUNCH_PULL - LAUNCH_WIND) / float(f["fly"]), 0.0, 1.0)
		var e := u * u * (3.0 - 2.0 * u) * 0.5 + u * 0.5      # a little slower off and onto the stars
		var p := _bez(e)
		vel = (p - position) / maxf(delta, 0.001)
		position = p
		up = (f["from_up"] as Vector3).slerp(f["to_up"], smoothstep(0.1, 0.9, u)).normalized()
		_spin_vis += delta * 16.0
		if u >= 1.0:
			_land_flight()
			return
	var flat := vel - up * vel.dot(up)
	if flat.length() > 0.5:
		fwd = flat.normalized()
	else:
		fwd = (fwd - up * fwd.dot(up)).normalized()
	_trail.emitting = flying
	tree.advance(delta)
	tree.get_root_motion_rotation()                  # (the spin is the whole body turning instead)
	_apply_transform(delta)
	_cloth_step()


## Down on the new planetoid: gravity is its now; it drops the last bit and lands like a hop.
func _land_flight() -> void:
	var f := _flight
	body = f["body"]
	up = f["to_up"]
	position = Worlds.centre(body) + up * (Worlds.radius(body) + 0.3)
	var flat := vel - up * vel.dot(up)
	fwd = flat.normalized() if flat.length() > 0.3 else fwd
	vel = flat.limit_length(4.0)
	_spin_vis = 0.0
	_trail.emitting = false
	_flight = {}
	_ground_r = 0.0
	_ground_rate = 0.0
	backward = false
	walking = false
	_jump = "hop"
	chain = 0
	height = 0.3
	rise = -1.0
	_enter(Mode.AIR, "hop_air")
	trick.emit("launch", true)
	_follow_ground()
	_apply_transform(0.0)


## The sparkly trail behind a flight (world space).
func _make_trail() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 70
	p.lifetime = 0.9
	p.local_coords = false
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.25
	p.position = Vector3(0, 0.5, 0)
	p.spread = 180.0
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 0.8
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.8
	p.scale_amount_max = 2.0
	var fade := Curve.new()
	fade.add_point(Vector2(0, 1))
	fade.add_point(Vector2(1, 0))
	p.scale_amount_curve = fade
	p.color = Color(1.0, 0.92, 0.6)
	var q := QuadMesh.new()
	q.size = Vector2(0.22, 0.22)
	q.material = SpinFx.mat("star")       # the shared star sparkle (drawn once at load)
	p.mesh = q
	return p



# --- online (see CLAUDE.md, "Decision: the online arena") ---------------------------------------

## Bytes of one penguin's state in the arena's packets (the server checks the same number).
const NET_BYTES := 26
## How far behind the newest state a puppet is drawn (seconds), so there are two to go between.
const NET_DELAY := 0.12
## Every looping and one-shot state, by number in the packets.
static var NET_CLIPS: Array = ["fwd", "back", "walk"] + SkaterAnim.SHOTS + SkaterAnim.LATE

## Another player's penguin (or a CPU one another game runs): moved by the states that come in.
var puppet := false
var _snaps: Array = []             # [time, position, fwd, vel, height, mode, clip, flags, steer, stride]


## This penguin's state for the arena, after its id byte.
func net_state(id: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(NET_BYTES)
	b[0] = id
	b[1] = (1 if backward else 0) | (2 if walking else 0) | (4 if on_ice else 0) | (body << 3)
	b[2] = mode
	b[3] = maxi(NET_CLIPS.find(_clip), 0)
	for i in 3:
		b.encode_s16(4 + i * 2, clampi(roundi(position[i] * 100.0), -32767, 32767))
		b.encode_s16(10 + i * 2, clampi(roundi(fwd[i] * 32000.0), -32767, 32767))
		b.encode_s16(16 + i * 2, clampi(roundi(vel[i] * 100.0), -32767, 32767))
	b.encode_s16(22, clampi(roundi(height * 1000.0), -32767, 32767))
	b.encode_s8(24, clampi(roundi(steer * 127.0), -127, 127))
	b[25] = clampi(roundi(stride * 255.0), 0, 255)
	if mode == Mode.SLED and sled >= 0:
		b[25] = 128 + sled * 4 + seat   # (a rider sends its sled and seat where the stride was)
	return b


## A state for this puppet, from a packet at byte `at` (its id byte).
func net_take(data: PackedByteArray, at: int, time: float) -> void:
	var p := Vector3()
	var f := Vector3()
	var v := Vector3()
	for i in 3:
		p[i] = data.decode_s16(at + 4 + i * 2) / 100.0
		f[i] = data.decode_s16(at + 10 + i * 2) / 32000.0
		v[i] = data.decode_s16(at + 16 + i * 2) / 100.0
	_snaps.append([time, p, f.normalized() if f.length() > 0.01 else fwd, v, data.decode_s16(at + 22) / 1000.0,
		data[at + 2], data[at + 3], data[at + 1], data.decode_s8(at + 24) / 127.0, data[at + 25] / 255.0])
	while _snaps.size() > 12:
		_snaps.pop_front()
	if _snaps.size() == 1:
		visible = true


## A puppet's step: drawn NET_DELAY behind the newest state, between the two either side of
## then (sliding round the sphere), carried on by its speed for a moment if states stop coming;
## its clips, trails and shavings run here the same as a penguin played in this game.
func puppet_step(delta: float, time: float) -> void:
	if _snaps.is_empty():
		visible = false
		return
	var t := time - NET_DELAY
	var a: Array = _snaps[0]
	var b: Array = _snaps[0]
	for s in _snaps:
		if s[0] <= t:
			a = s
			b = s
		else:
			b = s
			break
	var k := 0.0
	if b != a:
		k = clampf((t - a[0]) / maxf(b[0] - a[0], 0.001), 0.0, 1.0)
	var p: Vector3 = (a[1] as Vector3).lerp(b[1], k)
	var f: Vector3 = (a[2] as Vector3).slerp(b[2], k) if (a[2] as Vector3).dot(b[2]) > -0.99 else (b[2] if k > 0.5 else a[2])
	vel = (a[3] as Vector3).lerp(b[3], k)
	if b == a and t > a[0]:
		p += vel * minf(t - a[0], 0.25)            # no newer state yet: carry on a little
	var h := lerpf(a[4], b[4], k)
	var s: Array = b if k > 0.5 else a
	var new_mode: int = s[5]
	if mode == Mode.AIR and new_mode == Mode.LAND:
		_landing_spray()
		fx.jump("land", 1.0)
	elif new_mode == Mode.AIR and mode != Mode.AIR:
		fx.jump("air")
	if mode == Mode.AIR and h < height and _puppet_rising:
		fx.jump("apex", 1.0)
	_puppet_rising = mode == Mode.AIR and h >= height
	if new_mode == Mode.SPIN_ATTACK and mode != Mode.SPIN_ATTACK:
		fx.play()
	mode = new_mode as Mode
	var flags: int = s[7]
	backward = flags & 1 != 0
	walking = flags & 2 != 0
	on_ice = flags & 4 != 0
	body = clampi(flags >> 3, 0, Worlds.BODIES.size() - 1)
	steer = lerpf(a[8], b[8], k)
	stride = lerpf(a[9], b[9], k)
	if mode == Mode.SLED:
		var code := roundi((s[9] as float) * 255.0) - 128
		sled = code >> 2 if code >= 0 else -1
		seat = code & 3 if code >= 0 else -1
		stride = 0.0
	else:
		sled = -1
		seat = -1
	var clip: int = s[6]
	if clip < NET_CLIPS.size():
		_set_state(NET_CLIPS[clip])
	var centre := Worlds.centre(Worlds.nearest(p) if mode == Mode.LAUNCH else body)
	up = (p - centre).normalized()
	_spin_vis = _spin_vis + delta * 14.0 if mode == Mode.LAUNCH else 0.0
	_trail.emitting = mode == Mode.LAUNCH
	fwd = (f - up * f.dot(up)).normalized()
	height = maxf(h, 0.0)
	if mode == Mode.LAUNCH:
		position = p
	else:
		var ra := ((a[1] as Vector3) - centre).length()
		var rb := ((b[1] as Vector3) - centre).length()
		position = centre + up * lerpf(ra, rb, k)  # (the height is in it already)
	_animate(delta)
	tree.advance(delta * (turn_rate if clip < NET_CLIPS.size() and NET_CLIPS[clip].begins_with("turn_") else 1.0))
	tree.get_root_motion_rotation()              # (its turns come in with the states)
	_apply_transform(delta)
	if mode != Mode.SLED:
		_feet_step(delta)
	_cloth_step()
