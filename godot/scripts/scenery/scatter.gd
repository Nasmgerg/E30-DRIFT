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

## A cherry crown is 126 cards with a cut-out flower texture. Seen from 16 sides at the
## height of the sun, these 66 already cover 99 % of its outline, so only they (and the
## trunk) are drawn into the shadow maps, where all cards took half of the whole time.
const SHADOW_CARDS: Array[int] = [
	1, 2, 3, 5, 8, 9, 10, 12, 13, 15, 18, 26, 28, 31, 32, 33, 34, 38, 40, 43, 45, 46, 48, 49, 51, 54,
	56, 57, 59, 62, 64, 65, 66, 67, 68, 70, 71, 72, 74, 76, 77, 80, 81, 85, 87, 88, 89, 93, 94, 96, 98,
	99, 102, 104, 106, 108, 109, 110, 113, 114, 115, 117, 118, 119, 124, 125
]
## Outline of the flowers in the texture: the empty rim of a card costs time as well.
## Reach (0 = middle, 1 = edge) in eight directions, from +u towards +v.
const CARD_REACH := [0.97, 0.88, 0.86, 0.94, 0.93, 0.91, 0.94, 0.94]

var _pines: Array[MultiMeshInstance3D] = []
var _cherries: Array[MultiMeshInstance3D] = []
var _cherry_shadows: Array[MultiMeshInstance3D] = []


func _ready() -> void:
	add_to_group(&"quality_listener")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SCATTER))
	var src := scenery.instantiate()
	_pines = _make((src.get_node("SCN_Pine") as MeshInstance3D).mesh, data["pine"], pine_view_distance)
	var cherry := (src.get_node("SCN_Cherry") as MeshInstance3D).mesh
	_cherries = _make(_trimmed(cherry, false), data["cherry"], cherry_view_distance)
	_cherry_shadows = _make(_trimmed(cherry, true), data["cherry"], cherry_view_distance)
	for mmi in _cherries:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mmi in _cherry_shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	src.free()
	apply_quality(Settings.quality)


func _make(mesh: Mesh, items: Array, view_distance: float) -> Array[MultiMeshInstance3D]:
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
		mm.mesh = mesh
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
	for mmi in _cherry_shadows:
		mmi.visible = q >= 1
	for mmi in _pines:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if q >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mmi in _pines:
		# Only Low limits the distance. On the other levels a cell reached the fade-out zone
		# for the first time in the middle of a lap, and building that shader made it stutter.
		mmi.visibility_range_end = 0.0 if q >= 1 else pine_view_distance



## The cherry mesh (surface 0 trunk, 1 flower cards) with the cards cut to the outline of
## the flowers; for the shadows only the cards of SHADOW_CARDS.
func _trimmed(cherry: Mesh, shadow: bool) -> ArrayMesh:
	var a := cherry.surface_get_arrays(1)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var rim := _card_outline()
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var faces := PackedInt32Array()
	@warning_ignore("integer_division")
	var cards := index.size() / 6
	for c in cards:
		if shadow and cards == 126 and not SHADOW_CARDS.has(c):
			continue
		# position as a linear function of the texture coordinates, from one triangle
		var i0 := index[c * 6]
		var i1 := index[c * 6 + 1]
		var i2 := index[c * 6 + 2]
		var to_edge := Transform2D(uv[i1] - uv[i0], uv[i2] - uv[i0], uv[i0]).affine_inverse()
		var first := points.size()
		for p in rim:
			var e := to_edge * p
			points.append(v[i0] + (v[i1] - v[i0]) * e.x + (v[i2] - v[i0]) * e.y)
			normals.append(n[i0])
			uvs.append(p)
		for k in range(1, rim.size() - 1):
			faces.append_array([first, first + k, first + k + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = faces
	var im := ImporterMesh.new()   # keeps the simpler trunks for far trees
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, cherry.surface_get_arrays(0), [], {}, cherry.surface_get_material(0))
	im.generate_lods(60.0, 25.0, [])
	var mesh := im.get_mesh()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(1, preload("res://assets/materials/blossom_shadow.tres") if shadow else cherry.surface_get_material(1))
	return mesh


## CARD_REACH as a polygon in texture coordinates: the corners are where neighbouring
## sides meet.
func _card_outline() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 8:
		var a := Vector2.from_angle(i * PI / 4.0)
		var b := Vector2.from_angle((i + 1) * PI / 4.0)
		var ra: float = CARD_REACH[i]
		var rb: float = CARD_REACH[(i + 1) % 8]
		var corner := Vector2(ra * b.y - rb * a.y, rb * a.x - ra * b.x) / a.cross(b)
		out.append(Vector2(0.5, 0.5) + corner.clampf(-1.0, 1.0) * 0.5)
	return out
