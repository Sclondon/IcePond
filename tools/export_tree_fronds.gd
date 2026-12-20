extends SceneTree
## Writes every tree variant's fronds (full and low) to models/trees/pine_fronds.json, in Godot's axes, for
## tools/build_trees.py to fit the snow caps to. Run after changing DecoratedTree.pine_for:
##   godot --headless --path . --audio-driver Dummy -s res://tools/export_tree_fronds.gd


func _initialize() -> void:
	var out := {}
	for which in 3:
		var entry := {}
		for cheap in [false, true]:
			var pine := DecoratedTree.pine_for(which, cheap)
			var tiers := {}
			var leader := []
			var tris := pine.mesh().get_faces().size() / 3
			for f in pine.fronds():
				var line := []
				for p: Vector3 in f["line"]:
					line.append([snappedf(p.x, 0.0001), snappedf(p.y, 0.0001), snappedf(p.z, 0.0001)])
				if f["leader"]:
					leader = line
					continue
				var key := "%.3f" % float(f["up_tree"])
				if not tiers.has(key):
					tiers[key] = []
				tiers[key].append({"line": line, "half": snappedf(f["half"], 0.0001), "length": snappedf(f["length"], 0.0001)})
			var keys := tiers.keys()
			keys.sort_custom(func(a, b): return float(a) < float(b))
			var rows := []
			for k in keys:
				rows.append({"up_tree": float(k), "fronds": tiers[k]})
			entry["low" if cheap else "full"] = {"tiers": rows, "leader": leader, "trunk_radius": pine.trunk_radius,
				"height": pine.height, "needle_triangles": tris}
		out["abc"[which]] = entry
	var fh := FileAccess.open("res://models/trees/pine_fronds.json", FileAccess.WRITE)
	fh.store_string(JSON.stringify(out, " "))
	fh.close()
	for k in out:
		print("TREE %s: %d tiers, needles %d / %d triangles" % [k, out[k]["full"]["tiers"].size(),
			out[k]["full"]["needle_triangles"], out[k]["low"]["needle_triangles"]])
	quit()
