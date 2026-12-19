extends SceneTree
## Prints the root motion each one-shot clip gives in total (degrees of yaw), to check that
## the root bone's turns come through as root motion.
##   godot --headless --path . --audio-driver Dummy -s res://tests/root_motion_probe.gd

var model: Node3D


func _initialize() -> void:
	model = (load("res://models/penguin/penguin_skater.glb") as PackedScene).instantiate()
	root.add_child(model)


var _done := false


func _process(_d: float) -> bool:
	if _done:
		return true
	_done = true
	var player: AnimationPlayer = model.get_node("AnimationPlayer")
	var a := player.get_animation("stop")
	for t in a.get_track_count():
		if String(a.track_get_path(t)).ends_with(":root"):
			print("stop root track ", a.track_get_path(t), " type ", a.track_get_type(t), " keys ", a.track_get_key_count(t),
				" last ", a.track_get_key_value(t, a.track_get_key_count(t) - 1))
	var tree := SkaterAnim.build(model)
	for clip in ["turn_fb", "stop", "axel_air", "toe_loop_air", "spin_in", "spin_out"]:
		tree.set("parameters/state/transition_request", "fwd")
		for i in 30:
			tree.advance(1.0 / 60.0)
		tree.set("parameters/state/transition_request", clip)
		var total := 0.0
		for i in 80:
			tree.advance(1.0 / 60.0)
			var q := tree.get_root_motion_rotation()
			if q.w < 0.0:
				q = -q
			total += 2.0 * atan2(q.y, q.w)
		print("%s yaw %.1f deg" % [clip, rad_to_deg(total)])
	quit()
	return true
