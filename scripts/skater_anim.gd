class_name SkaterAnim
## Builds the skater's AnimationTree (see CLAUDE.md, "Decision: skating clips"):
##
##   output <- state (AnimationNodeTransition, cross-fades every change)
##     "fwd"  <- f_move  Blend2(idle, f_push)
##                         f_push  Blend2(f_lean, f_rate(f_stride))
##                           f_lean   BlendSpace2D: lean x (carve_l, glide, carve_r) by tuck y (tuck_l, tuck, tuck_r)
##                           f_stride BlendSpace1D(stride, stride_fast) by speed, time-scaled to the cadence
##     "back" <- b_push  Blend2(b_lean, b_rate(back_stride))       b_lean BlendSpace1D(back_carve_l, back_glide, back_carve_r)
##     "walk" <- w_rate TimeScale(w_speed)  w_speed BlendSpace1D(snow_idle, waddle, waddle_run) by speed
##     one input per one-shot clip (turns, stops, jumps, spins, the fall), restarted each time.
##
## The root bone's turns come out as root motion (root_motion_track): the skater reads them
## and turns itself, so a turn-around or an axel's 1.5 turns end facing the right way.
## The toe loop and salchow clips are retired (still in the model, not used): every ice jump is
## an axel now, chained single, double, triple (the user's call).

const LOOPS := ["idle", "glide", "stride", "stride_fast", "tuck", "tuck_l", "tuck_r", "carve_l", "carve_r", "back_glide", "back_stride",
	"back_carve_l", "back_carve_r", "spin", "snow_idle", "waddle", "waddle_run", "hop_air", "belly", "belly_l", "belly_r", "sled_sit", "stride_dig", "back_dig", "back_cross_l", "back_cross_r"]
const SHOTS := ["turn_fb", "turn_bf", "stop", "stop_back",
	"axel_takeoff", "axel_air", "axel_land", "axel2_takeoff", "axel2_air", "axel2_land",
	"axel3_takeoff", "axel3_air", "axel3_land", "hop_takeoff", "hop_air", "hop_land",
	"spin_in", "spin", "spin_out", "fall", "get_up", "spin_attack", "card_show", "belly_dive", "belly_up"]
## Looping states after the one-shots: the belly slide (leaning by `b_turn`) and riding a sled.
const LATE := ["belly", "sled"]
## Each waddle clip's own walking speed (m/s): how fast its standing foot slides back under the
## body (printed by tools/build_skater.py as WADDLE SPEEDS). The blend space is by the clip
## speeds scaled to where the game walks and runs; w_rate plays it at real speed / clip speed.
const WADDLE_SPEED := 0.66
const WADDLE_RUN_SPEED := 1.20
const WALK_POINTS := {"snow_idle": 0.0, "waddle": 1.1, "waddle_run": 2.0}
## Seconds a change of state takes to blend.
const XFADE := 0.12


static func _clip(name: String) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = name
	return a


static func build(model: Node3D) -> AnimationTree:
	var player: AnimationPlayer = model.get_node("AnimationPlayer")
	for clip in player.get_animation_list():
		player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR if LOOPS.has(String(clip)) else Animation.LOOP_NONE
	var bt := AnimationNodeBlendTree.new()
	# forward
	# coasting: x is the lean into a turn (-1 left .. 1 right), y how tucked (0 upright .. 1 tucked)
	var f_lean := AnimationNodeBlendSpace2D.new()
	f_lean.min_space = Vector2(-1, 0)
	f_lean.max_space = Vector2(1, 1)
	f_lean.sync = true
	for p in [["carve_l", -1, 0], ["glide", 0, 0], ["carve_r", 1, 0], ["tuck_l", -1, 1], ["tuck", 0, 1], ["tuck_r", 1, 1]]:
		f_lean.add_blend_point(_clip(p[0]), Vector2(p[1], p[2]), -1, p[0])
	bt.add_node("f_lean", f_lean)
	# striding: short quick pushes slow, long deep ones at speed (same timing, blended in step)
	var f_stride := AnimationNodeBlendSpace1D.new()
	f_stride.min_space = -1.0        # -1: the run-up digs (by effort), 0 stride, 1 the long fast stride
	f_stride.max_space = 1.0
	f_stride.sync = true
	f_stride.add_blend_point(_clip("stride_dig"), -1.0, -1, "stride_dig")
	f_stride.add_blend_point(_clip("stride"), 0.0, -1, "stride")
	f_stride.add_blend_point(_clip("stride_fast"), 1.0, -1, "stride_fast")
	bt.add_node("f_stride", f_stride)
	bt.add_node("f_rate", AnimationNodeTimeScale.new())
	bt.connect_node("f_rate", 0, "f_stride")
	var f_push := AnimationNodeBlend2.new()
	f_push.sync = true                  # the stride keeps time while coasting, so pushes stay in step
	bt.add_node("f_push", f_push)
	bt.connect_node("f_push", 0, "f_lean")
	bt.connect_node("f_push", 1, "f_rate")
	bt.add_node("f_idle", _clip("idle"))
	bt.add_node("f_move", AnimationNodeBlend2.new())
	bt.connect_node("f_move", 0, "f_idle")
	bt.connect_node("f_move", 1, "f_push")
	# backward
	var b_lean := AnimationNodeBlendSpace1D.new()
	b_lean.min_space = -1.0
	b_lean.max_space = 1.0
	b_lean.add_blend_point(_clip("back_carve_l"), -1.0, -1, "back_carve_l")
	b_lean.add_blend_point(_clip("back_glide"), 0.0, -1, "back_glide")
	b_lean.add_blend_point(_clip("back_carve_r"), 1.0, -1, "back_carve_r")
	bt.add_node("b_lean", b_lean)
	# backward pushes: x crossovers into a turn (-1 its left .. 1 its right), y the run-up digs (-1) .. C-cuts (0)
	var b_stride := AnimationNodeBlendSpace2D.new()
	b_stride.min_space = Vector2(-1, -1)
	b_stride.max_space = Vector2(1, 0)
	b_stride.sync = true
	for p in [["back_dig", 0, -1], ["back_stride", 0, 0], ["back_cross_l", -1, 0], ["back_cross_r", 1, 0]]:
		b_stride.add_blend_point(_clip(p[0]), Vector2(p[1], p[2]), -1, p[0])
	bt.add_node("b_stride", b_stride)
	bt.add_node("b_rate", AnimationNodeTimeScale.new())
	bt.connect_node("b_rate", 0, "b_stride")
	var b_push := AnimationNodeBlend2.new()
	b_push.sync = true
	bt.add_node("b_push", b_push)
	bt.connect_node("b_push", 0, "b_lean")
	bt.connect_node("b_push", 1, "b_rate")
	# waddling on snow
	var w_speed := AnimationNodeBlendSpace1D.new()
	w_speed.min_space = 0.0
	w_speed.max_space = 4.0
	w_speed.sync = true
	for clip in WALK_POINTS:
		w_speed.add_blend_point(_clip(clip), WALK_POINTS[clip], -1, clip)
	bt.add_node("w_speed", w_speed)
	bt.add_node("w_rate", AnimationNodeTimeScale.new())
	bt.connect_node("w_rate", 0, "w_speed")
	# on its belly: leaning into a turn
	var belly := AnimationNodeBlendSpace1D.new()
	belly.min_space = -1.0
	belly.max_space = 1.0
	belly.sync = true
	for p in [["belly_r", -1.0], ["belly", 0.0], ["belly_l", 1.0]]:
		belly.add_blend_point(_clip(p[0]), p[1], -1, p[0])
	bt.add_node("b_turn", belly)
	bt.add_node("sled_sit", _clip("sled_sit"))
	# every state
	var state := AnimationNodeTransition.new()
	state.xfade_time = XFADE
	var names: Array[String] = ["fwd", "back", "walk"]
	names.append_array(SHOTS)
	names.append_array(LATE)
	state.input_count = names.size()
	for i in names.size():
		state.set_input_name(i, names[i])
		state.set_input_reset(i, true)
	bt.add_node("state", state)
	bt.connect_node("state", 0, "f_move")
	bt.connect_node("state", 1, "b_push")
	bt.connect_node("state", 2, "w_rate")
	for i in SHOTS.size():
		var n: String = "s_" + SHOTS[i]
		bt.add_node(n, _clip(SHOTS[i]))
		bt.connect_node("state", i + 3, n)
	bt.connect_node("state", SHOTS.size() + 3, "b_turn")
	bt.connect_node("state", SHOTS.size() + 4, "sled_sit")
	bt.connect_node("output", 0, "state")

	var tree := AnimationTree.new()
	tree.name = "AnimationTree"
	model.add_child(tree)
	tree.tree_root = bt
	tree.anim_player = tree.get_path_to(player)
	tree.root_node = tree.get_path_to(model)
	tree.root_motion_track = NodePath("penguin_rig/Skeleton3D:root")
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.active = true
	return tree


## A clip's length in seconds.
static func length(model: Node3D, clip: String) -> float:
	return (model.get_node("AnimationPlayer") as AnimationPlayer).get_animation(clip).length
