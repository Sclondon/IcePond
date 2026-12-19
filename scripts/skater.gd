class_name Skater
extends Node3D
## The skating penguin on the planetoid (see CLAUDE.md, "Decision: skating on a planetoid").
##
## Up is always away from the planet's centre. The skater keeps its own facing (fwd) and
## velocity in the ground's tangent plane and carries both over the curve each step by the
## turn from the old up to the new one (parallel transport, no look_at). Its height comes
## from a ray to the ground's collision mesh, so banks and bumps lift it.
##
## On the blade: velocity is pulled towards the way the skates point (grip), so carving turns
## the speed instead of scrubbing it; pushes come in pulses with the stride clip; coasting
## loses a little; snow drags far more than ice. Turn-arounds, stops, jumps and spins play
## Blender clips whose root turns are read back as root motion.

signal fell

enum Mode { SKATE, TURN, STOP, TAKEOFF, AIR, LAND, SPIN_IN, SPIN, SPIN_OUT, FALL, SIT, GET_UP }

@export_group("Speed")
## Top speed forward and backward on ice (m/s), and on snow.
@export var top_forward := 9.0
@export var top_backward := 6.0
@export var top_snow := 4.5
## How hard each push of the stride drives forward (m/s^2 at its peak).
@export var push := 5.5
## Losses while coasting on ice: steady (m/s^2) and with the square of speed.
@export var coast_drag := 0.22
@export var air_drag := 0.012
## Steady loss on snow (m/s^2).
@export var snow_drag := 2.4
@export_group("Turning")
## How fast it turns at full stick, slow and at top speed (radians a second): wide carves fast.
@export var turn_slow := 2.6
@export var turn_fast := 1.25
## How quickly speed swings round to where the blades point (per second): ice and snow.
@export var grip_ice := 9.0
@export var grip_snow := 6.0
## Share of speed a full carve costs each second at top speed.
@export var carve_cost := 0.05
## How far the body rolls into a carve, on top of the clip's own lean (degrees).
@export var extra_lean := 10.0
@export_group("Moves")
## Hockey stop deceleration (m/s^2) and the least speed it needs.
@export var stop_decel := 15.0
@export var stop_min_speed := 1.2
## A spin keeps going while the button is held, at least and at most this long (seconds).
@export var spin_min := 1.0
@export var spin_max := 6.0
## Hitting a tree faster than this (m/s, straight at it) knocks the skater over.
@export var fall_speed := 3.5

const MODEL_LIFT := 0.775          # the blades' edge is this far below the model's origin
const STATE_OF := {Mode.SKATE: "", Mode.TURN: "", Mode.STOP: "", Mode.TAKEOFF: "", Mode.AIR: "",
	Mode.LAND: "", Mode.SPIN_IN: "spin_in", Mode.SPIN: "spin", Mode.SPIN_OUT: "spin_out",
	Mode.FALL: "fall", Mode.SIT: "fall", Mode.GET_UP: "get_up"}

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
var _phase := 0.0
var _moving := 0.0
var _lean := 0.0
var _roll := 0.0
var _turn_goal := Vector3.ZERO
var _spray: CPUParticles3D
var _was_on_ground := true

const BODY := preload("res://models/penguin/penguin_gentoo.png")
const CLOTHES := preload("res://models/penguin/penguin_clothes_albedo.png")
const CEL := preload("res://shaders/penguin_cel.gdshader")


func _ready() -> void:
	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	model = (load("res://models/penguin/penguin_skater.glb") as PackedScene).instantiate()
	model.position.y = MODEL_LIFT
	visual.add_child(model)
	_dress()
	tree = SkaterAnim.build(model)
	_skeleton = model.get_node("penguin_rig/Skeleton3D")
	_feet = [_skeleton.find_bone("foot_r"), _skeleton.find_bone("foot_l")]
	_spray = _make_spray()
	add_child(_spray)
	_set_state("fwd")


func _dress() -> void:
	var skel := model.get_node("penguin_rig/Skeleton3D")
	var body_mat := _cel(BODY, false)
	(skel.get_node("penguin") as MeshInstance3D).set_surface_override_material(0, body_mat)
	var scarf := _cel(CLOTHES, true)
	(skel.get_node("scarf") as MeshInstance3D).set_surface_override_material(0, scarf)


func _cel(tex: Texture2D, clothes: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = CEL
	m.set_shader_parameter(&"albedo_tex", tex)
	m.set_shader_parameter(&"pattern_kind", 0)
	m.set_shader_parameter(&"primary_col", Color(0.88, 0.26, 0.24))
	m.set_shader_parameter(&"accent_col", Color(0.98, 0.84, 0.28))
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


func _make_spray() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = 60
	p.lifetime = 0.5
	p.local_coords = false
	p.mesh = QuadMesh.new()
	(p.mesh as QuadMesh).size = Vector2(0.09, 0.09)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.92, 0.97, 1.0, 0.85)
	m.vertex_color_use_as_albedo = true
	p.mesh.surface_set_material(0, m)
	p.direction = Vector3(0, 1, 0)
	p.spread = 50.0
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 3.2
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.9))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = fade
	return p


## Puts the skater on the planet at a point, facing a way (both made tangent).
func place(point: Vector3, facing: Vector3) -> void:
	up = point.normalized()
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
	_mode_time += delta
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

	match mode:
		Mode.SKATE:
			if pressed.get("jump", false):
				_start_jump()
			elif pressed.get("spin", false):
				_enter(Mode.SPIN_IN, "spin_in")
			elif pressed.get("turn", false):
				_enter(Mode.TURN, "turn_bf" if backward else "turn_fb")
				_turn_goal = -fwd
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
				if vel.length() > 0.6:
					_spray_at(0.9)
			if _mode_time >= _mode_len:
				backward = false
				_skate()
		Mode.TAKEOFF:
			if _mode_time >= _mode_len:
				var air_len := SkaterAnim.length(model, _jump + "_air")
				rise = Planet.GRAVITY * air_len * 0.5
				height = 0.01
				_enter(Mode.AIR, _jump + "_air")
		Mode.AIR:
			pass
		Mode.LAND:
			if _mode_time >= _mode_len:
				backward = true
				if spd > 0.5:
					fwd = -vel.normalized()
				_skate()
		Mode.SPIN_IN:
			vel = vel.move_toward(Vector3.ZERO, 2.0 * delta)
			if _mode_time >= _mode_len:
				_enter(Mode.SPIN, "spin")
		Mode.SPIN:
			vel = vel.move_toward(Vector3.ZERO, 3.0 * delta)
			if (_mode_time >= spin_min and not held.get("spin", false)) or _mode_time >= spin_max:
				_enter(Mode.SPIN_OUT, "spin_out")
		Mode.SPIN_OUT:
			vel = vel.move_toward(Vector3.ZERO, 2.0 * delta)
			if _mode_time >= _mode_len:
				backward = false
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

	if mode == Mode.SKATE:
		_skate_step(delta, mag, ang)
	elif mode == Mode.AIR or mode == Mode.TAKEOFF or mode == Mode.LAND or mode == Mode.TURN:
		vel = vel.move_toward(Vector3.ZERO, (0.1 if on_ice else snow_drag * 0.5) * delta)

	_animate(delta)
	tree.advance(delta)
	_root_motion()
	_move(delta)
	_bump_obstacles()
	_apply_transform(delta)
	_scratch_ice()


func _skate() -> void:
	mode = Mode.SKATE
	_mode_time = 0.0
	_set_state("back" if backward else "fwd")


func _enter(m: Mode, clip: String) -> void:
	mode = m
	_mode_time = 0.0
	_mode_len = SkaterAnim.length(model, clip)
	_set_state(clip)


func _set_state(state: String) -> void:
	if state == _clip:
		return
	_clip = state
	tree.set("parameters/state/transition_request", state)


func _start_jump() -> void:
	if not backward:
		_jump = "axel"
	elif absf(steer) > 0.35:
		_jump = "salchow"
	else:
		_jump = "toe_loop"
	_enter(Mode.TAKEOFF, _jump + "_takeoff")


func _skate_step(delta: float, mag: float, ang: float) -> void:
	var spd := vel.length()
	var top := (top_backward if backward else top_forward) if on_ice else top_snow
	var k := clampf(spd / top_forward, 0.0, 1.0)
	# turn the blades, and the speed with them
	var rate := lerpf(turn_slow, turn_fast, k) * steer
	if spd < 1.0:
		rate = clampf(ang, -1.0, 1.0) * 3.0 * mag      # nearly still: just turn on the spot
	fwd = fwd.rotated(up, rate * delta).normalized()
	var trav := travel()
	var grip := grip_ice if on_ice else grip_snow
	vel = vel.lerp(trav * spd, 1.0 - exp(-grip * delta))
	# pushing: strides when the stick is held roughly the way it's going
	var pushing := mag > 0.3 and absf(ang) < 1.3 and spd < top
	stride = move_toward(stride, 1.0 if pushing else 0.0, delta * (3.0 if pushing else 1.6))
	var cycle := lerpf(1.0, 1.3, k)
	_phase = fmod(_phase + delta * cycle, 1.0)
	var half := fmod(_phase, 0.5)
	var pulse := sin(PI * half / 0.4) if half < 0.4 else 0.0
	var gain := push * stride * pulse * (1.0 - clampf(spd / top, 0.0, 1.0) * 0.6)
	if spd < 0.2 and pushing:
		vel = trav * 0.2
	vel += trav * gain * delta
	if stride > 0.3 and pulse > 0.5 and spd > 1.5:
		_spray_at(0.15)
	# losses
	var loss := (coast_drag + air_drag * spd * spd) if on_ice else snow_drag
	loss += carve_cost * absf(steer) * spd * k
	if spd > top:
		loss += (spd - top) * 1.5
	vel = vel.move_toward(Vector3.ZERO, loss * delta)


func _animate(delta: float) -> void:
	var spd := vel.length()
	_moving = move_toward(_moving, 1.0 if spd > 0.6 or stride > 0.2 else 0.0, delta * 2.5)
	var k := 0.35 + 0.65 * clampf(spd / 4.0, 0.0, 1.0)
	var lean_goal := -steer * k if not backward else steer * k
	_lean = move_toward(_lean, lean_goal, delta * 3.0)
	tree.set("parameters/f_move/blend_amount", _moving)
	tree.set("parameters/f_push/blend_amount", stride)
	tree.set("parameters/b_push/blend_amount", stride)
	tree.set("parameters/f_lean/blend_position", _lean)
	tree.set("parameters/b_lean/blend_position", _lean)
	var rate := lerpf(1.0, 1.3, clampf(spd / top_forward, 0.0, 1.0))
	tree.set("parameters/f_rate/scale", rate)
	tree.set("parameters/b_rate/scale", rate)
	var roll_goal := deg_to_rad(extra_lean) * steer * clampf(spd / 5.0, 0.0, 1.0) if mode == Mode.SKATE else 0.0
	if backward:
		roll_goal = -roll_goal      # its travel's left is its own right
	_roll = lerpf(_roll, roll_goal, 1.0 - exp(-6.0 * delta))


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
		rise -= Planet.GRAVITY * delta
		if height <= 0.0:
			height = 0.0
			rise = 0.0
			if mode == Mode.AIR:
				_enter(Mode.LAND, _jump + "_land")
				_spray_at(1.0)
	# along the ground, carried over the curve
	var p := position + vel * delta
	var new_up := p.normalized()
	var carry := Quaternion(up, new_up) if up.dot(new_up) < 0.9999999 else Quaternion.IDENTITY
	fwd = (carry * fwd)
	vel = (carry * vel)
	_turn_goal = carry * _turn_goal
	up = new_up
	fwd = (fwd - up * fwd.dot(up)).normalized()
	vel -= up * vel.dot(up)
	position = p
	_follow_ground()


func _follow_ground() -> void:
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	var r := Planet.R_ICE
	if space:
		var q := PhysicsRayQueryParameters3D.create(up * (Planet.R_ICE + 6.0), up * (Planet.R_ICE - 3.0))
		q.collision_mask = 1
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			r = (hit["position"] as Vector3).length()
	on_ice = Planet.inside_pond(up * r) > 0.25
	position = up * (r + height)


func _bump_obstacles() -> void:
	for o in obstacles:
		var at: Vector3 = o["at"]
		var rad: float = o["radius"] + 0.35
		var d := position - at
		d -= up * d.dot(up)
		var dist := d.length()
		if dist < rad and dist > 0.0001:
			var n := d / dist
			position += n * (rad - dist)
			var into := -vel.dot(n)
			if into > 0.0:
				if into > fall_speed and grounded() and mode == Mode.SKATE:
					vel = (vel + n * into * 1.3) * 0.35
					_enter(Mode.FALL, "fall")
					fell.emit()
				else:
					vel += n * into


func _apply_transform(_delta: float) -> void:
	var r := fwd.cross(up).normalized()
	global_transform = Transform3D(Basis(r, up, -fwd), position)
	visual.transform = Transform3D(Basis(Vector3.BACK, _roll), Vector3.ZERO)


func _spray_at(strength: float) -> void:
	_spray.global_position = global_position + up * 0.05
	_spray.direction = Vector3(0, 1, 0)
	_spray.gravity = -up * 6.0
	_spray.speed_scale = 0.6 + 0.6 * clampf(strength, 0.0, 1.0)
	_spray.emitting = true
	_spray_off = 0.12


var _spray_off := 0.0


func _process(delta: float) -> void:
	if _spray_off > 0.0:
		_spray_off -= delta
		if _spray_off <= 0.0:
			_spray.emitting = false


## Each blade on the ice marks it, harder in a stop.
func _scratch_ice() -> void:
	if not scratch.is_valid() or not on_ice or height > 0.02:
		return
	var spd := vel.length()
	if spd < 0.4:
		return
	var strength := 1.0 if mode == Mode.STOP else 0.45
	for i in _feet.size():
		var pose := _skeleton.global_transform * _skeleton.get_bone_global_pose(_feet[i])
		var foot := pose.origin
		var lift := (foot - position).dot(up) - (MODEL_LIFT - 0.563)
		scratch.call(i, foot - up * (foot - position).dot(up), strength if lift < 0.03 else 0.0)
