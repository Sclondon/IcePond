class_name SkaterAnim
## Builds the skater's AnimationTree (see CLAUDE.md, "Decision: skating clips"):
##
##   output <- state (AnimationNodeTransition, cross-fades every change)
##     "fwd"  <- f_move  Blend2(idle, f_push)
##                         f_push  Blend2(f_lean, f_rate(stride))   f_lean BlendSpace1D(carve_l, glide, carve_r)
##     "back" <- b_push  Blend2(b_lean, b_rate(back_stride))       b_lean BlendSpace1D(back_carve_l, back_glide, back_carve_r)
##     "walk" <- w_rate TimeScale(w_speed)  w_speed BlendSpace1D(snow_idle, waddle, waddle_run) by speed
##     one input per one-shot clip (turns, stops, jumps, spins, the fall), restarted each time.
##
## The root bone's turns come out as root motion (root_motion_track): the skater reads them
## and turns itself, so a turn-around or an axel's 1.5 turns end facing the right way.
## The toe loop and salchow clips are retired (still in the model, not used): every ice jump is
## an axel now, chained single, double, triple (the user's call).

const LOOPS := ["idle", "glide", "stride", "carve_l", "carve_r", "back_glide", "back_stride",
	"back_carve_l", "back_carve_r", "spin", "snow_idle", "waddle", "waddle_run", "hop_air"]
const SHOTS := ["turn_fb", "turn_bf", "stop", "stop_back",
	"axel_takeoff", "axel_air", "axel_land", "axel2_takeoff", "axel2_air", "axel2_land",
	"axel3_takeoff", "axel3_air", "axel3_land", "hop_takeoff", "hop_air", "hop_land",
	"spin_in", "spin", "spin_out", "fall", "get_up"]
## Speeds (m/s) at which the waddle clips play whole: still, walking, running.
const WALK_POINTS := {"snow_idle": 0.0, "waddle": 1.6, "waddle_run": 3.0}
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
	var f_lean := AnimationNodeBlendSpace1D.new()
	f_lean.min_space = -1.0
	f_lean.max_space = 1.0
	f_lean.add_blend_point(_clip("carve_l"), -1.0, -1, "carve_l")
	f_lean.add_blend_point(_clip("glide"), 0.0, -1, "glide")
	f_lean.add_blend_point(_clip("carve_r"), 1.0, -1, "carve_r")
	bt.add_node("f_lean", f_lean)
	bt.add_node("f_stride", _clip("stride"))
	bt.add_node("f_rate", AnimationNodeTimeScale.new())
	bt.connect_node("f_rate", 0, "f_stride")
	bt.add_node("f_push", AnimationNodeBlend2.new())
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
	bt.add_node("b_stride", _clip("back_stride"))
	bt.add_node("b_rate", AnimationNodeTimeScale.new())
	bt.connect_node("b_rate", 0, "b_stride")
	bt.add_node("b_push", AnimationNodeBlend2.new())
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
	# every state
	var state := AnimationNodeTransition.new()
	state.xfade_time = XFADE
	var names: Array[String] = ["fwd", "back", "walk"]
	names.append_array(SHOTS)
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
