extends Node3D
## Draws the trees from assets/scenery/scatter.json (F7.2) with MultiMeshInstance3D
## nodes, one per tree type and map cell, so cells outside the view (or too far away)
## cost nothing. The JSON is written by blender/track/build_scenery.py:
## [x, y, z, yaw, scale] in Godot coordinates.
## Shadows follow the graphics quality (Settings): low = none, medium = cherry
## trees only, high = all trees.

const SCATTER := "res://assets/scenery/scatter.json"

@export var scenery: PackedScene = preload("res://assets/scenery/scenery.glb")
## Trees farther than this from the camera are not drawn (m).
@export var pine_view_distance := 360.0   # Low graphics only
@export var cherry_view_distance := 900.0

const CELL := 170.0   # metres

var _pines: Array[MultiMeshInstance3D] = []
var _cherries: Array[MultiMeshInstance3D] = []


func _ready() -> void:
	add_to_group(&"quality_listener")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SCATTER))
	var src := scenery.instantiate()
	_pines = _make(src.get_node("SCN_Pine") as MeshInstance3D, data["pine"], pine_view_distance)
	_cherries = _make(src.get_node("SCN_Cherry") as MeshInstance3D, data["cherry"], cherry_view_distance)
	src.free()
	apply_quality(Settings.quality)


func _make(src: MeshInstance3D, items: Array, view_distance: float) -> Array[MultiMeshInstance3D]:
	var cells := {}
	for it in items:
		var key := Vector2i(floori(it[0] / CELL), floori(it[2] / CELL))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(it)
	var out: Array[MultiMeshInstance3D] = []
	for key in cells:
		var list: Array = cells[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = src.mesh
		mm.instance_count = list.size()
		var origin := Vector3((key.x + 0.5) * CELL, list[0][1], (key.y + 0.5) * CELL)
		for i in list.size():
			var it: Array = list[i]
			var tree_basis := Basis(Vector3.UP, it[3]).scaled(Vector3.ONE * it[4])
			mm.set_instance_transform(i, Transform3D(tree_basis, Vector3(it[0], it[1], it[2]) - origin))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.position = origin
		mmi.visibility_range_end = view_distance
		mmi.visibility_range_end_margin = 50.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(mmi)
		out.append(mmi)
	return out


func apply_quality(q: int) -> void:
	_set_shadows(_cherries, q >= 1)
	_set_shadows(_pines, q >= 2)
	for mmi in _pines:
		# Only Low limits the distance. On the other levels a cell reached the fade-out zone
		# for the first time in the middle of a lap, and building that shader made it stutter.
		mmi.visibility_range_end = 0.0 if q >= 1 else pine_view_distance


func _set_shadows(list: Array[MultiMeshInstance3D], on: bool) -> void:
	for mmi in list:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
