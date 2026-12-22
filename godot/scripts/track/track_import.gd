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
## - The long meshes (road, rail, posts, verges, terrain) are cut into square cells, so
##   the engine draws only the ones in view and in reach of each shadow map. As one mesh
##   the whole loop was drawn every frame, and four more times for the shadows.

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

## Meshes to cut: cell size (m), render layers, casts shadows, simpler versions for far away.
## The road has its own layer (2) for the headlights' beam.
const CUTS := {
	"TRK_Road": [110.0, 2, false, false],
	"TRK_Guardrail": [70.0, 1, true, true],
	"TRK_Delineators": [110.0, 1, true, true],
	"TRK_Grass_Verge": [110.0, 1, false, false],
	"TRK_Terrain": [130.0, 1, true, false],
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
		if CUTS.has(String(node.name)):
			_cut(node as MeshInstance3D, root)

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


## Replaces the mesh of a node by child nodes with the triangles of one map cell each.
func _cut(mi: MeshInstance3D, root: Node) -> void:
	var rule: Array = CUTS[String(mi.name)]
	var cells := {}   # cell -> surface -> [vertices, normals, tangents, uvs, indices, old index -> new]
	for s in mi.mesh.get_surface_count():
		var a := mi.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var t = a[Mesh.ARRAY_TANGENT]
		var uv = a[Mesh.ARRAY_TEX_UV]
		var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for i in range(0, index.size(), 3):
			var c := (v[index[i]] + v[index[i + 1]] + v[index[i + 2]]) / 3.0
			var key := Vector2i(floori(c.x / rule[0]), floori(c.z / rule[0]))
			var cell: Dictionary = cells.get_or_add(key, {})
			if not cell.has(s):
				cell[s] = [PackedVector3Array(), PackedVector3Array(), PackedFloat32Array(), PackedVector2Array(), PackedInt32Array(), {}]
			var out: Array = cell[s]
			for k in 3:
				var old := index[i + k]
				if not out[5].has(old):
					out[5][old] = out[0].size()
					out[0].append(v[old])
					out[1].append(n[old])
					if t:
						out[2].append_array([t[old * 4], t[old * 4 + 1], t[old * 4 + 2], t[old * 4 + 3]])
					if uv:
						out[3].append(uv[old])
				out[4].append(out[5][old])
	for key: Vector2i in cells:
		var im := ImporterMesh.new()
		for s: int in cells[key]:
			var out: Array = cells[key][s]
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = out[0]
			arrays[Mesh.ARRAY_NORMAL] = out[1]
			if out[2].size() > 0:
				arrays[Mesh.ARRAY_TANGENT] = out[2]
			if out[3].size() > 0:
				arrays[Mesh.ARRAY_TEX_UV] = out[3]
			arrays[Mesh.ARRAY_INDEX] = out[4]
			im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mi.mesh.surface_get_material(s))
		if rule[3]:
			im.generate_lods(60.0, 25.0, [])
		var piece := MeshInstance3D.new()
		piece.name = "%s_%d_%d" % [mi.name, key.x, key.y]
		piece.mesh = im.get_mesh()
		piece.layers = rule[1]
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if rule[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_child(piece)
		piece.owner = root
	mi.mesh = null
