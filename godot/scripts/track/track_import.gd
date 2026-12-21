@tool
extends EditorScenePostImport
## Post-import script for assets/track/track.glb (F3.8) and assets/scenery/scenery.glb (F7).
## Set it in the Import dock: Import Script = res://scripts/track/track_import.gd.
##
## - Collision bodies from the -colonly / -col suffixes get their surface group
##   (GEVP reads the tyre grip from the collider's group) and collision layers.
## - Every CP_xx empty gets an Area3D gate sized from its glTF extras
##   (gate_width, gate_height) and joins the "checkpoints" group.
## - SPAWN joins the "spawn" group.
## - Materials exported from Blender (procedural, they do not survive glTF) are
##   swapped for the Godot materials in assets/materials (F7), by name.

# Collision layers (bit values): 1 = road and terrain, 2 = walls, 3 = car, 4 = checkpoints.
const LAYER_ROAD := 1
const LAYER_WALL := 2
const LAYER_CAR := 4
const LAYER_CHECKPOINT := 8

const MATERIALS := {
	"ENV-Asphalt": "res://assets/materials/asphalt.tres",
	"ENV-RoadPaint": "res://assets/materials/road_paint_white.tres",
	"ENV-RoadPaintYellow": "res://assets/materials/road_paint_yellow.tres",
	"ENV-Guardrail": "res://assets/materials/guardrail.tres",
	"ENV-PostWhite": "res://assets/materials/post_white.tres",
	"ENV-PostRed": "res://assets/materials/post_red.tres",
	"TRK_Grass": "res://assets/materials/terrain.tres",
	"TRK_Terrain": "res://assets/materials/terrain.tres",
	"ENV-Mountain": "res://assets/materials/mountain.tres",
	"ENV-CityLights": "res://assets/materials/city_lights.tres",
	"SCN_Needles": "res://assets/materials/pine_needles.tres",
	"SCN_Bark": "res://assets/materials/bark.tres",
	"SCN_Blossom": "res://assets/materials/blossom.tres",
}


func _post_import(scene: Node) -> Object:
	_visit(scene, scene)
	return scene


func _visit(node: Node, root: Node) -> void:
	for child in node.get_children():
		_visit(child, root)
	var label := String(node.name)
	if node.get_parent():
		label += " " + String(node.get_parent().name)

	if node is MeshInstance3D and (node as MeshInstance3D).mesh:
		_swap_materials(node as MeshInstance3D)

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


func _swap_materials(mi: MeshInstance3D) -> void:
	var mesh := mi.mesh
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i)
		if mat and MATERIALS.has(mat.resource_name):
			mesh.surface_set_material(i, load(MATERIALS[mat.resource_name]))
