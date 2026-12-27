extends SceneTree
## Prints where the B-17's gun mounts ended up and what each sight camera sees.
func _initialize() -> void:
	await process_frame
	var b = Node3D.new()
	root.add_child(b)
	var parts = preload("res://scripts/b17_model.gd").build(b)
	for id in parts.turrets:
		var t = parts.turrets[id]
		var tips = []
		for n in t.tips:
			tips.append(n.global_position.snapped(Vector3.ONE * 0.01))
		print(id, " at ", t.node.position.snapped(Vector3.ONE * 0.01), " yaw ", snappedf(rad_to_deg(t.yaw), 0.1), " pitch ", snappedf(rad_to_deg(t.pitch), 0.1), " tips ", tips)
	print("props ", parts.props.map(func(p): return p.position.snapped(Vector3.ONE * 0.01)))
	quit()
