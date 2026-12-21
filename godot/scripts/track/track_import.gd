@tool
extends EditorScenePostImport
## Post-import script for assets/track/track.glb (F3.8).
## Set it in the Import dock: Import Script = res://scripts/track/track_import.gd.
##
## - Collision bodies from the -colonly / -col suffixes get their surface group
##   (GEVP reads the tyre grip from the collider's group) and collision layers.
## - Every CP_xx empty gets an Area3D gate sized from its glTF extras
##   (gate_width, gate_height) and joins the "checkpoints" group.
## - SPAWN joins the "spawn" group.

# Collision layers (bit values): 1 = road and terrain, 2 = walls, 3 = car, 4 = checkpoints.
const LAYER_ROAD := 1
const LAYER_WALL := 2
const LAYER_CAR := 4
const LAYER_CHECKPOINT := 8


func _post_import(scene: Node) -> Object:
	_visit(scene, scene)
	return scene


func _visit(node: Node, root: Node) -> void:
	for child in node.get_children():
		_visit(child, root)
	var label := String(node.name)
	if node.get_parent():
		label += " " + String(node.get_parent().name)

	if node is StaticBody3D:
		var body := node as StaticBody3D
		body.collision_mask = 0
		if label.contains("Wall"):
			body.collision_layer = LAYER_WALL
			body.add_to_group(&"Road", true)
		elif label.contains("Grass"):
			body.collision_layer = LAYER_ROAD
			body.add_to_group(&"Grass", true)
		else:
			body.collision_layer = LAYER_ROAD
			body.add_to_group(&"Road", true)
	elif String(node.name).begins_with("CP_"):
		var extras: Dictionary = node.get_meta(&"extras", {})
		var gate := Area3D.new()
		gate.name = "Gate"
		gate.collision_layer = LAYER_CHECKPOINT
		gate.collision_mask = LAYER_CAR
		gate.monitorable = false
		var shape := CollisionShape3D.new()
		shape.name = "Shape"
		var box := BoxShape3D.new()
		box.size = Vector3(float(extras.get("gate_width", 12.0)), float(extras.get("gate_height", 5.0)), 1.0)
		shape.shape = box
		gate.add_child(shape)
		node.add_child(gate)
		gate.owner = root
		shape.owner = root
		node.set_meta(&"checkpoint_index", int(String(node.name).substr(3)))
		node.add_to_group(&"checkpoints", true)
	elif String(node.name) == "SPAWN":
		node.add_to_group(&"spawn", true)
