extends SceneTree
# Prints the imported track tree: types, groups, collision layers, gate sizes.
# Usage: godot --headless --path godot --script res://tools/inspect_track.gd
func _init() -> void:
	var s: Node = load("res://assets/track/track.glb").instantiate()
	_dump(s, 0)
	quit()
func _dump(n: Node, d: int) -> void:
	var extra := ""
	if n is CollisionObject3D:
		extra += " layer=%d mask=%d" % [n.collision_layer, n.collision_mask]
	if n is CollisionShape3D and n.shape:
		extra += " shape=%s" % n.shape.get_class()
		if n.shape is BoxShape3D: extra += str(n.shape.size)
	var g := n.get_groups().filter(func(x): return not String(x).begins_with("_"))
	if g.size() > 0: extra += " groups=%s" % str(g)
	if n is Node3D and (String(n.name).begins_with("CP_0") or n.name == "SPAWN"):
		extra += " pos=%s" % str((n as Node3D).position)
	if d < 3 and not (String(n.name).begins_with("CP_") and String(n.name) > "CP_02"):
		print("  ".repeat(d), n.name, " <", n.get_class(), ">", extra)
	for c in n.get_children(): _dump(c, d + 1)
