extends Node3D
## Draws the trees from assets/scenery/scatter.json (F7.2) with one
## MultiMeshInstance3D per tree type. The JSON is written by
## blender/track/build_scenery.py: [x, y, z, yaw, scale] in Godot coordinates.
## Shadows follow the graphics quality (Settings): low = none, medium = cherry
## trees only, high = all trees.

const SCATTER := "res://assets/scenery/scatter.json"

@export var scenery: PackedScene = preload("res://assets/scenery/scenery.glb")
## Trees farther than this from the camera are not drawn (m).
@export var pine_view_distance := 650.0
@export var cherry_view_distance := 900.0

var _pines: MultiMeshInstance3D
var _cherries: MultiMeshInstance3D


func _ready() -> void:
	add_to_group(&"quality_listener")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SCATTER))
	var src := scenery.instantiate()
	_pines = _make(src.get_node("SCN_Pine") as MeshInstance3D, data["pine"], pine_view_distance)
	_cherries = _make(src.get_node("SCN_Cherry") as MeshInstance3D, data["cherry"], cherry_view_distance)
	src.free()
	apply_quality(Settings.quality)


func _make(src: MeshInstance3D, items: Array, view_distance: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = src.mesh
	mm.instance_count = items.size()
	for i in items.size():
		var it: Array = items[i]
		var basis := Basis(Vector3.UP, it[3]).scaled(Vector3.ONE * it[4])
		mm.set_instance_transform(i, Transform3D(basis, Vector3(it[0], it[1], it[2])))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = String(src.name)
	mmi.multimesh = mm
	mmi.visibility_range_end = view_distance
	mmi.visibility_range_end_margin = 50.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(mmi)
	return mmi


func apply_quality(q: int) -> void:
	if _pines == null:
		return
	_cherries.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if q >= 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if q >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
